// Háttér-isolate, ami a keverőt futtatja és a kész PCM-et a flutter_soloud
// buffer streambe tölti. A főszál csak üzeneteket küld (session, csúszka, szünet),
// így a UI soha nem akaszthatja meg a hangot, és fordítva.
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../model/session.dart';
import 'dsp.dart';
import 'layer_factory.dart';
import 'mixer.dart';

/// Ennyivel jár a generálás a lejátszás előtt. Ennél kevesebb = gyorsabb reakció
/// a csúszkákra, több = nagyobb tartalék, ha a telefon egy pillanatra leterhelt.
const double leadSeconds = 1.0;
const int chunkFrames = 4410; // 0,1 mp

sealed class WorkerCommand {}

class LoadSession extends WorkerCommand {
  final String sessionJson;
  final int seed;
  LoadSession(this.sessionJson, this.seed);
}

class SetRunning extends WorkerCommand {
  final bool running;
  SetRunning(this.running);
}

class SetTimer extends WorkerCommand {
  final int? millis;
  final int fadeOutMillis;
  SetTimer(this.millis, this.fadeOutMillis);
}

class SetRemaining extends WorkerCommand {
  final int millis;
  SetRemaining(this.millis);
}

/// A lejátszás eddig ennyit fogyasztott (a főszál méri a SoLoudtól).
class Consumed extends WorkerCommand {
  final int frames;
  Consumed(this.frames);
}

class UpdateLayer extends WorkerCommand {
  final int index;
  final String layerJson;
  UpdateLayer(this.index, this.layerJson);
}

/// A worker válaszai.
class WorkerStatus {
  final MixerState state;
  final int? remainingMillis;
  final int generatedFrames;
  WorkerStatus(this.state, this.remainingMillis, this.generatedFrames);
}

class WorkerArgs {
  final SendPort toMain;
  final AudioSource stream;
  WorkerArgs(this.toMain, this.stream);
}

@pragma('vm:entry-point')
void renderWorkerMain(WorkerArgs args) {
  final inbox = ReceivePort();
  args.toMain.send(inbox.sendPort);

  final mixer = Mixer();
  final out = Float32List(chunkFrames * 2);
  var generated = 0, consumed = 0;
  var running = false;
  var ended = false;
  Session? session;

  void report() => args.toMain.send(WorkerStatus(mixer.state, mixer.remaining?.inMilliseconds, generated));

  void fill() {
    if (!running || ended) return;
    while (generated - consumed < (leadSeconds * sampleRate)) {
      mixer.render(out, chunkFrames);
      SoLoud.instance.addAudioDataStream(args.stream, out.buffer.asUint8List());
      generated += chunkFrames;
      if (mixer.state == MixerState.finished) {
        // Még egy kis csend a végére, hogy a leúsztatás biztosan teljesen lefusson.
        out.fillRange(0, out.length, 0);
        SoLoud.instance.addAudioDataStream(args.stream, out.buffer.asUint8List());
        generated += chunkFrames;
        SoLoud.instance.setDataIsEnded(args.stream);
        ended = true;
        break;
      }
    }
    report();
  }

  inbox.listen((msg) {
    switch (msg) {
      case LoadSession(:final sessionJson, :final seed):
        session = Session.decode(sessionJson);
        loadSession(mixer, session!, seed);
        mixer.play(); // 1 mp S-görbés felúsztatás az első mintától
        running = true;
        fill();
      case SetRunning(running: final r):
        running = r;
        fill();
      case SetTimer(:final millis, :final fadeOutMillis):
        mixer.setTimer(millis == null ? null : Duration(milliseconds: millis), fadeOut: Duration(milliseconds: fadeOutMillis));
        report();
      case SetRemaining(:final millis):
        mixer.setRemaining(Duration(milliseconds: millis));
        report();
      case Consumed(:final frames):
        consumed = frames;
        fill();
      case UpdateLayer(:final index, :final layerJson):
        final c = LayerConfig.fromJson((jsonDecode(layerJson) as Map).cast<String, Object?>());
        final layer = mixer.layers.where((l) => l.id == '$index').firstOrNull;
        if (layer != null) {
          applyLayerParams(layer, c);
        } else {
          final g = createGenerator(c, DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
          if (g != null) mixer.layers.add(Layer('$index', g, volume: c.volume, muted: c.muted));
        }
      case 'dispose':
        inbox.close();
    }
  });
}
