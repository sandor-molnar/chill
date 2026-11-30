import 'package:flutter/material.dart';

import '../audio/player.dart';
import '../model/session.dart';
import '../model/session_store.dart';
import 'catalog.dart';
import 'home_screen.dart' show IconDot;
import 'theme.dart';
import 'timer_screen.dart';

/// Session szerkesztő: név, korlátlan számú hangsáv, időzítő. Ha épp ez a session szól,
/// a csúszkák élőben hallatszanak.
class EditorScreen extends StatefulWidget {
  final Session session;
  final bool isNew;
  const EditorScreen({super.key, required this.session, this.isNew = false});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late Session s = widget.session;
  late final _name = TextEditingController(text: widget.session.name);
  bool _structureChanged = false;

  bool get _isLive {
    final p = CsendPlayer.instance;
    return p.status != PlayerStatus.idle && p.session?.id == s.id;
  }

  void _setLayer(int i, LayerConfig c) {
    setState(() => s = s.copyWith(layers: [...s.layers]..[i] = c));
    if (_isLive && !_structureChanged) CsendPlayer.instance.updateLayer(i, c);
  }

  Future<void> _save() async {
    final saved = s.copyWith(name: _name.text.trim().isEmpty ? 'Névtelen' : _name.text.trim());
    await SessionStore.instance.upsert(saved);
    await SessionStore.instance.select(saved.id);
    if (_isLive && _structureChanged) await CsendPlayer.instance.start(saved);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _add() async {
    final def = await Navigator.push<SoundDef>(context, MaterialPageRoute(builder: (_) => const PickerScreen()));
    if (def == null) return;
    setState(() {
      s = s.copyWith(layers: [...s.layers, def.newLayer()]);
      _structureChanged = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(actions: [TextButton(onPressed: _save, child: const Text('Mentés', style: TextStyle(color: C.moon)))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
        TextField(
          controller: _name,
          style: tt.headlineMedium,
          decoration: const InputDecoration(border: InputBorder.none, hintText: 'Session neve'),
        ),
        if (_isLive && _structureChanged)
          Text('Mentéskor újraindul az új hangsávokkal.', style: tt.bodySmall?.copyWith(color: C.lamp)),
        const SizedBox(height: 8),
        for (var i = 0; i < s.layers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Dismissible(
              key: ObjectKey(s.layers[i]),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                decoration: BoxDecoration(color: C.surf2, borderRadius: BorderRadius.circular(18)),
                child: const Icon(Icons.delete_outline, color: C.lamp),
              ),
              onDismissed: (_) => setState(() {
                s = s.copyWith(layers: [...s.layers]..removeAt(i));
                _structureChanged = true;
              }),
              child: _TrackCard(
                layer: s.layers[i],
                onChanged: (c) => _setLayer(i, c),
                onOpen: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => LayerSettingsScreen(layer: s.layers[i], onChanged: (c) => _setLayer(i, c))));
                  setState(() {});
                },
              ),
            ),
          ),
        if (s.layers.length > 12)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('Sok sáv szól egyszerre: ez több akkut fogyaszthat.', style: tt.bodySmall?.copyWith(color: C.lamp)),
          ),
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _add,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line, width: 1.5)),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.add, size: 18, color: C.muted),
              SizedBox(width: 6),
              Text('Hangsáv hozzáadása', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            final t = await Navigator.push<TimerConfig>(context, MaterialPageRoute(builder: (_) => TimerScreen(initial: s.timer)));
            if (t != null) setState(() => s = s.copyWith(timer: t));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.timer_outlined, color: C.moon, size: 18),
              const SizedBox(width: 8),
              const Text('Időzítő'),
              const Spacer(),
              Text(s.timer.minutes == null ? 'nincs' : '${s.timer.minutes} perc, ${s.timer.fadeOutSec} mp leúszás', style: tt.bodySmall),
              const Icon(Icons.chevron_right, color: C.muted),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _TrackCard extends StatelessWidget {
  final LayerConfig layer;
  final ValueChanged<LayerConfig> onChanged;
  final VoidCallback onOpen;
  const _TrackCard({required this.layer, required this.onChanged, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final def = soundOf(layer);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
      decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        InkWell(
          onTap: onOpen,
          child: Row(children: [
            IconDot(def: def),
            const SizedBox(width: 10),
            Expanded(child: Text(def.name, style: Theme.of(context).textTheme.titleMedium)),
            IconButton(
              icon: Icon(layer.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined, color: C.muted, size: 20),
              onPressed: () => onChanged(layer.copyWith(muted: !layer.muted)),
            ),
            const Icon(Icons.chevron_right, color: C.muted),
            const SizedBox(width: 8),
          ]),
        ),
        Slider(value: layer.volume, onChanged: layer.muted ? null : (v) => onChanged(layer.copyWith(volume: v))),
      ]),
    );
  }
}

/// Egy sáv részletes beállításai (hangerő + a típus érthető csúszkái).
class LayerSettingsScreen extends StatefulWidget {
  final LayerConfig layer;
  final ValueChanged<LayerConfig> onChanged;
  const LayerSettingsScreen({super.key, required this.layer, required this.onChanged});

  @override
  State<LayerSettingsScreen> createState() => _LayerSettingsScreenState();
}

class _LayerSettingsScreenState extends State<LayerSettingsScreen> {
  late LayerConfig l = widget.layer;

  void _set(LayerConfig c) {
    setState(() => l = c);
    widget.onChanged(c);
  }

  @override
  Widget build(BuildContext context) {
    final def = soundOf(l);
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Row(children: [IconDot(def: def), const SizedBox(width: 12), Text(def.name, style: tt.titleLarge)]),
        const SizedBox(height: 20),
        _ParamRow(label: 'Hangerő', value: '${(l.volume * 100).round()}%', child: Slider(value: l.volume, onChanged: (v) => _set(l.copyWith(volume: v)))),
        for (final p in def.params)
          _ParamRow(
            label: p.label,
            value: p.describe(l.param(p.key, p.initial)),
            child: Slider(value: l.param(p.key, p.initial), onChanged: (v) => _set(l.copyWith(params: {...l.params, p.key: v}))),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(16)),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Némítva'),
            value: l.muted,
            onChanged: (v) => _set(l.copyWith(muted: v)),
          ),
        ),
        const SizedBox(height: 16),
        Text('Ha ez a session épp szól, minden változás azonnal hallható.', style: tt.bodySmall),
      ]),
    );
  }
}

class _ParamRow extends StatelessWidget {
  final String label, value;
  final Widget child;
  const _ParamRow({required this.label, required this.value, required this.child});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(children: [Text(label), const Spacer(), Text(value, style: Theme.of(context).textTheme.bodySmall)]),
        ),
        child,
      ]);
}

/// Hang választó kategóriákkal és kereséssel.
class PickerScreen extends StatefulWidget {
  const PickerScreen({super.key});
  @override
  State<PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends State<PickerScreen> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final items = catalog.where((d) => q.isEmpty || d.name.toLowerCase().contains(q.toLowerCase())).toList();
    final cats = <String>{for (final d in items) d.category};
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Text('Új hangsáv', style: tt.headlineMedium),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => q = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, color: C.muted),
            hintText: 'Keresés: eső, szél, zaj…',
            hintStyle: const TextStyle(color: C.muted),
            filled: true,
            fillColor: C.surf,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        for (final c in cats) ...[
          Section(c),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
            children: [
              for (final d in items.where((d) => d.category == c))
                Opacity(
                  opacity: d.available ? 1 : 0.4,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: d.available ? () => Navigator.pop(context, d) : null,
                    child: Container(
                      decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(16)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(d.icon, color: d.tint, size: 26),
                        const SizedBox(height: 6),
                        Text(d.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                        if (!d.available) const Text('hamarosan', style: TextStyle(fontSize: 10, color: C.muted)),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text('A tiszta zajok, a szél és az eső kódból szólnak: nem foglalnak helyet és sosem ismétlődnek. A felvétel-alapú hangok a szabad licencű gyűjtés után jönnek.',
            style: tt.bodySmall),
      ]),
    );
  }
}
