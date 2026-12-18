/// Toca la pista entera contra el motor, en los tiempos que fija la partitura,
/// y comprueba que la reconoce de principio a fin.
///
/// Es la prueba que sustituye al instrumento: si esto falla, tocar bien en el
/// piano real tampoco haría avanzar la sesión.
@Tags(['pieza-local'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/midi/lector_smf.dart';
import 'package:app/sesion/evaluacion.dart';
import 'package:app/sesion/motor.dart';

import 'apoyo/pianista.dart';

Cancion _cancion() =>
    LectorSmf(File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync())
        .leer()
        .conManos();

/// Un pianista que toca sin errores: suelta lo anterior y pulsa las notas
/// del grupo una a una, en el orden en que están escritas. Una nota que se
/// repite se vuelve a pulsar.
List<Resultado> _tocarPerfecto(MotorPractica motor) {
  final pianista = Pianista(motor);
  while (!motor.terminada) {
    // Las teclas de un acorde no bajan a la vez ni con el mejor pianista.
    pianista.tocar(motor.grupoActual!.notas.map((n) => n.altura));
  }
  return pianista.resultados;
}

void main() {
  test('un pianista sin errores recorre los 193 grupos', () {
    final motor = MotorPractica(_cancion());
    final total = motor.grupos.length;
    expect(total, 193);

    final resultados = _tocarPerfecto(motor);

    expect(motor.terminada, isTrue);
    expect(motor.aciertos, total);
    expect(motor.fallos, 0);
    expect(resultados.where((r) => r.avanza).length, total);
    // Los pasos intermedios de cada acorde son 'incompleto', nunca 'erroneo'.
    expect(resultados.any((r) => r.veredicto == Veredicto.erroneo), isFalse);
  });

  test('los tiempos de la partitura salen del archivo, no de un supuesto', () {
    final cancion = _cancion();
    final grupos = cancion.agrupar();
    // A 120 BPM y 480 PPQ, una negra son 500 ms. Los primeros grupos caen en
    // el pulso, que es lo que dice la partitura.
    expect(grupos[0].inicioMs, 0);
    expect(grupos[1].inicioMs, 1000);
    expect(grupos[2].inicioMs, 2000);
    expect(grupos[3].inicioMs, 3000);
    expect(grupos[4].inicioMs, 3500);
    expect(cancion.duracionMs, closeTo(144000, 500));
  });

  test('los grupos nunca se solapan ni retroceden', () {
    final grupos = _cancion().agrupar();
    for (var i = 1; i < grupos.length; i++) {
      expect(grupos[i].inicioMs, greaterThan(grupos[i - 1].inicioMs),
          reason: 'el grupo $i no avanza en el tiempo');
    }
  });

  group('velocidad de práctica', () {
    test('media velocidad estira el tiempo al doble', () {
      final motor = MotorPractica(_cancion(), velocidad: 0.5);
      expect(motor.aTiempoDePractica(1000), 2000);
      expect(motor.aTiempoDePractica(144000), 288000);
    });

    test('a velocidad original el tiempo no cambia', () {
      final motor = MotorPractica(_cancion());
      expect(motor.aTiempoDePractica(144000), 144000);
    });

    test('rechaza velocidades no positivas', () {
      expect(() => MotorPractica(_cancion(), velocidad: 0), throwsArgumentError);
      final motor = MotorPractica(_cancion());
      expect(() => motor.velocidad = -1, throwsArgumentError);
    });
  });

  group('errores del pianista', () {
    test('una tecla ajena cuenta como fallo y no avanza', () {
      final motor = MotorPractica(_cancion());
      final grupo = motor.grupoActual!;
      final intrusa = (grupo.alturas.first + 1);
      expect(grupo.alturas, isNot(contains(intrusa)));

      final r = motor.alTocar(intrusa, abajo: true);
      expect(r!.veredicto, Veredicto.erroneo);
      expect(r.sobran, {intrusa});
      expect(motor.indice, 0);
      expect(motor.fallos, 1);
    });

    test('un acorde a medias espera sin penalizar', () {
      final motor = MotorPractica(_cancion());
      final grupo = motor.grupoActual!;
      expect(grupo.esAcorde, isTrue);

      final r = motor.alTocar(grupo.notas.first.altura, abajo: true);
      expect(r!.veredicto, Veredicto.incompleto);
      expect(r.faltan.length, grupo.alturas.length - 1);
      expect(motor.fallos, 0);
      expect(motor.indice, 0);
    });

    test('tras equivocarse, tocar bien el grupo lo da por bueno', () {
      final motor = MotorPractica(_cancion());
      final grupo = motor.grupoActual!;
      final pianista = Pianista(motor);
      pianista.pulsar(grupo.alturas.first + 1);
      expect(motor.fallos, 1);

      final r = pianista.tocar(grupo.alturas);
      expect(r!.avanza, isTrue);
      expect(motor.indice, 1);
    });
  });

  group('control de la sesión', () {
    test('reiniciar vuelve al principio y borra la cuenta', () {
      final motor = MotorPractica(_cancion());
      _tocarPerfecto(motor);
      expect(motor.terminada, isTrue);

      motor.reiniciar();
      expect(motor.indice, 0);
      expect(motor.aciertos, 0);
      expect(motor.fallos, 0);
      expect(motor.terminada, isFalse);
    });

    test('irA permite repetir un fragmento', () {
      final motor = MotorPractica(_cancion());
      motor.irA(100);
      expect(motor.grupoActual, motor.grupos[100]);
      motor.irA(9999);
      expect(motor.terminada, isTrue);
    });
  });
}
