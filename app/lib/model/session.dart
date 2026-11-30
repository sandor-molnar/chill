// Csend – mentett session (platformfüggetlen JSON, lásd a specifikáció "Session formátum" részét).
import 'dart:convert';

enum LayerType { noise, loop, event, vehicle }

/// Egy hangsáv beállításai. A típusonkénti csúszkák a [params]-ban vannak (0..1 értékek,
/// tartományoknál [min, max] lista, választásoknál szöveglista), így új sávtípus
/// a formátum megváltoztatása nélkül bővíthető.
class LayerConfig {
  final LayerType type;

  /// noise: preset (white | pink | brown | wind | fan | rain), loop: hangazonosító, event: mintakészlet.
  final String source;
  final double volume;
  final bool muted;
  final Map<String, Object?> params;

  const LayerConfig({
    required this.type,
    required this.source,
    this.volume = 0.7,
    this.muted = false,
    this.params = const {},
  });

  LayerConfig copyWith({double? volume, bool? muted, Map<String, Object?>? params}) => LayerConfig(
        type: type,
        source: source,
        volume: volume ?? this.volume,
        muted: muted ?? this.muted,
        params: params ?? this.params,
      );

  double param(String key, double fallback) => (params[key] as num?)?.toDouble() ?? fallback;

  Map<String, Object?> toJson() => {
        'type': type.name,
        _sourceKey(type): source,
        'volume': volume,
        if (muted) 'muted': true,
        ...params,
      };

  static String _sourceKey(LayerType t) => switch (t) {
        LayerType.noise => 'preset',
        LayerType.loop => 'sound',
        LayerType.event => 'pool',
        LayerType.vehicle => 'vehicle',
      };

  factory LayerConfig.fromJson(Map<String, Object?> j) {
    final type = LayerType.values.byName(j['type'] as String);
    final sk = _sourceKey(type);
    final params = Map<String, Object?>.of(j)..removeWhere((k, _) => k == 'type' || k == sk || k == 'volume' || k == 'muted');
    return LayerConfig(
      type: type,
      source: j[sk] as String,
      volume: (j['volume'] as num?)?.toDouble() ?? 0.7,
      muted: j['muted'] == true,
      params: params,
    );
  }
}

class TimerConfig {
  /// null = végtelen
  final int? minutes;
  final int fadeOutSec;
  const TimerConfig({this.minutes = 45, this.fadeOutSec = 20});

  Map<String, Object?> toJson() => {'minutes': minutes, 'fadeOutSec': fadeOutSec};
  factory TimerConfig.fromJson(Map<String, Object?> j) =>
      TimerConfig(minutes: (j['minutes'] as num?)?.toInt(), fadeOutSec: (j['fadeOutSec'] as num?)?.toInt() ?? 20);
}

class Session {
  final String id;
  final String name;
  final TimerConfig timer;
  final List<LayerConfig> layers;
  final DateTime? lastPlayed;

  const Session({required this.id, required this.name, this.timer = const TimerConfig(), this.layers = const [], this.lastPlayed});

  Session copyWith({String? name, TimerConfig? timer, List<LayerConfig>? layers, DateTime? lastPlayed}) => Session(
        id: id,
        name: name ?? this.name,
        timer: timer ?? this.timer,
        layers: layers ?? this.layers,
        lastPlayed: lastPlayed ?? this.lastPlayed,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'timer': timer.toJson(),
        'layers': [for (final l in layers) l.toJson()],
        if (lastPlayed != null) 'lastPlayed': lastPlayed!.toIso8601String(),
      };

  factory Session.fromJson(Map<String, Object?> j) => Session(
        id: j['id'] as String,
        name: j['name'] as String,
        timer: j['timer'] == null ? const TimerConfig() : TimerConfig.fromJson((j['timer'] as Map).cast<String, Object?>()),
        layers: [for (final l in (j['layers'] as List? ?? const [])) LayerConfig.fromJson((l as Map).cast<String, Object?>())],
        lastPlayed: j['lastPlayed'] == null ? null : DateTime.tryParse(j['lastPlayed'] as String),
      );

  String encode() => jsonEncode(toJson());
  static Session decode(String s) => Session.fromJson((jsonDecode(s) as Map).cast<String, Object?>());
}

/// Első indításkor megjelenő alap sessionök (csak generált hangokból, így fájl nélkül is szólnak).
const defaultSessions = <Session>[
  Session(id: 'storm', name: 'Esős éjszaka', timer: TimerConfig(minutes: 45), layers: [
    LayerConfig(type: LayerType.noise, source: 'rain', volume: 0.8, params: {'intensity': 0.7, 'muffle': 0.3}),
    LayerConfig(type: LayerType.noise, source: 'wind', volume: 0.5, params: {'gusts': 0.6}),
    LayerConfig(type: LayerType.noise, source: 'brown', volume: 0.25),
  ]),
  Session(id: 'fan', name: 'Ventilátor', timer: TimerConfig(minutes: 60), layers: [
    LayerConfig(type: LayerType.noise, source: 'fan', volume: 0.8, params: {'speed': 0.5}),
  ]),
  Session(id: 'focus', name: 'Fókusz barna zaj', timer: TimerConfig(minutes: null), layers: [
    LayerConfig(type: LayerType.noise, source: 'brown', volume: 0.7),
  ]),
];
