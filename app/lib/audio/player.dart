// Csend – lejátszó a főszálon: SoLoud motor, audio session, a render-worker vezérlése.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../model/session.dart';
import 'dsp.dart' show sampleRate, smoothstep;
import 'mixer.dart' show MixerState;
import 'render_worker.dart';

enum PlayerStatus { idle, playing, paused }

class CsendPlayer extends ChangeNotifier {
  CsendPlayer._();
  static final CsendPlayer instance = CsendPlayer._();

  PlayerStatus status = PlayerStatus.idle;
  Session? session;

  AudioSource? _stream;
  SoundHandle? _handle;
  Isolate? _isolate;
  SendPort? _toWorker;
  ReceivePort? _fromWorker;
  Timer? _poll, _fade;
  AudioSession? _audioSession;
  bool _resumeAfterInterruption = false;

  WorkerStatus? _last;
  int _consumedFrames = 0;
  DateTime? _endedAt;

  /// Hátralévő idő az időzítőből (a még le nem játszott, előre generált részt is beszámítva).
  Duration? get remaining {
    final st = _last;
    if (st == null || st.remainingMillis == null) return session?.timer.minutes == null ? null : Duration(minutes: session!.timer.minutes!);
    final ahead = math.max(0, st.generatedFrames - _consumedFrames) * 1000 ~/ sampleRate;
    return Duration(milliseconds: st.remainingMillis! + (status == PlayerStatus.paused ? 0 : ahead));
  }

  Duration? get timerTotal => session?.timer.minutes == null ? null : Duration(minutes: session!.timer.minutes!);

  Future<void> init() async {
    if (!SoLoud.instance.isInitialized) {
      // A stabil, "legacy" profil: nagyobb puffer, több tartalék. Az alacsony késleltetés itt nem számít.
      await SoLoud.instance.init(sampleRate: sampleRate, bufferSize: 4096, lowLatency: false);
    }
    final s = _audioSession = await AudioSession.instance;
    await s.configure(const AudioSessionConfiguration.music());
    s.interruptionEventStream.listen((e) {
      if (e.begin) {
        if (status == PlayerStatus.playing) {
          _resumeAfterInterruption = true;
          pause();
        }
      } else if (_resumeAfterInterruption) {
        _resumeAfterInterruption = false;
        if (e.type != AudioInterruptionType.unknown) resume();
      }
    });
    // Fülhallgató kihúzása: megállunk, nehogy hangszóróból szóljon tovább.
    s.becomingNoisyEventStream.listen((_) => pause());
  }

  Future<void> start(Session s) async {
    await stop();
    session = s;
    _consumedFrames = 0;
    _last = null;
    _endedAt = null;
    await _audioSession?.setActive(true);

    final stream = _stream = SoLoud.instance.setBufferStream(
      maxBufferSizeDuration: const Duration(seconds: 30), // "released": csak a még le nem játszott részt tartja
      bufferingType: BufferingType.released,
      bufferingTimeNeeds: 0.3,
      sampleRate: sampleRate,
      channels: Channels.stereo,
      format: BufferType.f32le,
    );

    final rp = _fromWorker = ReceivePort();
    final ready = Completer<void>();
    rp.listen((msg) {
      if (msg is SendPort) {
        _toWorker = msg;
        ready.complete();
      } else if (msg is WorkerStatus) {
        _last = msg;
        if (msg.state == MixerState.finished && _endedAt == null) {
          _endedAt = DateTime.now();
        }
      }
    });
    _isolate = await Isolate.spawn(renderWorkerMain, WorkerArgs(rp.sendPort, stream), debugName: 'csend-render');
    await ready.future;
    _toWorker!.send(LoadSession(s.encode(), DateTime.now().microsecondsSinceEpoch & 0x7fffffff));

    // A felúsztatást a keverő végzi (1 mp S-görbe az első mintától).
    _handle = SoLoud.instance.play(stream);
    status = PlayerStatus.playing;
    _poll = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    final stream = _stream;
    if (stream == null) return;
    try {
      _consumedFrames = SoLoud.instance.getStreamTimeConsumed(stream).inMicroseconds * sampleRate ~/ 1000000;
    } catch (_) {
      return;
    }
    _toWorker?.send(Consumed(_consumedFrames));
    final last = _last;
    if (_endedAt != null && last != null && _consumedFrames >= last.generatedFrames - sampleRate ~/ 20) {
      stop(); // az időzítő leúsztatása lefutott, minden elhangzott
      return;
    }
    notifyListeners();
  }

  /// Szünet: 0,3 mp leúsztatás, a generálás és az időzítő megáll.
  void pause() {
    final h = _handle;
    if (h == null || status != PlayerStatus.playing) return;
    status = PlayerStatus.paused;
    _toWorker?.send(SetRunning(false));
    _rampVolume(0, const Duration(milliseconds: 300), then: () => SoLoud.instance.setPause(h, true));
    notifyListeners();
  }

  /// Folytatás: 1 mp S-görbés felúsztatás.
  void resume() {
    final h = _handle;
    if (h == null) {
      if (session != null) start(session!);
      return;
    }
    if (status != PlayerStatus.paused) return;
    status = PlayerStatus.playing;
    _audioSession?.setActive(true);
    SoLoud.instance.setPause(h, false);
    _toWorker?.send(SetRunning(true));
    _rampVolume(1, const Duration(seconds: 1));
    notifyListeners();
  }

  void toggle() => status == PlayerStatus.playing ? pause() : resume();

  double _vol = 1;
  void _rampVolume(double to, Duration d, {VoidCallback? then}) {
    _fade?.cancel();
    final h = _handle;
    if (h == null) return;
    final from = _vol, steps = math.max(1, d.inMilliseconds ~/ 16);
    var i = 0;
    _fade = Timer.periodic(const Duration(milliseconds: 16), (t) {
      i++;
      _vol = from + (to - from) * smoothstep(i / steps);
      if (SoLoud.instance.getIsValidVoiceHandle(h)) SoLoud.instance.setVolume(h, _vol);
      if (i >= steps) {
        t.cancel();
        then?.call();
      }
    });
  }

  /// Időzítő átállítása (null = végtelen). A lezárt képernyő idősávja és a +15 perc is ezt hívja.
  void setTimer(Duration? total) {
    final s = session;
    if (s == null) return;
    session = s.copyWith(timer: TimerConfig(minutes: total?.inMinutes, fadeOutSec: s.timer.fadeOutSec));
    // A worker órája legfeljebb 1 mp-cel jár a hallott hang előtt, ez itt elhanyagolható.
    _toWorker?.send(SetTimer(total?.inMilliseconds, s.timer.fadeOutSec * 1000));
    notifyListeners();
  }

  /// Idősáv húzása: [elapsed] az időzítő elejétől eltelt idő; a teljes hossz marad.
  void seekTimer(Duration elapsed) {
    final total = timerTotal;
    if (total == null) return;
    final left = total - elapsed;
    _toWorker?.send(SetRemaining(math.max(left.inMilliseconds, 1000)));
  }

  void extendTimer(Duration by) {
    final t = timerTotal, r = remaining, s = session;
    if (t == null || r == null || s == null) return;
    session = s.copyWith(timer: TimerConfig(minutes: (t + by).inMinutes, fadeOutSec: s.timer.fadeOutSec));
    _toWorker?.send(SetRemaining((r + by).inMilliseconds));
    notifyListeners();
  }

  void updateLayer(int index, LayerConfig c) {
    final s = session;
    if (s == null) return;
    final layers = [...s.layers];
    if (index < layers.length) {
      layers[index] = c;
    } else {
      layers.add(c);
    }
    session = s.copyWith(layers: layers);
    _toWorker?.send(UpdateLayer(index, jsonEncode(c.toJson())));
    notifyListeners();
  }

  Future<void> stop() async {
    _poll?.cancel();
    _fade?.cancel();
    _poll = _fade = null;
    final h = _handle, src = _stream;
    _handle = null;
    _stream = null;
    _vol = 1;
    if (h != null && SoLoud.instance.getIsValidVoiceHandle(h)) await SoLoud.instance.stop(h);
    if (src != null) await SoLoud.instance.disposeSource(src);
    _toWorker?.send('dispose');
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _fromWorker?.close();
    _isolate = null;
    _toWorker = null;
    _fromWorker = null;
    if (status != PlayerStatus.idle) {
      status = PlayerStatus.idle;
      await _audioSession?.setActive(false); // akkukímélés: a hangrendszer elengedhető
      notifyListeners();
    }
  }
}
