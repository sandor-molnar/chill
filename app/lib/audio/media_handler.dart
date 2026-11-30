// Rendszer-lejátszó (lezárt képernyő, Vezérlőközpont, értesítés, fülhallgató gombok)
// az audio_service csomagon át: MPNowPlayingInfoCenter / MPRemoteCommandCenter iOS-en,
// MediaSession Androidon.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../model/session.dart';
import '../model/session_store.dart';
import 'player.dart';

class CsendAudioHandler extends BaseAudioHandler with SeekHandler {
  final CsendPlayer player;
  final SessionStore store;
  Uri? _art;
  String? _lastItemKey;
  bool? _lastPlaying;
  bool _force = true;
  Duration _lastPos = Duration.zero;
  DateTime _lastPosAt = DateTime.now();

  CsendAudioHandler(this.player, this.store) {
    player.addListener(_sync);
    _sync();
  }

  static Future<CsendAudioHandler> create(CsendPlayer player, SessionStore store) async {
    final h = await AudioService.init(
      builder: () => CsendAudioHandler(player, store),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'hu.csend.playback',
        androidNotificationChannelName: 'Lejátszás',
        // Szünetben is előtérben marad, így Android 12+ alatt a lezárt képernyőről is folytatható.
        androidStopForegroundOnPause: false,
      ),
    );
    await h._prepareArt();
    return h;
  }

  Future<void> _prepareArt() async {
    try {
      final data = await rootBundle.load('assets/art.png');
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/art.png');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      _art = f.uri;
      _lastItemKey = null;
      _sync();
    } catch (_) {/* borítókép nélkül is működik */}
  }

  String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _sync() {
    final s = player.session;
    if (s == null || player.status == PlayerStatus.idle) {
      if (_lastPlaying != null) {
        _lastPlaying = null;
        _lastItemKey = null;
        playbackState.add(playbackState.value.copyWith(processingState: AudioProcessingState.idle, playing: false));
      }
      return;
    }
    final total = player.timerTotal;
    final left = player.remaining;
    final playing = player.status == PlayerStatus.playing;

    final subtitle = left == null
        ? 'Időzítő nélkül'
        : playing
            ? 'Kikapcsol ${_hm(DateTime.now().add(left))}-kor'
            : 'Szünet · még ${left.inMinutes} perc';
    // Az alcímet csak percenként frissítjük, hogy ne terheljük a rendszert.
    final key = '${s.id}|${total?.inMinutes}|$subtitle|$_art';
    if (key != _lastItemKey) {
      _lastItemKey = key;
      _force = true;
      mediaItem.add(MediaItem(id: s.id, title: s.name, artist: subtitle, album: 'Csend', duration: total, artUri: _art));
    }

    // A rendszer maga lépteti a pozíciót (speed), ezért csak változáskor küldünk állapotot:
    // szünet/folytatás, idősáv-húzás, +15 perc, vagy ha 2 mp-nél jobban elcsúszna.
    final pos = total != null && left != null ? total - left : Duration.zero;
    final expected = _lastPos + (_lastPlaying == true ? DateTime.now().difference(_lastPosAt) : Duration.zero);
    if (_lastPlaying == playing && (pos - expected).abs() < const Duration(seconds: 2) && key == _lastItemKey && !_force) return;
    _force = false;
    _lastPlaying = playing;
    _lastPos = pos;
    _lastPosAt = DateTime.now();
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek, MediaAction.playPause},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: AudioProcessingState.ready,
      playing: playing,
      updatePosition: pos,
      speed: playing ? 1.0 : 0.0,
    ));
  }

  @override
  Future<void> play() async => player.resume();

  @override
  Future<void> pause() async => player.pause();

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  /// Idősáv húzása = az időzítő állítása; az elejére húzva újraindul.
  @override
  Future<void> seek(Duration position) async {
    if (position.inSeconds < 3 && player.session != null) {
      await player.start(player.session!);
    } else {
      player.seekTimer(position);
    }
  }

  @override
  Future<void> skipToNext() => _skip(1);

  @override
  Future<void> skipToPrevious() => _skip(-1);

  Future<void> _skip(int d) async {
    final cur = player.session;
    final next = store.neighbour(cur?.id ?? '', d);
    if (next == null) return;
    await store.select(next.id);
    await player.start(next);
  }

  /// Az utolsó session indítása (iOS zárképernyő/Vezérlőközpont gomb, Siri).
  Future<void> playLast() async {
    final Session? s = store.selected;
    if (s != null) await player.start(s);
  }
}
