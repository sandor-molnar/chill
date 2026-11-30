// Csend – kódból generált zajok (a prototypes/noise/dsp.mjs Dart-átirata).
// Mintánként futó, allokációmentes render-ciklusok, hogy egy háttér-isolate-ben
// stabilan, GC-szünetek nélkül fusson.
import 'dart:math' as math;
import 'dart:typed_data';

const int sampleRate = 44100;

/// mulberry32: gyors, determinisztikus, seedelhető véletlenforrás.
class Rng {
  int _s;
  Rng(int seed) : _s = seed & 0xffffffff;

  /// [0,1)
  double next() {
    _s = (_s + 0x6d2b79f5) & 0xffffffff;
    int t = _s;
    t = _imul(t ^ (t >> 15), t | 1);
    t ^= (t + _imul(t ^ (t >> 7), t | 61)) & 0xffffffff;
    return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0;
  }

  /// [-1,1)
  double bi() => next() * 2 - 1;

  double gauss() {
    final u = math.max(next(), 1e-12), v = next();
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }

  static int _imul(int a, int b) => (a * b) & 0xffffffff;
}

enum FilterType { lowPass, highPass, bandPass }

/// RBJ biquad (Audio EQ Cookbook).
class Biquad {
  final FilterType type;
  double freq = 1000, q = 0.707;
  double _b0 = 1, _b1 = 0, _b2 = 0, _a1 = 0, _a2 = 0;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;

  Biquad(this.type, double freq, [double q = 0.707]) {
    set(freq, q);
  }

  void set(double f, [double? qq]) {
    freq = f;
    q = qq ?? q;
    final w = 2 * math.pi * math.min(f, sampleRate * 0.45) / sampleRate;
    final cw = math.cos(w), sw = math.sin(w), a = sw / (2 * q);
    double b0, b1, b2;
    switch (type) {
      case FilterType.lowPass:
        b0 = (1 - cw) / 2;
        b1 = 1 - cw;
        b2 = b0;
      case FilterType.highPass:
        b0 = (1 + cw) / 2;
        b1 = -(1 + cw);
        b2 = b0;
      case FilterType.bandPass:
        b0 = a;
        b1 = 0;
        b2 = -a;
    }
    final a0 = 1 + a;
    _b0 = b0 / a0;
    _b1 = b1 / a0;
    _b2 = b2 / a0;
    _a1 = -2 * cw / a0;
    _a2 = (1 - a) / a0;
  }

  double tick(double x) {
    final y = _b0 * x + _b1 * _x1 + _b2 * _x2 - _a1 * _y1 - _a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}

/// Ornstein–Uhlenbeck bolyongás [0,1] között: középérték felé húzó random walk.
class Wander {
  final Rng rng;
  double mean, sigma, rate, x;
  Wander(this.rng, this.mean, this.sigma, this.rate) : x = mean;

  double step(double dt) {
    x += rate * (mean - x) * dt + sigma * math.sqrt(dt) * rng.gauss();
    if (x < 0) x = -x * 0.5;
    if (x > 1) x = 1 - (x - 1) * 0.5;
    return x;
  }
}

double _smooth(double cur, double target, double coef) => cur + (target - cur) * coef;

class _Pink {
  double b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
  double tick(double w) {
    b0 = 0.99886 * b0 + w * 0.0555179;
    b1 = 0.99332 * b1 + w * 0.0750759;
    b2 = 0.96900 * b2 + w * 0.1538520;
    b3 = 0.86650 * b3 + w * 0.3104856;
    b4 = 0.55000 * b4 + w * 0.5329522;
    b5 = -0.7616 * b5 - w * 0.0168980;
    final p = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362;
    b6 = w * 0.115926;
    return p * 0.11;
  }
}

class _Brown {
  double y = 0;
  double tick(double w) {
    y = (y + 0.02 * w) / 1.02;
    return y * 3.5;
  }
}

/// Egy hangforrás: a megadott sztereó pufferekhez HOZZÁADJA a saját jelét.
abstract class Generator {
  void render(Float32List left, Float32List right, int count);
}

/// Szín: 0 = fehér, 0.5 = rózsaszín, 1 = barna.
class ColoredNoise implements Generator {
  double color;
  final List<Rng> _rng;
  final _pink = [_Pink(), _Pink()];
  final _brown = [_Brown(), _Brown()];

  ColoredNoise(int seed, [this.color = 0.5]) : _rng = [Rng(seed), Rng(seed + 7919)];

  @override
  void render(Float32List left, Float32List right, int count) {
    final c = color.clamp(0.0, 1.0);
    final gw = c < 0.5 ? math.cos(c * math.pi) : 0.0;
    final gp = c < 0.5 ? math.sin(c * math.pi) : math.cos((c - 0.5) * math.pi);
    final gb = c > 0.5 ? math.sin((c - 0.5) * math.pi) : 0.0;
    for (var k = 0; k < 2; k++) {
      final out = k == 0 ? left : right;
      final rng = _rng[k], pink = _pink[k], brown = _brown[k];
      for (var i = 0; i < count; i++) {
        final w = rng.bi();
        out[i] += 0.4 * w * gw + pink.tick(w) * gp + brown.tick(w) * gb;
      }
    }
  }
}

/// Szél: rózsaszín zaj sávszűrőn, vándorló erősséggel. gusts: 0 = egyenletes, 1 = lökéses.
class Wind implements Generator {
  late final Wander _strength, _sway;
  final List<Rng> _rng;
  final _pink = [_Pink(), _Pink()];
  final _body = [Biquad(FilterType.bandPass, 400, 0.9), Biquad(FilterType.bandPass, 400, 0.9)];
  final _whistle = [Biquad(FilterType.bandPass, 900, 9), Biquad(FilterType.bandPass, 900, 9)];
  final _lp = [Biquad(FilterType.lowPass, 2800, 0.7), Biquad(FilterType.lowPass, 2800, 0.7)];
  double _s = 0.45, _p = 0.5, _st = 0.45, _sw = 0.5;
  int _cnt = 0;

  Wind(int seed, [double gusts = 0.5]) : _rng = [Rng(seed), Rng(seed + 104729)] {
    final mr = Rng(seed ^ 0xa5a5);
    _strength = Wander(mr, 0.45, 0.08 + gusts * 0.45, 0.25 + gusts * 0.4);
    _sway = Wander(mr, 0.5, 0.15, 0.3);
  }

  set gusts(double g) {
    _strength.sigma = 0.08 + g * 0.45;
    _strength.rate = 0.25 + g * 0.4;
  }

  @override
  void render(Float32List left, Float32List right, int count) {
    for (var i = 0; i < count; i++) {
      if (_cnt-- <= 0) {
        _cnt = 64;
        _st = _strength.step(64 / sampleRate);
        _sw = _sway.step(64 / sampleRate);
        for (var k = 0; k < 2; k++) {
          _body[k].set(180 + 1100 * math.pow(_st, 1.6).toDouble(), 0.7 + _st * 0.8);
          _whistle[k].set(700 + 1300 * _st, 9);
        }
      }
      _s = _smooth(_s, _st, 0.002);
      _p = _smooth(_p, _sw, 0.002);
      final gain = 0.25 + 0.95 * _s * _s;
      final wh = math.max(0.0, _s - 0.55) * 0.9;
      final panL = math.cos(_p * math.pi / 2) * 1.2, panR = math.sin(_p * math.pi / 2) * 1.2;
      for (var k = 0; k < 2; k++) {
        final x = _pink[k].tick(_rng[k].bi()) * 4.4;
        final y = _lp[k].tick(_body[k].tick(x) * gain + _whistle[k].tick(x) * wh);
        if (k == 0) {
          left[i] += y * panL;
        } else {
          right[i] += y * panR;
        }
      }
    }
  }
}

/// Ventilátor: tompított barna+rózsaszín alap, lapát-moduláció, halk motorzúgás.
class Fan implements Generator {
  double speed;
  final List<Rng> _rng;
  final _pink = [_Pink(), _Pink()], _pinkAir = [_Pink(), _Pink()];
  final _brown = [_Brown(), _Brown()];
  final _lp = [Biquad(FilterType.lowPass, 900, 0.6), Biquad(FilterType.lowPass, 900, 0.6)];
  final _air = [Biquad(FilterType.bandPass, 1600, 0.8), Biquad(FilterType.bandPass, 1600, 0.8)];
  late final Wander _jit;
  double _ph = 0, _hum = 0, _j = 0.5, _jt = 0.5;
  int _cnt = 0;

  Fan(int seed, [this.speed = 0.5]) : _rng = [Rng(seed), Rng(seed + 31337)] {
    _jit = Wander(Rng(seed ^ 0x51), 0.5, 0.05, 1.0);
  }

  @override
  void render(Float32List left, Float32List right, int count) {
    final blade = 12 + speed * 10;
    for (var i = 0; i < count; i++) {
      if (_cnt-- <= 0) {
        _cnt = 128;
        _jt = _jit.step(128 / sampleRate);
      }
      _j = _smooth(_j, _jt, 0.001);
      _ph += blade * (0.97 + 0.06 * _j) / sampleRate;
      if (_ph >= 1) _ph -= 1;
      _hum += 100 / sampleRate;
      if (_hum >= 1) _hum -= 1;
      final am = 1 + 0.06 * math.sin(2 * math.pi * _ph);
      final motor = 0.004 * math.sin(2 * math.pi * _hum) + 0.002 * math.sin(4 * math.pi * _hum);
      for (var k = 0; k < 2; k++) {
        final w = _rng[k].bi();
        final base = _lp[k].tick(_brown[k].tick(w) * 0.8 + _pink[k].tick(w) * 0.5);
        final air = _air[k].tick(_pinkAir[k].tick(_rng[k].bi())) * 0.35 * speed;
        final y = (base + air) * am * 0.9 + motor;
        if (k == 0) {
          left[i] += y;
        } else {
          right[i] += y;
        }
      }
    }
  }
}

class _Drop {
  double env = 0, decay = 0;
  final Biquad bp = Biquad(FilterType.bandPass, 3000, 3);
  bool active = false;
}

/// Távoli eső: szűrt zaj-suhogás + sűrű, apró cseppek. A cseppek fix méretű
/// készletből jönnek (nincs allokáció a hangszálban).
class RainBed implements Generator {
  double intensity;
  final List<Rng> _rng;
  final _pink = [_Pink(), _Pink()];
  final List<Biquad> _hp = [Biquad(FilterType.highPass, 350, 0.7), Biquad(FilterType.highPass, 350, 0.7)];
  final List<Biquad> _lp = [Biquad(FilterType.lowPass, 6000, 0.7), Biquad(FilterType.lowPass, 6000, 0.7)];
  final List<List<_Drop>> _drops = [List.generate(48, (_) => _Drop()), List.generate(48, (_) => _Drop())];
  late final Wander _mod;
  double _m, _mt;
  int _cnt = 0;

  RainBed(int seed, [this.intensity = 0.6, double muffle = 0.2])
      : _rng = [Rng(seed), Rng(seed + 65537)],
        _m = intensity,
        _mt = intensity {
    _mod = Wander(Rng(seed ^ 0x77), intensity, 0.06, 0.15);
    this.muffle = muffle;
  }

  set muffle(double v) {
    final f = 7000 - v.clamp(0.0, 1.0) * 5500;
    for (final lp in _lp) {
      lp.set(f);
    }
  }

  @override
  void render(Float32List left, Float32List right, int count) {
    _mod.mean = intensity;
    for (var i = 0; i < count; i++) {
      if (_cnt-- <= 0) {
        _cnt = 256;
        _mt = _mod.step(256 / sampleRate);
      }
      _m = _smooth(_m, _mt, 0.0005);
      final rate = 150 + 1400 * _m;
      for (var k = 0; k < 2; k++) {
        final rng = _rng[k], drops = _drops[k];
        if (rng.next() < rate / sampleRate) {
          for (final dr in drops) {
            if (!dr.active) {
              dr.active = true;
              dr.bp.set(1800 + rng.next() * 5200, 2.5 + rng.next() * 3);
              dr.env = 0.15 + 0.85 * math.pow(rng.next(), 3).toDouble();
              dr.decay = math.exp(-1 / (sampleRate * (0.002 + 0.01 * rng.next())));
              break;
            }
          }
        }
        var d = 0.0;
        for (final dr in drops) {
          if (!dr.active) continue;
          d += dr.bp.tick(rng.bi() * dr.env);
          dr.env *= dr.decay;
          if (dr.env < 1e-3) dr.active = false;
        }
        final hiss = _hp[k].tick(_pink[k].tick(rng.bi())) * (0.5 + 0.8 * _m);
        final y = _lp[k].tick(hiss + d * 0.7);
        if (k == 0) {
          left[i] += y;
        } else {
          right[i] += y;
        }
      }
    }
  }
}

double smoothstep(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t * (3 - 2 * t));

/// ±0.9-ig lineáris, fölötte lágyan hajlik, ±1-et sosem éri el.
double softClip(double x) {
  final a = x.abs();
  if (a <= 0.9) return x;
  final y = 0.9 + 0.1 * _tanh((a - 0.9) / 0.1);
  return x < 0 ? -y : y;
}

double _tanh(double x) {
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

/// Csúcslimiter (1 ms felfutás, 250 ms elengedés, ~ -1 dBFS) + soft clip.
class Limiter {
  double _env = 0;
  static const double threshold = 0.89;
  final double _att = math.exp(-1 / (sampleRate * 0.001));
  final double _rel = math.exp(-1 / (sampleRate * 0.25));

  /// Helyben dolgozik; [gain] mintánkénti fő-erősítést ad (fade).
  void process(Float32List left, Float32List right, int count, double Function(int i) gain) {
    for (var i = 0; i < count; i++) {
      final g = gain(i);
      var l = left[i] * g, r = right[i] * g;
      final pk = math.max(l.abs(), r.abs());
      _env = pk > _env ? _att * _env + (1 - _att) * pk : _rel * _env + (1 - _rel) * pk;
      if (_env > threshold) {
        final lg = threshold / _env;
        l *= lg;
        r *= lg;
      }
      left[i] = softClip(l);
      right[i] = softClip(r);
    }
  }
}
