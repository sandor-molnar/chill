// Csend – keverőmag: sávok összegzése, fő gain (felúsztatás, leúsztatás), limiter, időzítő.
// Platformfüggetlen tiszta Dart: a lejátszó réteg (flutter_soloud) csak a render() kimenetét
// tölti a hangkimenetbe. Az időzítő a lerenderelt minták számához (a hang órájához) kötött.
import 'dart:typed_data';

import 'dsp.dart';

class Layer {
  final String id;
  final Generator generator;
  double volume; // cél-hangerő 0..1
  bool muted;
  double smoothedVolume; // simított hangerő (nincs kattanás csúszka-mozgatáskor)

  Layer(this.id, this.generator, {this.volume = 0.7, this.muted = false}) : smoothedVolume = muted ? 0 : volume;
}

enum MixerState { stopped, playing, pausing, paused, finishing, finished }

class Mixer {
  static const int block = 512;
  static const double fadeInSec = 1.0;
  static const double pauseFadeSec = 0.3;

  final List<Layer> layers = [];
  final Limiter _limiter = Limiter();
  final Float32List _l = Float32List(block), _r = Float32List(block);
  final Float32List _tl = Float32List(block), _tr = Float32List(block);

  MixerState state = MixerState.stopped;

  /// Lejátszott (nem szüneteltetett) minták száma: ez az időzítő órája.
  int playedFrames = 0;

  /// Időzítő: ennyi minta után indul a leúsztatás vége (null = végtelen).
  int? timerFrames;
  int fadeOutFrames = 20 * sampleRate;

  // A fő gain állapota.
  double _gain = 0; // jelenlegi fő gain (a fade-görbe kimenete)
  double _fadeFrom = 0, _fadeTo = 0;
  int _fadeLen = 1, _fadePos = 1;

  void Function()? onFinished;
  void Function()? onPaused;

  /// Indítás vagy folytatás: 1 mp S-görbés felúsztatás az aktuális szintről 1-re.
  void play() {
    if (state == MixerState.finished) playedFrames = 0;
    state = MixerState.playing;
    _startFade(1, (fadeInSec * sampleRate).round());
  }

  /// Szünet: rövid leúsztatás, utána csend; az időzítő megáll.
  void pause() {
    if (state != MixerState.playing && state != MixerState.finishing) return;
    state = MixerState.pausing;
    _startFade(0, (pauseFadeSec * sampleRate).round());
  }

  void stop() {
    state = MixerState.stopped;
    _gain = 0;
    _fadePos = _fadeLen;
    _fadeTo = 0;
    playedFrames = 0;
  }

  void setTimer(Duration? d, {Duration fadeOut = const Duration(seconds: 20)}) {
    timerFrames = d == null ? null : (d.inMilliseconds * sampleRate) ~/ 1000;
    fadeOutFrames = (fadeOut.inMilliseconds * sampleRate) ~/ 1000;
    if (state == MixerState.finishing) {
      state = MixerState.playing;
      _startFade(1, (fadeInSec * sampleRate).round());
    }
  }

  /// Az időzítő hátralévő idejének közvetlen állítása (lezárt képernyő idősávja).
  void setRemaining(Duration left) {
    timerFrames = playedFrames + (left.inMilliseconds * sampleRate) ~/ 1000;
    if (state == MixerState.finishing && left.inMilliseconds * sampleRate ~/ 1000 > fadeOutFrames) {
      state = MixerState.playing;
      _startFade(1, (fadeInSec * sampleRate).round());
    }
  }

  /// Hátralévő idő az időzítőből (null = végtelen).
  Duration? get remaining {
    final t = timerFrames;
    if (t == null) return null;
    final left = (t - playedFrames).clamp(0, t);
    return Duration(milliseconds: left * 1000 ~/ sampleRate);
  }

  void _startFade(double to, int len) {
    _fadeFrom = _gain;
    _fadeTo = to;
    _fadeLen = len < 1 ? 1 : len;
    _fadePos = 0;
  }

  double _nextGain() {
    if (_fadePos < _fadeLen) {
      _fadePos++;
      _gain = _fadeFrom + (_fadeTo - _fadeFrom) * smoothstep(_fadePos / _fadeLen);
    }
    return _gain;
  }

  bool get isAudible => state == MixerState.playing || state == MixerState.pausing || state == MixerState.finishing;

  /// [frames] sztereó mintát ír az [out]-ba (interleaved L,R float32).
  void render(Float32List out, int frames) {
    var written = 0;
    while (written < frames) {
      final n = (frames - written) < block ? (frames - written) : block;
      if (!isAudible) {
        out.fillRange(written * 2, (written + n) * 2, 0);
        written += n;
        continue;
      }
      _l.fillRange(0, n, 0);
      _r.fillRange(0, n, 0);
      for (final layer in layers) {
        final target = layer.muted ? 0.0 : layer.volume;
        if (target == 0 && layer.smoothedVolume < 1e-4) {
          layer.smoothedVolume = 0;
          continue; // némított sáv nem fogyaszt
        }
        _tl.fillRange(0, n, 0);
        _tr.fillRange(0, n, 0);
        layer.generator.render(_tl, _tr, n);
        var v = layer.smoothedVolume;
        final step = (target - v) / n;
        for (var i = 0; i < n; i++) {
          v += step;
          _l[i] += _tl[i] * v;
          _r[i] += _tr[i] * v;
        }
        layer.smoothedVolume = target;
      }

      // Időzítő: a leúsztatás akkor indul, amikor a hátralévő idő eléri a leúsztatás hosszát.
      if (state == MixerState.playing && timerFrames != null) {
        final left = timerFrames! - playedFrames;
        if (left <= fadeOutFrames) {
          state = MixerState.finishing;
          _startFade(0, left < 1 ? 1 : left);
        }
      }

      _limiter.process(_l, _r, n, (_) => _nextGain());
      for (var i = 0; i < n; i++) {
        out[(written + i) * 2] = _l[i];
        out[(written + i) * 2 + 1] = _r[i];
      }
      if (state != MixerState.pausing) playedFrames += n;
      written += n;

      if (_fadePos >= _fadeLen && _gain == 0) {
        if (state == MixerState.pausing) {
          state = MixerState.paused;
          onPaused?.call();
        } else if (state == MixerState.finishing) {
          state = MixerState.finished;
          onFinished?.call();
        }
      }
    }
  }
}
