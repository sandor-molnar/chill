import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/player.dart';
import '../model/session.dart';
import '../model/session_store.dart';
import 'catalog.dart';
import 'theme.dart';
import 'timer_screen.dart';

/// Lejátszás: lélegző gömb, hátralévő idő, gyors keverő. Elalváshoz elsötétül, egy érintés visszahozza.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  static Route<void> route() => PageRouteBuilder(
        pageBuilder: (_, __, ___) => const PlayerScreen(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 600),
      );

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 7));
  final player = CsendPlayer.instance;
  bool _dim = false, _mixer = true;
  Timer? _dimTimer, _saveTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _breath.repeat(reverse: true);
    player.addListener(_onPlayer);
    _wake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    player.removeListener(_onPlayer);
    _dimTimer?.cancel();
    _saveTimer?.cancel();
    _breath.dispose();
    super.dispose();
  }

  // Háttérben/lezárt képernyőn semmi animáció: akkukímélés.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      if (!_dim) _breath.repeat(reverse: true);
    } else {
      _breath.stop();
    }
  }

  void _onPlayer() {
    if (player.status == PlayerStatus.idle && mounted) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {});
    }
  }

  void _wake() {
    if (_dim) {
      setState(() => _dim = false);
      _breath.repeat(reverse: true);
    }
    _dimTimer?.cancel();
    _dimTimer = Timer(const Duration(seconds: 20), () {
      if (!mounted) return;
      setState(() => _dim = true);
      _breath.stop();
    });
  }

  void _setVolume(int i, LayerConfig l, double v) {
    final c = l.copyWith(volume: v);
    player.updateLayer(i, c);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), () {
      final s = player.session;
      if (s != null) SessionStore.instance.upsert(s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = player.session;
    final tt = Theme.of(context).textTheme;
    final left = player.remaining;
    final playing = player.status == PlayerStatus.playing;
    return Scaffold(
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _wake(),
        child: Stack(children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [
                Row(children: [
                  IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30), onPressed: () => Navigator.pop(context)),
                  Expanded(child: Text(s?.name ?? '', textAlign: TextAlign.center, style: tt.bodySmall)),
                  IconButton(icon: const Icon(Icons.stop_rounded, color: C.muted), tooltip: 'Leállítás', onPressed: player.stop),
                ]),
                const Spacer(),
                _Orb(anim: _breath),
                const SizedBox(height: 18),
                Text(left == null ? '∞' : fmtDuration(left),
                    style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w300, fontFeatures: [FontFeature.tabularFigures()])),
                Text(
                  left == null ? 'időzítő nélkül' : (playing ? 'kikapcsol ${fmtClock(DateTime.now().add(left))}-kor' : 'szünet'),
                  style: tt.bodySmall,
                ),
                const SizedBox(height: 22),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    icon: const Icon(Icons.timer_outlined, color: C.muted),
                    tooltip: 'Időzítő',
                    onPressed: () async {
                      final t = await Navigator.push<TimerConfig>(
                          context, MaterialPageRoute(builder: (_) => TimerScreen(initial: s?.timer ?? const TimerConfig())));
                      if (t != null) player.setTimer(t.minutes == null ? null : Duration(minutes: t.minutes!));
                    },
                  ),
                  const SizedBox(width: 22),
                  GestureDetector(
                    onTap: player.toggle,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(color: C.fg, shape: BoxShape.circle),
                      child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: C.bg, size: 34),
                    ),
                  ),
                  const SizedBox(width: 22),
                  IconButton(
                    icon: Icon(Icons.tune, color: _mixer ? C.moon : C.muted),
                    tooltip: 'Keverő',
                    onPressed: () => setState(() => _mixer = !_mixer),
                  ),
                ]),
                if (left != null)
                  TextButton(onPressed: () => player.extendTimer(const Duration(minutes: 15)), child: const Text('+15 perc', style: TextStyle(color: C.muted))),
                const Spacer(),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  child: !_mixer || s == null
                      ? const SizedBox(width: double.infinity)
                      : Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                          decoration: BoxDecoration(color: C.surf.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(20)),
                          child: Column(children: [
                            for (var i = 0; i < s.layers.length; i++)
                              Row(children: [
                                Icon(soundOf(s.layers[i]).icon, size: 18, color: soundOf(s.layers[i]).tint),
                                Expanded(child: Slider(value: s.layers[i].volume, onChanged: (v) => _setVolume(i, s.layers[i], v))),
                              ]),
                          ]),
                        ),
                ),
              ]),
            ),
          ),
          // Elsötétítés elalváshoz.
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _dim ? 0.92 : 0,
              duration: const Duration(seconds: 3),
              child: const ColoredBox(color: Colors.black, child: SizedBox.expand()),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  final Animation<double> anim;
  const _Orb({required this.anim});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        height: 220,
        child: AnimatedBuilder(
          animation: anim,
          builder: (_, __) {
            final t = Curves.easeInOut.transform(anim.value);
            final outer = 0.94 + 0.10 * t, ring = 1.04 - 0.10 * t;
            return Stack(alignment: Alignment.center, children: [
              Transform.scale(
                scale: outer,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [C.moon.withValues(alpha: 0.20 * (0.8 + 0.2 * t)), Colors.transparent], stops: const [0, 0.7]),
                  ),
                ),
              ),
              Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(center: Alignment(-0.2, -0.3), colors: [Color(0xFF2D4E52), Color(0xFF16292E)], stops: [0, 0.7]),
                  boxShadow: [BoxShadow(color: C.moon.withValues(alpha: 0.15), blurRadius: 40)],
                ),
              ),
              Transform.scale(
                scale: ring,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.moon.withValues(alpha: 0.35))),
                ),
              ),
            ]);
          },
        ),
      );
}
