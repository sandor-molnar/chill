// Session-beállításból élő generátor. A felvétel-alapú sávtípusok (loop, event, vehicle)
// a hangfájlok begyűjtése után kerülnek ide.
import '../model/session.dart';
import 'dsp.dart';
import 'mixer.dart';

Generator? createGenerator(LayerConfig c, int seed) {
  if (c.type != LayerType.noise) return null;
  return switch (c.source) {
    'white' => ColoredNoise(seed, 0.0),
    'pink' => ColoredNoise(seed, 0.5),
    'brown' => ColoredNoise(seed, 1.0),
    'color' => ColoredNoise(seed, c.param('color', 0.5)),
    'wind' => Wind(seed, c.param('gusts', 0.5)),
    'fan' => Fan(seed, c.param('speed', 0.5)),
    'rain' => RainBed(seed, c.param('intensity', 0.6), c.param('muffle', 0.2)),
    _ => null,
  };
}

/// Felépíti a keverő sávjait. Minden indítás új seedet kap, így nincs két egyforma éjszaka.
void loadSession(Mixer mixer, Session s, int seed) {
  mixer.layers.clear();
  for (var i = 0; i < s.layers.length; i++) {
    final c = s.layers[i];
    final g = createGenerator(c, seed + i * 1013);
    if (g == null) continue;
    mixer.layers.add(Layer('$i', g, volume: c.volume, muted: c.muted));
  }
  final m = s.timer.minutes;
  mixer.setTimer(m == null ? null : Duration(minutes: m), fadeOut: Duration(seconds: s.timer.fadeOutSec));
}

/// Futás közbeni paraméterváltás (csúszka) újraépítés nélkül.
void applyLayerParams(Layer layer, LayerConfig c) {
  layer.volume = c.volume;
  layer.muted = c.muted;
  final g = layer.generator;
  switch (g) {
    case ColoredNoise():
      if (c.source == 'color') g.color = c.param('color', 0.5);
    case Wind():
      g.gusts = c.param('gusts', 0.5);
    case Fan():
      g.speed = c.param('speed', 0.5);
    case RainBed():
      g.intensity = c.param('intensity', 0.6);
      g.muffle = c.param('muffle', 0.2);
    default:
  }
}
