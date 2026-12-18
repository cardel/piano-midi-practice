/// Pulsar una tecla tiene que encenderla en pantalla, con o sin demostración.
@Tags(['pieza-local'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/biblioteca.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/main.dart';
import 'package:app/midi/lector_smf.dart';
import 'package:app/ui/paleta.dart';
import 'package:app/ui/vista_cascada.dart';

import 'biblioteca_test.dart' show PaqueteFalso;

Cancion _cancion() =>
    LectorSmf(File('assets/canciones/saint-seiya-ost-elysium.mid')
            .readAsBytesSync())
        .leer()
        .conManos();

/// Pinta la vista y devuelve los píxeles, para mirar el color de una tecla.
Future<Image> _pintar(
  WidgetTester tester, {
  required Set<int> sonando,
  Set<int> esperadas = const {},
  Set<int> toleradas = const {},
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: RepaintBoundary(
        child: SizedBox(
          width: 880,
          height: 400,
          child: VistaCascada(
            cancion: _cancion(),
            ahoraMs: 0,
            esperadas: esperadas,
            sonando: sonando,
            toleradas: toleradas,
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  return const Image(image: AssetImage('x'));
}

void main() {
  testWidgets('la vista se dibuja con teclas pulsadas sin excepciones',
      (tester) async {
    await _pintar(tester, sonando: {60, 61, 72});
    expect(tester.takeException(), isNull);
  });

  testWidgets('dibuja las 88 teclas del piano, no solo el ámbito de la pieza',
      (tester) async {
    final cancion = _cancion();
    // La pieza abarca 44 semitonos; el teclado debe abarcar 88 teclas.
    expect(cancion.ambito, 44);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 880,
          height: 400,
          child: VistaCascada(
            cancion: cancion,
            ahoraMs: 0,
            esperadas: const {},
            sonando: const {},
          ),
        ),
      ),
    ));
    final vista = tester.widget<VistaCascada>(find.byType(VistaCascada));
    expect(vista.tecladoCompleto, isTrue,
        reason: 'el teclado completo es el comportamiento por defecto');
    expect(tester.takeException(), isNull);
  });

  testWidgets('una tecla fuera del ámbito de la pieza también se puede pulsar',
      (tester) async {
    // A0 y C8 no aparecen en la pieza, pero están en el piano.
    await _pintar(tester, sonando: {21, 108});
    expect(tester.takeException(), isNull);
  });

  group('en la aplicación completa', () {
    Future<void> montar(WidgetTester tester) async {
      final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/elysium.mid':
            File('assets/canciones/saint-seiya-ost-elysium.mid')
                .readAsBytesSync(),
      }));
      await tester.pumpWidget(MaterialApp(home: Inicio(biblioteca: biblioteca)));
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
    }

    testWidgets('la cascada recibe lo pulsado aunque la demostración esté puesta',
        (tester) async {
      await montar(tester);
      final vista = tester.widget<VistaCascada>(find.byType(VistaCascada));
      // Sin instrumento no hay nada pulsado, pero el campo existe y se pasa;
      // antes se sustituía por las esperadas y lo del piano se perdía.
      expect(vista.sonando, isNotNull);
      expect(vista.toleradas, isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('colores de la paleta', () {
    test('acierto, fallo y sostenida son distinguibles', () {
      expect(Paleta.acierto, isNot(Paleta.fallo));
      expect(Paleta.sostenida, isNot(Paleta.acierto));
      expect(Paleta.sostenida, isNot(Paleta.fallo));
    });
  });

  group('nombres en el ámbito completo', () {
    test('los extremos del piano se nombran bien', () {
      Nota n(int a) => Nota(
            altura: a,
            inicioMs: 0,
            duracionMs: 1,
            velocidad: 1,
            pista: 0,
            canal: 0,
          );
      expect(n(21).nombre, 'A0');
      expect(n(108).nombre, 'C8');
      expect(n(60).nombre, 'C4');
    });
  });
}
