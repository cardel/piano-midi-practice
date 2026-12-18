import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/geometria_teclado.dart';

void main() {
  test('reconoce las cinco negras de la octava', () {
    // C4..B4
    const esperado = {61, 63, 66, 68, 70};
    for (var a = 60; a <= 71; a++) {
      expect(esNegra(a), esperado.contains(a), reason: 'altura $a');
    }
  });

  test('una octava de do a si tiene siete blancas y no se ensancha', () {
    final g = GeometriaTeclado(alturaMinima: 60, alturaMaxima: 71, ancho: 700);
    expect(g.blancas, 7);
    expect(g.anchoBlanca, 100);
  });

  test('las blancas se reparten sin huecos ni solapes', () {
    final g = GeometriaTeclado(alturaMinima: 60, alturaMaxima: 71, ancho: 700);
    final blancas = g.alturasBlancas.toList();
    for (var i = 1; i < blancas.length; i++) {
      expect(g.izquierdaDe(blancas[i]),
          closeTo(g.izquierdaDe(blancas[i - 1]) + g.anchoBlanca, 0.001));
    }
  });

  test('cada negra se centra entre sus dos blancas', () {
    final g = GeometriaTeclado(alturaMinima: 60, alturaMaxima: 71, ancho: 700);
    // C#4 va entre C4 y D4.
    final frontera = g.izquierdaDe(60) + g.anchoBlanca;
    expect(g.centroDe(61), closeTo(frontera, 0.001));
    // A#4 entre A4 y B4.
    expect(g.centroDe(70), closeTo(g.izquierdaDe(69) + g.anchoBlanca, 0.001));
  });

  test('el teclado empieza y acaba en blanca', () {
    // A#2 (46) y C#6 (85) son negras: el teclado se extiende hacia fuera.
    final g = GeometriaTeclado(alturaMinima: 46, alturaMaxima: 85, ancho: 1000);
    expect(esNegra(g.alturas.first), isFalse);
    expect(esNegra(g.alturas.last), isFalse);
    expect(g.alturas.first, 45);
    expect(g.alturas.last, 86);
  });

  test('el ámbito de la canción de prueba ocupa 27 blancas', () {
    // A2 (45) a F6 (89): A2,B2 + tres octavas completas + C6..F6.
    final g = GeometriaTeclado(alturaMinima: 45, alturaMaxima: 89, ancho: 1350);
    expect(g.blancas, 27);
    expect(g.izquierdaDe(45), 0);
    expect(g.izquierdaDe(89) + g.anchoDe(89), closeTo(1350, 0.001));
  });

  group('teclado completo de 88 teclas', () {
    test('va de A0 a C8 y tiene 52 blancas', () {
      final g = GeometriaTeclado.completo(ancho: 1040);
      expect(g.alturaMinima, 21, reason: 'A0');
      expect(g.alturaMaxima, 108, reason: 'C8');
      expect(g.alturas.length, 88);
      expect(g.blancas, 52);
      expect(g.alturasNegras.length, 36, reason: '88 menos 52 blancas');
    });

    test('empieza pegado al borde y acaba justo en el ancho', () {
      final g = GeometriaTeclado.completo(ancho: 1040);
      expect(g.izquierdaDe(21), 0);
      expect(g.izquierdaDe(108) + g.anchoDe(108), closeTo(1040, 0.001));
      expect(g.anchoBlanca, closeTo(20, 0.001));
    });

    test('el do central cae cerca de la mitad', () {
      final g = GeometriaTeclado.completo(ancho: 1000);
      // C4 es la 24.ª blanca de 52: algo antes del centro, como en un piano.
      expect(g.centroDe(60), inInclusiveRange(430, 500));
    });

    test('ninguna tecla se sale del teclado', () {
      final g = GeometriaTeclado.completo(ancho: 800);
      for (final altura in g.alturas) {
        expect(g.izquierdaDe(altura), greaterThanOrEqualTo(-0.001));
        expect(g.izquierdaDe(altura) + g.anchoDe(altura),
            lessThanOrEqualTo(800.001),
            reason: 'la altura $altura se sale');
      }
    });
  });

  test('las negras son más estrechas que las blancas', () {
    final g = GeometriaTeclado(alturaMinima: 60, alturaMaxima: 71, ancho: 700);
    expect(g.anchoNegra, lessThan(g.anchoBlanca));
    expect(g.anchoDe(61), g.anchoNegra);
    expect(g.anchoDe(60), g.anchoBlanca);
  });
}
