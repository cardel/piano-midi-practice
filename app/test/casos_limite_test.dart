/// Casos que el archivo de prueba no ejerce y que romperían con otro MIDI.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/sesion/evaluacion.dart';
import 'package:app/sesion/motor.dart';
import 'package:app/ui/geometria_teclado.dart';
import 'package:app/ui/vista_cascada.dart';

Nota _nota(int altura, {int inicio = 0, int duracion = 500, int pista = 0}) =>
    Nota(
      altura: altura,
      inicioMs: inicio,
      duracionMs: duracion,
      velocidad: 64,
      pista: pista,
      canal: 0,
      mano: pista == 0 ? Mano.derecha : Mano.izquierda,
    );

Cancion _cancion(List<Nota> notas) => Cancion(
      notas: notas,
      pulsosPorNegra: 480,
      nombresPistas: const ['Piano'],
      tempos: const [(0, 500000)],
    );

void main() {
  group('canción de una sola nota', () {
    test('la geometría no revienta con ámbito nulo', () {
      final cancion = _cancion([_nota(60)]);
      expect(cancion.alturaMinima, cancion.alturaMaxima);
      expect(
        () => GeometriaTeclado(
          alturaMinima: cancion.alturaMinima,
          alturaMaxima: cancion.alturaMaxima,
          ancho: 400,
        ),
        returnsNormally,
      );
    });

    test('el motor la recorre', () {
      final motor = MotorPractica(_cancion([_nota(60)]));
      expect(motor.grupos.length, 1);
      motor.alTocar(60, abajo: true);
      expect(motor.terminada, isTrue);
    });
  });

  group('evaluación por ataques', () {
    final grupo = GrupoSimultaneo([_nota(64), _nota(67)]);

    test('con todas sus alturas atacadas el grupo se da por bueno', () {
      final r = evaluar(grupo, {64, 67});
      expect(r.veredicto, Veredicto.correcto);
      expect(r.faltan, isEmpty);
    });

    test('lo que falta por atacar queda en faltan', () {
      final r = evaluar(grupo, {64});
      expect(r.veredicto, Veredicto.incompleto);
      expect(r.faltan, {67});
    });

    test('una nota que la partitura deja sonar se tolera al atacarla', () {
      final d = clasificarAtaque(
        altura: 60,
        ms: 0,
        grupos: [grupo],
        actual: 0,
        resueltos: const {},
        atacadas: const {},
        toleradas: const {60},
      );
      expect(d.clase, ClaseAtaque.tolerado);
    });

    test('una nota ajena sin tolerar es error', () {
      final d = clasificarAtaque(
        altura: 99,
        ms: 0,
        grupos: [grupo],
        actual: 0,
        resueltos: const {},
        atacadas: const {},
        toleradas: const {60},
      );
      expect(d.clase, ClaseAtaque.ajeno);
    });
  });

  group('teclado de ámbitos raros', () {
    test('un ámbito de una nota se ensancha a una octava', () {
      final g = GeometriaTeclado(alturaMinima: 60, alturaMaxima: 60, ancho: 700);
      expect(g.alturaMaxima - g.alturaMinima, greaterThanOrEqualTo(11));
      // La nota queda dentro y hacia el centro, no pegada a un borde.
      expect(g.izquierdaDe(60), greaterThan(0));
      expect(g.izquierdaDe(60) + g.anchoDe(60), lessThan(700));
    });

    test('un ámbito en el extremo grave no se sale del rango MIDI', () {
      final g = GeometriaTeclado(alturaMinima: 0, alturaMaxima: 2, ancho: 400);
      expect(g.alturaMinima, greaterThanOrEqualTo(0));
      expect(g.alturaMaxima, lessThanOrEqualTo(127));
      expect(g.blancas, greaterThan(1));
    });

    test('un ámbito en el extremo agudo tampoco', () {
      final g = GeometriaTeclado(alturaMinima: 125, alturaMaxima: 127, ancho: 400);
      expect(g.alturaMaxima, lessThanOrEqualTo(127));
      expect(g.blancas, greaterThan(1));
    });

    test('ámbito de piano completo, 88 teclas', () {
      // A0 (21) a C8 (108).
      final g = GeometriaTeclado(alturaMinima: 21, alturaMaxima: 108, ancho: 1760);
      expect(g.blancas, 52);
      expect(g.izquierdaDe(108) + g.anchoDe(108), closeTo(1760, 0.001));
    });
  });

  testWidgets('la cascada se dibuja sin excepciones', (tester) async {
    final cancion = _cancion([
      _nota(60, inicio: 0),
      _nota(64, inicio: 0),
      _nota(67, inicio: 500, pista: 1),
      _nota(72, inicio: 2000),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: VistaCascada(
            cancion: cancion,
            ahoraMs: 250,
            esperadas: const {60, 64},
            sonando: const {60},
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la cascada aguanta un cabezal fuera de la pieza',
      (tester) async {
    final cancion = _cancion([_nota(60)]);
    for (final ahora in [-5000, 0, 999999]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: VistaCascada(
              cancion: cancion,
              ahoraMs: ahora,
              esperadas: const {},
              sonando: const {},
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull, reason: 'cabezal en $ahora');
    }
  });
}
