/// El pianista de `simulacion_test.dart` suelta todas las teclas entre grupos.
/// Nadie toca así: una nota larga sigue sonando mientras entran las
/// siguientes. Esta prueba modela eso, que es donde estaba el defecto.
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

/// Toca la pista sosteniendo cada nota su duración escrita.
///
/// En cada grupo mantiene bajadas las notas anteriores que aún no han
/// terminado, suelta solo lo que ya venció y ataca las del grupo.
({int aciertos, int fallos, List<Resultado> resultados}) _tocarSosteniendo(
    MotorPractica motor) {
  final pianista = Pianista(motor);
  final cancion = motor.cancion;

  while (!motor.terminada) {
    final grupo = motor.grupoActual!;
    final ahora = grupo.inicioMs;

    // Lo que un pianista tendría bajo los dedos en este instante.
    final sostenidas = cancion.notas
        .where((n) => n.inicioMs < ahora && n.finMs > ahora)
        .map((n) => n.altura)
        .toSet();

    pianista.tocar(grupo.notas.map((n) => n.altura), mantener: sostenidas);
  }
  return (
    aciertos: motor.aciertos,
    fallos: motor.fallos,
    resultados: pianista.resultados
  );
}

void main() {
  test('sostener las notas largas no cuenta como error', () {
    final motor = MotorPractica(_cancion());
    final r = _tocarSosteniendo(motor);

    expect(motor.terminada, isTrue);
    expect(r.aciertos, 193);
    expect(r.fallos, 0,
        reason: 'una nota sostenida de un grupo anterior no es una nota ajena');
    expect(r.resultados.any((x) => x.veredicto == Veredicto.erroneo), isFalse);
  });

  test('la pieza sí tiene notas que cruzan el grupo siguiente', () {
    // Si esto dejara de cumplirse, la prueba de arriba no probaría nada.
    final cancion = _cancion();
    final grupos = cancion.agrupar();
    var cruzan = 0;
    for (var i = 0; i < grupos.length - 1; i++) {
      final siguiente = grupos[i + 1].inicioMs;
      cruzan += grupos[i].notas.where((n) => n.finMs > siguiente + 1).length;
    }
    expect(cruzan, greaterThan(100));
  });

  test('una tecla que no sostiene nada sigue siendo error', () {
    final motor = MotorPractica(_cancion());
    // 127 es la nota más aguda posible; no aparece en la pieza.
    final r = motor.alTocar(127, abajo: true);
    expect(r!.veredicto, Veredicto.erroneo);
    expect(r.sobran, {127});
    expect(motor.fallos, 1);
  });

  group('soltar teclas entre grupos', () {
    test('el acorde que acaba justo antes del grupo siguiente se tolera', () {
      final cancion = _cancion();
      final grupos = cancion.agrupar();
      // El grupo 3 termina en 3499 y el 4 empieza en 3500: no se solapan,
      // pero el pianista sigue con los dedos puestos cuando el motor ya
      // apunta al grupo 4.
      expect(grupos[3].inicioMs, 3000);
      expect(grupos[3].finMs, 3499);
      expect(grupos[4].inicioMs, 3500);
      expect(cancion.sostenidasEn(3500), isEmpty,
          reason: 'en ese instante exacto no suena nada de antes');
      expect(cancion.sonandoEntre(3000, 3500), containsAll(grupos[3].alturas),
          reason: 'pero en el intervalo sí');
    });

    test('soltar el acorde anterior no cuenta como error', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion);
      final pianista = Pianista(motor);
      // Tocar hasta llegar al grupo 4 sin levantar nada que no haya que
      // repetir.
      while (motor.indice < 4) {
        final g = motor.grupoActual!;
        pianista.tocar(g.alturas, mantener: pianista.bajadas);
      }
      expect(motor.fallos, 0);

      // Ahora se sueltan las teclas del grupo 3, una a una.
      for (final altura in cancion.agrupar()[3].alturas) {
        pianista.soltar(altura);
      }
      expect(motor.fallos, 0,
          reason: 'levantar los dedos de lo que se tocó bien no es un error');
      expect(motor.indice, 4, reason: 'y tampoco hace avanzar');
    });
  });

  group('sostenidasEn', () {
    test('no incluye lo que empieza justo en ese instante', () {
      final cancion = _cancion();
      final primero = cancion.agrupar().first;
      // En el arranque no viene nada de antes.
      expect(cancion.sostenidasEn(primero.inicioMs), isEmpty);
    });

    test('incluye una nota larga a mitad de su duración', () {
      final cancion = _cancion();
      final larga =
          cancion.notas.reduce((a, b) => a.duracionMs > b.duracionMs ? a : b);
      final medio = larga.inicioMs + larga.duracionMs ~/ 2;
      expect(cancion.sostenidasEn(medio), contains(larga.altura));
    });

    test('no incluye una nota ya terminada', () {
      final cancion = _cancion();
      final nota = cancion.notas.first;
      expect(cancion.sostenidasEn(nota.finMs + 1), isNot(contains(nota.altura)));
    });
  });
}
