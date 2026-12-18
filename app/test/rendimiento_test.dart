/// Mide el coste de lo que el pintor consulta en cada fotograma.
@Tags(['pieza-local'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/midi/lector_smf.dart';

Cancion _cancion() =>
    LectorSmf(File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync())
        .leer()
        .conManos();

int _microsegundos(void Function() cuerpo, {int veces = 1000}) {
  final reloj = Stopwatch()..start();
  for (var i = 0; i < veces; i++) {
    cuerpo();
  }
  reloj.stop();
  return reloj.elapsedMicroseconds ~/ veces;
}

void main() {
  test('coste por fotograma de los accesos del pintor', () {
    final cancion = _cancion();
    final grupos = cancion.agrupar();

    final dur = _microsegundos(() => cancion.duracionMs);
    final min = _microsegundos(() => cancion.alturaMinima);
    final max = _microsegundos(() => cancion.alturaMaxima);
    final alturas = _microsegundos(() => grupos[100].alturas);
    var visibles = 0;
    final barrido = _microsegundos(() {
      visibles = 0;
      for (final n in cancion.notas) {
        if (n.finMs >= 60000 && n.inicioMs <= 63000) visibles++;
      }
    });
    expect(visibles, greaterThan(0));

    final total = dur + min + max + alturas + barrido;
    // ignore: avoid_print
    print('  duracionMs      ${dur}us\n'
        '  alturaMinima    ${min}us\n'
        '  alturaMaxima    ${max}us\n'
        '  grupo.alturas   ${alturas}us\n'
        '  barrido notas   ${barrido}us\n'
        '  ---- total      ${total}us por fotograma\n'
        '  presupuesto 60 fps = 16666us');

    // Un fotograma a 60 fps son 16 666 us y hay que dejarlos casi enteros
    // para pintar. Consultar el modelo no debe pasar de 200 us.
    expect(total, lessThan(200),
        reason: 'los accesos del pintor cuestan $total us por fotograma');
  });
}
