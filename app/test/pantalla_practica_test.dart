/// Comprueba en pantalla lo que las pruebas del motor comprueban en memoria:
/// que el tiempo que se ve es el del motor y no un segundo reloj paralelo.
@Tags(['pieza-local'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

import 'package:app/dominio/biblioteca.dart';
import 'package:app/main.dart';
import 'package:app/sesion/motor.dart';

import 'biblioteca_test.dart' show PaqueteFalso;

/// Se inyecta una biblioteca de una sola canción conocida.
///
/// Leer del paquete real ataría estas pruebas al contenido de
/// `assets/canciones/`, y añadir una canción es justo lo que el proyecto tiene
/// que permitir sin romper nada.
Future<void> _montar(WidgetTester tester) async {
  final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
    'assets/canciones/elysium.mid':
        File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync(),
  }));
  await tester.pumpWidget(MaterialApp(home: Inicio(biblioteca: biblioteca)));
  await tester.pumpAndSettle(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('arranca en modo espera y con la pieza cargada', (tester) async {
    await _montar(tester);
    expect(find.text('Espera'), findsOneWidget);
    expect(find.text('A tempo'), findsOneWidget);
    expect(find.textContaining('/ 193'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el marcador arranca a cero', (tester) async {
    await _montar(tester);
    expect(find.text('bien 0'), findsOneWidget);
    expect(find.text('mal 0'), findsOneWidget);
    expect(find.text('perdidas 0'), findsOneWidget);
  });

  testWidgets('las cuatro velocidades están disponibles', (tester) async {
    await _montar(tester);
    for (final v in velocidadesDisponibles) {
      expect(find.text('${(v * 100).round()} %'), findsOneWidget);
    }
  });

  testWidgets('cambiar a modo a tempo se refleja en el control',
      (tester) async {
    await _montar(tester);
    await tester.tap(find.text('A tempo'));
    await tester.pump();
    final boton = tester.widget<SegmentedButton<ModoPractica>>(
      find.byType(SegmentedButton<ModoPractica>),
    );
    expect(boton.selected, {ModoPractica.tempo});
  });

  testWidgets('en modo espera el tiempo no corre solo', (tester) async {
    await _montar(tester);
    // Sin demostración, nadie toca: el cabezal debe quedarse en el primer
    // grupo por mucho que pase el reloj.
    await tester.tap(find.byType(Switch)); // apagar demostración
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow));
    // Ticker fija su origen en el primer fotograma tras arrancar: la primera
    // llamada llega con transcurrido cero. Sin este pump, el reloj no corre.
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('0.0 / 144.0 s'), findsOneWidget,
        reason: 'en espera el cabezal se planta en la nota pendiente');
    expect(find.text('bien 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en modo a tempo el tiempo corre y se pierden notas',
      (tester) async {
    await _montar(tester);
    await tester.tap(find.byType(Switch)); // apagar demostración
    await tester.pump();
    await tester.tap(find.text('A tempo'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('0.0 / 144.0 s'), findsNothing,
        reason: 'a tempo el cabezal no se detiene');
    expect(find.text('perdidas 0'), findsNothing,
        reason: 'sin tocar nada, las ventanas se cierran');
    expect(tester.takeException(), isNull);
  });

  testWidgets('la demostración avanza los grupos sin fallar', (tester) async {
    await _montar(tester);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('mal 0'), findsOneWidget,
        reason: 'tocar por el usuario no debe generar errores');
    expect(find.text('bien 0'), findsNothing,
        reason: 'algo tiene que haber avanzado');
    expect(tester.takeException(), isNull);
  });
}
