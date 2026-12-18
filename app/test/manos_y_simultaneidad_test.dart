/// Reparto de manos y umbral de simultaneidad sobre archivos que la canción
/// de prueba no ejerce: pista de director, una sola pista, acordes grabados
/// tocando y figuras rápidas. Los MIDI se arman en memoria.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/midi/lector_smf.dart';

/// Una nota en ticks absolutos: (altura, inicio, duración, canal).
typedef _N = (int, int, int, int);

List<int> _vlq(int valor) {
  final bytes = [valor & 0x7F];
  valor >>= 7;
  while (valor > 0) {
    bytes.insert(0, (valor & 0x7F) | 0x80);
    valor >>= 7;
  }
  return bytes;
}

List<int> _u32(int v) => [v >> 24 & 0xFF, v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF];

/// Una pista: tempos opcionales (tick, microsegundos por negra) y notas.
List<int> _pista({List<(int, int)> tempos = const [], List<_N> notas = const []}) {
  final eventos = <(int, List<int>)>[
    for (final (tick, us) in tempos)
      (tick, [0xFF, 0x51, 0x03, us >> 16 & 0xFF, us >> 8 & 0xFF, us & 0xFF]),
    for (final (altura, inicio, duracion, canal) in notas) ...[
      (inicio, [0x90 | canal, altura, 80]),
      (inicio + duracion, [0x80 | canal, altura, 0]),
    ],
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final cuerpo = <int>[];
  var previo = 0;
  for (final (tick, datos) in eventos) {
    cuerpo..addAll(_vlq(tick - previo))..addAll(datos);
    previo = tick;
  }
  cuerpo.addAll([0x00, 0xFF, 0x2F, 0x00]);
  return [...'MTrk'.codeUnits, ..._u32(cuerpo.length), ...cuerpo];
}

Cancion _leer(List<List<int>> pistas, {int ppq = 480}) {
  final bytes = <int>[
    ...'MThd'.codeUnits, ..._u32(6),
    0, pistas.length > 1 ? 1 : 0, 0, pistas.length, ppq >> 8, ppq & 0xFF,
    for (final p in pistas) ...p,
  ];
  return LectorSmf(Uint8List.fromList(bytes)).leer();
}

/// 120 BPM, el tempo por defecto de la especificación: una negra son 500 ms
/// y, a 480 PPQ, un tick vale 1,04 ms.
const _negra120 = 500000;

Mano? _manoDe(Cancion c, int altura) =>
    c.conManos().notas.firstWhere((n) => n.altura == altura).mano;

void main() {
  group('manos con varias pistas', () {
    test('una pista de director no cuenta como mano', () {
      // Formato 1 tal como lo exportan muchos editores: la pista 0 solo lleva
      // el tempo; el bajo va en la 1 y la melodía en la 2.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)]),
        _pista(notas: [(48, 0, 480, 0), (43, 480, 480, 0), (36, 960, 960, 0)]),
        _pista(notas: [(72, 0, 480, 0), (76, 480, 480, 0), (79, 960, 960, 0)]),
      ]);
      for (final grave in [48, 43, 36]) {
        expect(_manoDe(cancion, grave), Mano.izquierda, reason: 'altura $grave');
      }
      for (final aguda in [72, 76, 79]) {
        expect(_manoDe(cancion, aguda), Mano.derecha, reason: 'altura $aguda');
      }
    });

    test('el registro decide, no el orden de las pistas', () {
      // El bajo escrito primero sigue siendo la mano izquierda.
      final cancion = _leer([
        _pista(notas: [(40, 0, 960, 0), (47, 960, 960, 0)]),
        _pista(notas: [(67, 0, 480, 0), (69, 480, 480, 0), (71, 960, 960, 0)]),
      ]);
      expect(_manoDe(cancion, 40), Mano.izquierda);
      expect(_manoDe(cancion, 71), Mano.derecha);
    });

    test('una tercera pista va a la mano de su registro', () {
      // Melodía en C5-E5, voz interior en G4-A4 y bajo en C2-G2: la voz
      // interior la toca la derecha, que es la que está cerca.
      final cancion = _leer([
        _pista(notas: [(72, 0, 480, 0), (76, 480, 480, 0)]),
        _pista(notas: [(67, 0, 480, 0), (69, 480, 480, 0)]),
        _pista(notas: [(36, 0, 480, 0), (43, 480, 480, 0)]),
      ]);
      expect(_manoDe(cancion, 72), Mano.derecha);
      expect(_manoDe(cancion, 67), Mano.derecha);
      expect(_manoDe(cancion, 36), Mano.izquierda);
    });
  });

  group('manos con una sola pista', () {
    test('dos canales separan las manos aunque los registros se crucen', () {
      // Formato 0 con la derecha en el canal 0 y la izquierda en el 1. El
      // B3 de la derecha queda bajo C4 y el D4 de la izquierda por encima.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)], notas: [
          (59, 0, 480, 0), (72, 480, 480, 0), (76, 960, 480, 0),
          (62, 0, 480, 1), (48, 480, 480, 1), (43, 960, 480, 1),
        ]),
      ]);
      expect(_manoDe(cancion, 59), Mano.derecha);
      expect(_manoDe(cancion, 62), Mano.izquierda);
    });

    test('un acorde que cabe en una mano no se parte en C4', () {
      // B3-D4-G4 es un acorde de la derecha; F3-A3-C4, uno de la izquierda.
      final cancion = _leer([
        _pista(notas: [
          (59, 0, 480, 0), (62, 0, 480, 0), (67, 0, 480, 0),
          (53, 960, 480, 0), (57, 960, 480, 0), (60, 960, 480, 0),
        ]),
      ]);
      final conManos = cancion.conManos();
      final primero = conManos.notas.where((n) => n.inicioMs == 0);
      final segundo = conManos.notas.where((n) => n.inicioMs == 1000);
      expect(primero.map((n) => n.mano).toSet(), {Mano.derecha});
      expect(segundo.map((n) => n.mano).toSet(), {Mano.izquierda});
    });

    test('un grupo de más de una octava se corta por el mayor salto', () {
      // Bajo C3-G3 y melodía en E5: las dos manos atacan a la vez.
      final cancion = _leer([
        _pista(notas: [(48, 0, 480, 0), (55, 0, 480, 0), (76, 0, 480, 0)]),
      ]);
      expect(_manoDe(cancion, 48), Mano.izquierda);
      expect(_manoDe(cancion, 55), Mano.izquierda);
      expect(_manoDe(cancion, 76), Mano.derecha);
    });

    test('una nota suelta se reparte por C4', () {
      final cancion = _leer([
        _pista(notas: [(60, 0, 480, 0), (59, 480, 480, 0)]),
      ]);
      expect(_manoDe(cancion, 60), Mano.derecha);
      expect(_manoDe(cancion, 59), Mano.izquierda);
    });
  });

  group('simultaneidad en tiempo musical', () {
    test('un acorde grabado con 30 ms de desfase es un solo grupo', () {
      // C4, E4 y G4 a 0, 15 y 30 ms: 0, 14 y 29 ticks a 120 BPM.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)], notas: [
          (60, 0, 480, 0), (64, 14, 466, 0), (67, 29, 451, 0),
        ]),
      ]);
      final grupos = cancion.agrupar();
      expect(grupos.length, 1);
      expect(grupos.single.alturas, {60, 64, 67});
    });

    test('dos semicorcheas a 120 BPM son dos grupos', () {
      // Una semicorchea es un cuarto de negra: 120 ticks, 125 ms.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)], notas: [(60, 0, 120, 0), (62, 120, 120, 0)]),
      ]);
      expect(cancion.agrupar().length, 2);
    });

    test('las fusas de tresillo no se funden, ni siquiera a 120 BPM', () {
      // Un doceavo de negra, 40 ticks, 41,7 ms: el borde de la ventana. Con
      // el redondeo a milisegundos, los inicios caen en 0, 42, 83 y 125.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)], notas: [
          for (var i = 0; i < 4; i++) (60 + i, 40 * i, 40, 0),
        ]),
      ]);
      expect(cancion.agrupar().length, 4);
    });

    test('la ventana sigue al tempo: a 60 BPM absorbe 60 ms', () {
      // A 60 BPM una negra es un segundo; 60 ms son 29 ticks, menos de una
      // fusa de tresillo, y una semicorchea son 250 ms.
      final cancion = _leer([
        _pista(tempos: [(0, 1000000)], notas: [
          (60, 0, 480, 0), (64, 29, 451, 0), (67, 480, 120, 0), (69, 600, 120, 0),
        ]),
      ]);
      expect(cancion.agrupar().map((g) => g.alturas).toList(), [
        {60, 64}, {67}, {69},
      ]);
    });

    test('tras un cambio de tempo la ventana usa el tempo nuevo', () {
      // 120 BPM hasta el tick 960 y luego 240 BPM: ahí una negra son 250 ms
      // y la ventana baja a 20,8 ms, así que 30 ms ya separan dos ataques.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120), (960, 250000)], notas: [
          (60, 960, 240, 0), (64, 960 + 58, 182, 0),
        ]),
      ]);
      expect(cancion.agrupar().length, 2);
    });

    test('límite conocido: dos semifusas a 120 BPM se funden', () {
      // Un dieciseisavo de negra, 31 ms, queda dentro de la ventana. Es la
      // figura que la ventana sacrifica para absorber acordes grabados.
      final cancion = _leer([
        _pista(tempos: [(0, _negra120)], notas: [(60, 0, 30, 0), (62, 30, 30, 0)]),
      ]);
      expect(cancion.agrupar().length, 1);
    });
  });

  group('archivos del paquete', () {
    test('la escala sigue en 8 grupos y toda en la mano derecha', () {
      final cancion = LectorSmf(
        File('assets/canciones/escala-do-mayor.mid').readAsBytesSync(),
      ).leer();
      expect(cancion.agrupar().length, 8);
      expect(cancion.conManos().notas.every((n) => n.mano == Mano.derecha), isTrue);
    });
  });
}
