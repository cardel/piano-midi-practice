/// De los bytes del archivo al veredicto del motor, pasando por la capa de
/// entrada MIDI.
///
/// El único eslabón que queda fuera es el descubrimiento de dispositivos del
/// paquete, que en Linux solo admite puertos ALSA marcados como hardware. Se
/// midió: los puertos de `snd-virmidi` son de tipo 0x000a0002, es decir
/// SOFTWARE, así que no hay forma de alimentar el plugin sin el piano físico.
/// Todo lo que este proyecto escribe sí queda cubierto aquí.
@Tags(['pieza-local'])
library;

import 'dart:io';

import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_midi_command/flutter_midi_command_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/midi/entrada.dart';
import 'package:app/midi/lector_smf.dart';
import 'package:app/sesion/motor.dart';

Cancion _cancion() =>
    LectorSmf(File('assets/canciones/saint-seiya-ost-elysium.mid')
            .readAsBytesSync())
        .leer()
        .conManos();

final _instrumento =
    MidiDevice('prueba', 'Piano de prueba', MidiDeviceType.serial, true);

MidiDataReceivedEvent _evento(MidiMessage mensaje) => MidiDataReceivedEvent(
      message: mensaje,
      device: _instrumento,
      transport: MidiTransport.native,
      timestamp: DateTime.now().microsecondsSinceEpoch,
    );

/// Un evento de teclado con su instante en tiempo musical.
typedef Pulso = ({int ms, int altura, bool abajo});

/// Construye la interpretación perfecta: cada nota se pulsa en su tiempo
/// escrito y se suelta al terminar su duración.
List<Pulso> _interpretacion(Cancion cancion) {
  final pulsos = <Pulso>[
    for (final n in cancion.notas) ...[
      (ms: n.inicioMs, altura: n.altura, abajo: true),
      (ms: n.finMs, altura: n.altura, abajo: false),
    ],
  ];
  // A igual instante, primero se suelta y luego se pulsa: es lo que hace un
  // pianista al repetir la misma tecla.
  pulsos.sort((a, b) =>
      a.ms != b.ms ? a.ms.compareTo(b.ms) : (a.abajo ? 1 : 0) - (b.abajo ? 1 : 0));
  return pulsos;
}

void main() {
  late EntradaMidi entrada;

  setUp(() => entrada = EntradaMidi.paraPruebas(MidiCommand()));

  test('la capa de entrada traduce NOTE_ON y NOTE_OFF', () {
    final vistos = <Pulsacion>[];
    entrada.pulsaciones.listen(vistos.add);

    entrada.inyectar(_evento(NoteOnMessage(channel: 0, note: 60, velocity: 80)));
    entrada.inyectar(_evento(NoteOnMessage(channel: 0, note: 64, velocity: 90)));
    expect(entrada.sonando, {60, 64});

    entrada.inyectar(_evento(NoteOffMessage(channel: 0, note: 60)));
    expect(entrada.sonando, {64});

    // NOTE_ON con velocidad cero es el NOTE_OFF que usan casi todos.
    entrada.inyectar(_evento(NoteOnMessage(channel: 0, note: 64, velocity: 0)));
    expect(entrada.sonando, isEmpty);

    return Future(() {
      expect(vistos.length, 4);
      expect(vistos.map((p) => p.presionada), [true, true, false, false]);
      expect(vistos.first.velocidad, 80);
    });
  });

  test('la pieza entera, del archivo al motor, en modo espera', () async {
    final cancion = _cancion();
    final motor = MotorPractica(cancion, modo: ModoPractica.espera);
    entrada.pulsaciones
        .listen((p) => motor.alTocar(p.altura, abajo: p.presionada));

    var reloj = 0;
    for (final pulso in _interpretacion(cancion)) {
      if (pulso.ms > reloj) {
        motor.avanzar(pulso.ms - reloj);
        reloj = pulso.ms;
      }
      entrada.inyectar(_evento(pulso.abajo
          ? NoteOnMessage(channel: 0, note: pulso.altura, velocity: 80)
          : NoteOffMessage(channel: 0, note: pulso.altura)));
      await Future<void>.delayed(Duration.zero);
    }

    expect(motor.aciertos, 193);
    expect(motor.fallos, 0);
    expect(motor.perdidos, 0);
    expect(entrada.sonando, isEmpty, reason: 'al final no queda tecla pulsada');
  });

  test('la pieza entera, del archivo al motor, a tempo', () async {
    final cancion = _cancion();
    final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
    entrada.pulsaciones
        .listen((p) => motor.alTocar(p.altura, abajo: p.presionada));

    var reloj = 0;
    for (final pulso in _interpretacion(cancion)) {
      if (pulso.ms > reloj) {
        motor.avanzar(pulso.ms - reloj);
        reloj = pulso.ms;
      }
      entrada.inyectar(_evento(pulso.abajo
          ? NoteOnMessage(channel: 0, note: pulso.altura, velocity: 80)
          : NoteOffMessage(channel: 0, note: pulso.altura)));
      await Future<void>.delayed(Duration.zero);
    }

    expect(motor.aciertos, 193, reason: 'tocada exacta, nada se pierde');
    expect(motor.perdidos, 0);
    expect(motor.fallos, 0);
  });

  test('una nota ajena en mitad de la pieza se detecta', () async {
    final cancion = _cancion();
    final motor = MotorPractica(cancion, modo: ModoPractica.espera);
    entrada.pulsaciones
        .listen((p) => motor.alTocar(p.altura, abajo: p.presionada));

    // 127 no aparece en la pieza.
    entrada.inyectar(_evento(NoteOnMessage(channel: 0, note: 127, velocity: 80)));
    await Future<void>.delayed(Duration.zero);
    expect(motor.fallos, 1);
    expect(motor.indice, 0);
  });

  test('soltar una tecla no dispara un veredicto nuevo del grupo', () async {
    final cancion = _cancion();
    final motor = MotorPractica(cancion, modo: ModoPractica.espera);
    entrada.pulsaciones
        .listen((p) => motor.alTocar(p.altura, abajo: p.presionada));

    final grupo = motor.grupoActual!;
    for (final altura in grupo.alturas) {
      entrada.inyectar(
          _evento(NoteOnMessage(channel: 0, note: altura, velocity: 80)));
      await Future<void>.delayed(Duration.zero);
    }
    expect(motor.indice, 1, reason: 'el grupo 0 se dio por bueno');

    final fallosAntes = motor.fallos;
    for (final altura in grupo.alturas) {
      entrada.inyectar(_evento(NoteOffMessage(channel: 0, note: altura)));
      await Future<void>.delayed(Duration.zero);
    }
    expect(motor.fallos, fallosAntes,
        reason: 'levantar los dedos no puede contar como error');
  });
}
