import 'dart:typed_data';

import 'package:csend/audio/dsp.dart';
import 'package:csend/audio/layer_factory.dart';
import 'package:csend/audio/mixer.dart';
import 'package:csend/model/session.dart';
import 'package:flutter_test/flutter_test.dart';

double peak(Float32List b) => b.fold(0.0, (m, x) => x.abs() > m ? x.abs() : m);

Mixer mixerFor(Session s) {
  final m = Mixer();
  loadSession(m, s, 1234);
  return m;
}

void main() {
  test('minden zajgenerátor véges, nem néma, és a kimenet sosem éri el a ±1-et', () {
    for (final src in ['white', 'pink', 'brown', 'wind', 'fan', 'rain']) {
      final m = mixerFor(Session(id: src, name: src, timer: const TimerConfig(minutes: null), layers: [
        LayerConfig(type: LayerType.noise, source: src, volume: 1.0),
        LayerConfig(type: LayerType.noise, source: src, volume: 1.0), // két példány: limiter próbája
      ]));
      m.play();
      final out = Float32List(sampleRate * 2 * 5);
      m.render(out, sampleRate * 5);
      expect(out.every((x) => x.isFinite), isTrue, reason: src);
      expect(peak(out), lessThan(1.0), reason: src);
      expect(peak(Float32List.sublistView(out, sampleRate * 4)), greaterThan(0.05), reason: src);
    }
  });

  test('felúsztatás: 1 mp alatt S-görbén 0-ról a teljes szintre', () {
    final m = mixerFor(defaultSessions.last);
    m.play();
    final out = Float32List(sampleRate * 2 * 2);
    m.render(out, sampleRate * 2);
    final first = peak(Float32List.sublistView(out, 0, 200)); // első ~2 ms
    final quarter = peak(Float32List.sublistView(out, (sampleRate * 0.2).round() * 2, (sampleRate * 0.3).round() * 2));
    final full = peak(Float32List.sublistView(out, (sampleRate * 1.5).round() * 2));
    expect(first, lessThan(0.01));
    expect(quarter, lessThan(full * 0.5));
    expect(full, greaterThan(0.1));
  });

  test('időzítő: a hang órájához kötve áll le, leúsztatással', () {
    var finished = false;
    final m = mixerFor(defaultSessions.last)..onFinished = () => finished = true;
    m.setTimer(const Duration(seconds: 3), fadeOut: const Duration(seconds: 1));
    m.play();
    final out = Float32List(sampleRate * 2);
    for (var s = 0; s < 2; s++) {
      m.render(out, sampleRate);
    }
    expect(finished, isFalse);
    m.render(out, sampleRate ~/ 2);
    expect(m.state, MixerState.finishing); // 2 mp után már leúszik
    m.render(out, sampleRate);
    expect(finished, isTrue);
    expect(m.state, MixerState.finished);
    m.render(out, sampleRate);
    expect(peak(out), 0);
  });

  test('szünet megállítja az időzítőt, folytatás újra felúsztat', () {
    final m = mixerFor(defaultSessions.last);
    m.setTimer(const Duration(minutes: 10));
    m.play();
    final out = Float32List(sampleRate * 2);
    m.render(out, sampleRate);
    m.pause();
    m.render(out, sampleRate);
    expect(m.state, MixerState.paused);
    final before = m.remaining;
    m.render(out, sampleRate);
    expect(m.remaining, before);
    expect(peak(out), 0);
    m.play();
    m.render(out, sampleRate);
    expect(m.state, MixerState.playing);
    expect(m.remaining! < before!, isTrue);
  });

  test('session JSON oda-vissza', () {
    final s = defaultSessions.first;
    final back = Session.decode(s.encode());
    expect(back.encode(), s.encode());
    expect(back.layers.first.param('intensity', 0), 0.7);
  });
}
