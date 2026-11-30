import 'package:flutter/material.dart';

import '../audio/player.dart';
import '../model/session.dart';
import '../model/session_store.dart';
import 'catalog.dart';
import 'credits_screen.dart';
import 'editor_screen.dart';
import 'player_screen.dart';
import 'theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5 || h >= 21) return 'Jó éjszakát';
    if (h < 10) return 'Jó reggelt';
    if (h < 18) return 'Jó napot';
    return 'Jó estét';
  }

  @override
  Widget build(BuildContext context) {
    final store = SessionStore.instance;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([store, CsendPlayer.instance]),
          builder: (context, _) {
            final sel = store.selected;
            final player = CsendPlayer.instance;
            return Column(children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_greeting(), style: tt.bodySmall),
                        const SizedBox(height: 2),
                        Text('Mit hallgatnál ma?', style: tt.headlineMedium),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Köszönet',
                      icon: const Icon(Icons.nightlight_outlined, color: C.muted),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreditsScreen())),
                    ),
                  ]),
                  const Section('Mentett sessionök'),
                  for (final s in store.sessions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SessionCard(
                        session: s,
                        selected: s.id == sel?.id,
                        onTap: () => s.id == sel?.id ? _openDetails(context, s) : store.select(s.id),
                        onLongPress: () => _openDetails(context, s),
                      ),
                    ),
                  _AddCard(onTap: () async {
                    final s = Session(id: store.newId(), name: 'Új session', layers: [catalog.firstWhere((d) => d.id == 'pink').newLayer()]);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => EditorScreen(session: s, isNew: true)));
                  }),
                ]),
              ),
              if (player.status != PlayerStatus.idle) _NowPlayingBar(player: player) else ...[
                _BigStart(onTap: sel == null ? null : () => _start(context, sel)),
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 18),
                  child: Text(sel == null ? '' : '${sel.name} · ${_timerLabel(sel)}', style: tt.bodySmall),
                ),
              ],
            ]);
          },
        ),
      ),
    );
  }

  static String _timerLabel(Session s) => s.timer.minutes == null ? '∞' : '${s.timer.minutes} perc';

  static Future<void> _start(BuildContext context, Session s) async {
    await SessionStore.instance.upsert(s.copyWith(lastPlayed: DateTime.now()));
    await CsendPlayer.instance.start(s);
    if (context.mounted) Navigator.push(context, PlayerScreen.route());
  }

  void _openDetails(BuildContext context, Session s) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _DetailsSheet(session: s, onStart: () {
        Navigator.pop(ctx);
        _start(context, s);
      }),
    );
  }
}

class _SessionCard extends StatelessWidget {
  final Session session;
  final bool selected;
  final VoidCallback onTap, onLongPress;
  const _SessionCard({required this.session, required this.selected, required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? C.moon.withValues(alpha: 0.45) : Colors.transparent),
            gradient: selected ? const LinearGradient(colors: [Color(0xFF1C3238), Color(0xFF16272C)], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
            color: selected ? null : C.surf,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(session.name, style: tt.titleMedium)),
              Text(HomeScreen._timerLabel(session), style: tt.bodySmall),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in session.layers) _Chip(def: soundOf(l), on: selected),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final SoundDef def;
  final bool on;
  const _Chip({required this.def, required this.on});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: on ? C.moon.withValues(alpha: 0.18) : C.surf2, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(def.icon, size: 13, color: on ? C.moon : C.fg),
          const SizedBox(width: 4),
          Text(def.name, style: TextStyle(fontSize: 12, color: on ? C.moon : C.fg)),
        ]),
      );
}

class _AddCard extends StatelessWidget {
  final VoidCallback onTap;
  const _AddCard({required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line, width: 1.5)),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add, size: 18, color: C.muted),
            SizedBox(width: 6),
            Text('Új session', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _BigStart extends StatelessWidget {
  final VoidCallback? onTap;
  const _BigStart({this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Indítás',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFC6E8D6), Color(0xFF86BFA6), Color(0xFF5E9985)], stops: [0, 0.55, 1]),
              boxShadow: [
                BoxShadow(color: C.moon.withValues(alpha: 0.08), spreadRadius: 10),
                BoxShadow(color: C.moon.withValues(alpha: 0.04), spreadRadius: 22),
                BoxShadow(color: C.moon.withValues(alpha: 0.30), blurRadius: 40, offset: const Offset(0, 18)),
              ],
            ),
            child: const Icon(Icons.play_arrow_rounded, size: 56, color: C.bg),
          ),
        ),
      );
}

class _NowPlayingBar extends StatelessWidget {
  final CsendPlayer player;
  const _NowPlayingBar({required this.player});
  @override
  Widget build(BuildContext context) {
    final left = player.remaining;
    return GestureDetector(
      onTap: () => Navigator.push(context, PlayerScreen.route()),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(player.session?.name ?? '', style: Theme.of(context).textTheme.titleMedium),
              Text(left == null ? 'Időzítő nélkül' : 'még ${fmtDuration(left)}', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          IconButton(
            iconSize: 34,
            color: C.moon,
            icon: Icon(player.status == PlayerStatus.playing ? Icons.pause_circle_filled : Icons.play_circle_fill),
            onPressed: player.toggle,
          ),
          IconButton(color: C.muted, icon: const Icon(Icons.stop_rounded), onPressed: player.stop),
        ]),
      ),
    );
  }
}

class _DetailsSheet extends StatelessWidget {
  final Session session;
  final VoidCallback onStart;
  const _DetailsSheet({required this.session, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final last = session.lastPlayed;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(session.name, style: tt.titleLarge),
                Text('${session.layers.length} hangsáv${last == null ? '' : ' · utoljára ${last.month}.${last.day}.'}', style: tt.bodySmall),
              ]),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz, color: C.muted),
              color: C.surf2,
              onSelected: (v) async {
                if (v == 'delete') {
                  Navigator.pop(context);
                  await SessionStore.instance.remove(session.id);
                } else if (v == 'copy') {
                  Navigator.pop(context);
                  final st = SessionStore.instance;
                  await st.upsert(Session(id: st.newId(), name: '${session.name} (másolat)', timer: session.timer, layers: session.layers));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'copy', child: Text('Másolat')),
                PopupMenuItem(value: 'delete', child: Text('Törlés')),
              ],
            ),
          ]),
          const SizedBox(height: 8),
          for (final l in session.layers)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _IconDot(def: soundOf(l)),
              title: Text(soundOf(l).name),
              subtitle: Text(describeLayer(l), style: tt.bodySmall),
            ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.timer_outlined, color: C.moon, size: 18),
              const SizedBox(width: 8),
              const Text('Időzítő'),
              const Spacer(),
              Text(session.timer.minutes == null ? 'nincs' : '${session.timer.minutes} perc, ${session.timer.fadeOutSec} mp leúszás', style: tt.bodySmall),
            ]),
          ),
          Row(children: [
            Expanded(
              flex: 10,
              child: SoftButton('Szerkesztés', onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(MaterialPageRoute(builder: (_) => EditorScreen(session: session)));
              }),
            ),
            const SizedBox(width: 10),
            Expanded(flex: 14, child: FilledButton(onPressed: onStart, child: const Text('Indítás'))),
          ]),
        ]),
      ),
    );
  }
}

class _IconDot extends StatelessWidget {
  final SoundDef def;
  const _IconDot({required this.def});
  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: C.surf2, borderRadius: BorderRadius.circular(12)),
        child: Icon(def.icon, size: 18, color: def.tint),
      );
}

class IconDot extends _IconDot {
  const IconDot({required super.def});
}
