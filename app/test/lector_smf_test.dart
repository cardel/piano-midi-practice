/// Las cifras esperadas salen de `tools/inspeccionar_midi.py` sobre el mismo
/// archivo. Si el parser en Dart y el de referencia en Python discrepan, uno
/// de los dos está mal y la prueba lo dice.
@Tags(['pieza-local'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/midi/lector_smf.dart';

Cancion _leerArchivoDePrueba() {
  final bytes = File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync();
  return LectorSmf(bytes).leer();
}

void main() {
  group('cabecera', () {
    test('lee la división y los nombres de pista', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.pulsosPorNegra, 480);
      expect(cancion.nombresPistas, ['Piano', 'Piano']);
    });

    test('lee un único tempo de 120 BPM', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.tempos.length, 1);
      final (tick, microsegundos) = cancion.tempos.first;
      expect(tick, 0);
      expect(60000000 / microsegundos, closeTo(120.0, 0.01));
    });
  });

  group('notas', () {
    test('cuenta 534 notas repartidas 101 y 433', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.notas.length, 534);
      expect(cancion.notas.where((n) => n.pista == 0).length, 101);
      expect(cancion.notas.where((n) => n.pista == 1).length, 433);
    });

    test('descarta la única nota de duración cero y lo informa', () {
      final cancion = _leerArchivoDePrueba();
      // Un A3 de la pista 0 en el tick 15360 que abre y cierra a la vez,
      // duplicando el A3 que la pista 1 sostiene ahí durante 960 ticks.
      expect(cancion.notasDescartadas, 1);
      final enEseInstante =
          cancion.notas.where((n) => n.altura == 57 && n.inicioMs == 16000);
      expect(enEseInstante.length, 1);
      expect(enEseInstante.first.pista, 1);
    });

    test('el ámbito global va de A2 a F6', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.alturaMinima, 45);
      expect(cancion.alturaMaxima, 89);
      expect(cancion.ambito, 44);
    });

    test('cada pista cubre su propio ámbito y ambas usan el canal 0', () {
      final cancion = _leerArchivoDePrueba();
      for (final (pista, minima, maxima) in [(0, 59, 89), (1, 45, 62)]) {
        final dePista = cancion.notas.where((n) => n.pista == pista);
        expect(dePista.map((n) => n.altura).reduce((a, b) => a < b ? a : b), minima);
        expect(dePista.map((n) => n.altura).reduce((a, b) => a > b ? a : b), maxima);
      }
      expect(cancion.notas.every((n) => n.canal == 0), isTrue);
    });

    test('dura 144 segundos', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.duracionMs / 1000, closeTo(144.0, 0.5));
    });

    test('ninguna nota queda abierta ni con velocidad cero', () {
      final cancion = _leerArchivoDePrueba();
      expect(cancion.notas.every((n) => n.duracionMs > 0), isTrue);
      expect(cancion.notas.every((n) => n.velocidad > 0), isTrue);
    });

    test('salen ordenadas por tiempo y luego por altura', () {
      final notas = _leerArchivoDePrueba().notas;
      for (var i = 1; i < notas.length; i++) {
        expect(notas[i - 1].compareTo(notas[i]) <= 0, isTrue,
            reason: 'desorden en la posición $i');
      }
    });
  });

  group('agrupación en acordes', () {
    test('produce 193 grupos con el reparto medido', () {
      final grupos = _leerArchivoDePrueba().agrupar();
      expect(grupos.length, 193);
      final tamanos = <int, int>{};
      for (final g in grupos) {
        tamanos[g.notas.length] = (tamanos[g.notas.length] ?? 0) + 1;
      }
      expect(tamanos, {1: 56, 3: 80, 4: 47, 5: 10});
    });

    test('la mayoría de los grupos son acordes', () {
      final grupos = _leerArchivoDePrueba().agrupar();
      final acordes = grupos.where((g) => g.esAcorde).length;
      expect(acordes, 137);
      expect(acordes / grupos.length, closeTo(0.71, 0.01));
    });

    test('cada grupo conserva todas sus notas', () {
      final cancion = _leerArchivoDePrueba();
      final enGrupos =
          cancion.agrupar().fold<int>(0, (suma, g) => suma + g.notas.length);
      expect(enGrupos, cancion.notas.length);
    });
  });

  group('reparto de manos', () {
    test('con dos pistas, la pista decide', () {
      final cancion = _leerArchivoDePrueba().conManos();
      expect(cancion.notas.where((n) => n.mano == Mano.derecha).length, 101);
      expect(cancion.notas.where((n) => n.mano == Mano.izquierda).length, 433);
    });

    test('el solape B3-D4 lo resuelve la pista, no la altura', () {
      final cancion = _leerArchivoDePrueba().conManos();
      // Descartada la nota degenerada, la pista 0 arranca en B3 (59) y la
      // pista 1 llega hasta D4 (62): ahí conviven las dos manos.
      final enSolape =
          cancion.notas.where((n) => n.altura >= 59 && n.altura <= 62);
      expect(enSolape.map((n) => n.mano).toSet().length, 2,
          reason: 'la zona de solape tiene notas de ambas manos');
    });
  });

  group('nombres de nota', () {
    test('traduce alturas MIDI a la notación con C4 como do central', () {
      const casos = {60: 'C4', 45: 'A2', 89: 'F6', 57: 'A3', 62: 'D4', 61: 'C#4'};
      casos.forEach((altura, esperado) {
        final nota = Nota(
          altura: altura,
          inicioMs: 0,
          duracionMs: 1,
          velocidad: 64,
          pista: 0,
          canal: 0,
        );
        expect(nota.nombre, esperado);
      });
    });
  });

  group('archivos mal formados', () {
    test('rechaza lo que no empieza con MThd', () {
      final basura = Uint8List.fromList(List.filled(20, 0x41));
      expect(() => LectorSmf(basura).leer(), throwsA(isA<ErrorMidi>()));
    });

    test('rechaza un archivo truncado', () {
      expect(() => LectorSmf(Uint8List(4)).leer(), throwsA(isA<ErrorMidi>()));
    });

    test('un corte a media pista da ErrorMidi, no RangeError', () {
      final completo =
          File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync();
      // La cabecera queda intacta; la primera pista, a medias.
      final cortado = Uint8List.fromList(completo.sublist(0, completo.length ~/ 2));
      expect(() => LectorSmf(cortado).leer(), throwsA(isA<ErrorMidi>()));
    });

    test('una pista sin MTrk se rechaza', () {
      final completo =
          File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync();
      final roto = Uint8List.fromList(completo);
      roto[14] = 0x58; // 'MTrk' -> 'XTrk'
      expect(() => LectorSmf(roto).leer(), throwsA(isA<ErrorMidi>()));
    });
  });
}
