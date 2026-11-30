// A választható hangok és a hozzájuk tartozó, emberi nyelvű csúszkák.
import 'package:flutter/material.dart';

import '../model/session.dart';
import 'theme.dart';

class ParamDef {
  final String key;
  final String label;
  final double initial;
  final String Function(double v) describe;
  const ParamDef(this.key, this.label, this.initial, this.describe);
}

class SoundDef {
  final String id; // a LayerConfig.source értéke
  final String name;
  final String category;
  final IconData icon;
  final Color tint;
  final LayerType type;
  final List<ParamDef> params;

  /// false = a hangfájlok még nincsenek meg (Freesound-gyűjtés után jönnek).
  final bool available;
  const SoundDef(this.id, this.name, this.category, this.icon,
      {this.tint = C.moon, this.type = LayerType.noise, this.params = const [], this.available = true});

  LayerConfig newLayer() => LayerConfig(type: type, source: id, volume: 0.7, params: {for (final p in params) p.key: p.initial});
}

String _pct(double v) => '${(v * 100).round()}%';
String _three(double v, String a, String b, String c) => v < 0.34 ? a : (v < 0.67 ? b : c);

const catalog = <SoundDef>[
  SoundDef('rain', 'Eső', 'Természet', Icons.water_drop_outlined, params: [
    ParamDef('intensity', 'Intenzitás', 0.6, _rainIntensity),
    ParamDef('muffle', 'Tompítás', 0.2, _muffle),
  ]),
  SoundDef('wind', 'Szél', 'Természet', Icons.air, params: [ParamDef('gusts', 'Lökések', 0.5, _gusts)]),
  SoundDef('thunder', 'Mennydörgés', 'Természet', Icons.bolt_outlined, tint: C.lamp, type: LayerType.event, available: false),
  SoundDef('sea', 'Tenger', 'Természet', Icons.waves, tint: C.dusk, type: LayerType.loop, available: false),
  SoundDef('fire', 'Tábortűz', 'Természet', Icons.local_fire_department_outlined, tint: C.lamp, type: LayerType.loop, available: false),
  SoundDef('forest', 'Erdő', 'Természet', Icons.forest_outlined, type: LayerType.loop, available: false),
  SoundDef('train', 'Vonat', 'Helyszínek', Icons.train_outlined, tint: C.dusk, type: LayerType.vehicle, available: false),
  SoundDef('cafe', 'Kávézó', 'Helyszínek', Icons.local_cafe_outlined, tint: C.lamp, type: LayerType.loop, available: false),
  SoundDef('white', 'Fehér zaj', 'Tiszta zaj', Icons.graphic_eq),
  SoundDef('pink', 'Rózsaszín zaj', 'Tiszta zaj', Icons.graphic_eq),
  SoundDef('brown', 'Barna zaj', 'Tiszta zaj', Icons.graphic_eq),
  SoundDef('color', 'Állítható zaj', 'Tiszta zaj', Icons.tune, params: [ParamDef('color', 'Szín', 0.5, _color)]),
  SoundDef('fan', 'Ventilátor', 'Tiszta zaj', Icons.cyclone, params: [ParamDef('speed', 'Fordulat', 0.5, _speed)]),
];

String _rainIntensity(double v) => _three(v, 'szemerkélés', 'közepes', 'zuhé');
String _muffle(double v) => _three(v, 'tiszta', 'kissé tompa', 'ablakon át');
String _gusts(double v) => _three(v, 'egyenletes', 'változó', 'viharos lökések');
String _color(double v) => _three(v, 'fehér', 'rózsaszín', 'barna');
String _speed(double v) => _three(v, 'lassú', 'közepes', 'gyors');

SoundDef soundOf(LayerConfig c) =>
    catalog.firstWhere((s) => s.id == c.source, orElse: () => SoundDef(c.source, c.source, 'Egyéb', Icons.music_note));

/// Egysoros összefoglaló egy sávról (pl. "70% · közepes intenzitás").
String describeLayer(LayerConfig c) {
  final def = soundOf(c);
  final parts = [_pct(c.volume)];
  for (final p in def.params) {
    parts.add('${p.describe(c.param(p.key, p.initial))} ${p.label.toLowerCase()}');
  }
  return parts.join(' · ');
}
