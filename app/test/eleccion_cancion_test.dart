/// Elegir en la biblioteca tiene que cambiar la canción en práctica y en
/// diagnóstico a la vez, y empezar de cero.
@Tags(['pieza-local'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/biblioteca.dart';
import 'package:app/main.dart';

import 'biblioteca_test.dart' show PaqueteFalso;

Uint8List _midi() =>
    File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync();

/// Un MIDI mínimo escrito a mano: una pista, dos notas, para tener una
/// segunda canción claramente distinta de la de prueba.
Uint8List _midiCorto() {
  final pista = <int>[
    0x00, 0x90, 0x3C, 0x40, // C4 on
    0x81, 0x70, 0x80, 0x3C, 0x00, // C4 off a los 240 ticks
    0x00, 0x90, 0x40, 0x40, // E4 on
    0x81, 0x70, 0x80, 0x40, 0x00, // E4 off
    0x00, 0xFF, 0x2F, 0x00, // fin de pista
  ];
  return Uint8List.fromList([
    0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 0, 0, 1, 0x01, 0xE0, // MThd, 480 PPQ
    0x4D, 0x54, 0x72, 0x6B, // MTrk
    0, 0, 0, pista.length,
    ...pista,
  ]);
}

Biblioteca _bibliotecaDeDos() => Biblioteca.delPaquete(PaqueteFalso({
      'assets/canciones/a-elysium.mid': _midi(),
      'assets/canciones/b-dos-notas.mid': _midiCorto(),
    }));

Future<void> _montar(WidgetTester tester, Biblioteca b) async {
  await tester.pumpWidget(MaterialApp(home: Inicio(biblioteca: b)));
  await tester.pumpAndSettle(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('arranca con la primera del catálogo', (tester) async {
    await _montar(tester, _bibliotecaDeDos());
    expect(find.text('A Elysium'), findsWidgets);
    expect(find.textContaining('/ 193'), findsOneWidget);
  });

  testWidgets('la biblioteca lista las dos canciones', (tester) async {
    await _montar(tester, _bibliotecaDeDos());
    await tester.tap(find.text('Biblioteca'));
    await tester.pumpAndSettle();

    expect(find.text('A Elysium'), findsWidgets);
    expect(find.text('B Dos Notas'), findsOneWidget);
    expect(find.text('en práctica'), findsOneWidget,
        reason: 'solo una está seleccionada');
  });

  testWidgets('elegir otra cambia lo que se practica', (tester) async {
    await _montar(tester, _bibliotecaDeDos());
    await tester.tap(find.text('Biblioteca'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('B Dos Notas'));
    await tester.pumpAndSettle();

    // El título de la barra sigue a la elección.
    expect(find.widgetWithText(AppBar, 'B Dos Notas'), findsOneWidget);

    await tester.tap(find.text('Practicar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('/ 2'), findsOneWidget,
        reason: 'la canción corta tiene dos grupos, no 193');
    expect(find.textContaining('/ 193'), findsNothing);
  });

  testWidgets('cambiar de canción reinicia el marcador', (tester) async {
    final b = _bibliotecaDeDos();
    await _montar(tester, b);

    // Avanzar algo en la primera.
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('bien 0'), findsNothing,
        reason: 'la demostración debe haber acertado algo');

    await tester.tap(find.text('Biblioteca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B Dos Notas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Practicar'));
    await tester.pumpAndSettle();

    expect(find.text('bien 0'), findsOneWidget,
        reason: 'la canción nueva empieza de cero');
    expect(find.text('mal 0'), findsOneWidget);
    expect(find.text('perdidas 0'), findsOneWidget);
  });

  testWidgets('la pestaña Canción también sigue a la elección',
      (tester) async {
    await _montar(tester, _bibliotecaDeDos());
    await tester.tap(find.text('Biblioteca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B Dos Notas'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Canción'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsWidgets, reason: 'dos notas, dos grupos');
    expect(find.text('534'), findsNothing);
  });

  testWidgets('un catálogo vacío lo dice en vez de romperse', (tester) async {
    await _montar(
      tester,
      Biblioteca.delPaquete(PaqueteFalso({'AssetManifest.bin': Uint8List(0)})),
    );
    expect(find.textContaining('No hay canciones'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
