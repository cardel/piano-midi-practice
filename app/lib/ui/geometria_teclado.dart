/// Dónde cae cada tecla en pantalla.
///
/// Separado del dibujo porque es aritmética con casos borde —las teclas negras
/// no se reparten de forma regular— y así se puede probar sin pintar nada.
library;

/// Clases de altura que corresponden a tecla negra dentro de la octava.
const _negras = {1, 3, 6, 8, 10};

bool esNegra(int altura) => _negras.contains(altura % 12);

/// Cuántas blancas hay desde el do más grave hasta esta altura, sin contarla.
int _indiceBlanca(int altura) {
  const blancasPorOctava = 7;
  // Cuántas blancas quedan por debajo de cada clase de altura.
  const acumulado = [0, 1, 1, 2, 2, 3, 4, 4, 5, 5, 6, 6];
  return (altura ~/ 12) * blancasPorOctava + acumulado[altura % 12];
}

/// Ámbito más estrecho que se dibuja, en semitonos.
///
/// Una pieza de tres notas repartiría el ancho entre tres teclas enormes que
/// no se parecen a un piano. Con una octava de suelo, el teclado sigue siendo
/// reconocible aunque la música ocupe poco.
///
/// Son 11 y no 12 porque una octava de do a si —las siete blancas con sus
/// cinco negras— va de 60 a 71: once semitonos. Poner 12 ensancharía octavas
/// que ya están completas.
const minimoSemitonos = 11;

class GeometriaTeclado {
  factory GeometriaTeclado({
    required int alturaMinima,
    required int alturaMaxima,
    required double ancho,
  }) {
    assert(alturaMaxima >= alturaMinima, 'el ámbito no puede ir al revés');
    var grave = alturaMinima;
    var agudo = alturaMaxima;
    final falta = minimoSemitonos - (agudo - grave);
    if (falta > 0) {
      // Se reparte a los dos lados para que la música quede centrada, sin
      // salirse del rango MIDI válido.
      grave = (grave - (falta / 2).ceil()).clamp(0, 127);
      agudo = (agudo + falta ~/ 2).clamp(0, 127);
      if (agudo - grave < minimoSemitonos) {
        agudo = (grave + minimoSemitonos).clamp(0, 127);
        grave = (agudo - minimoSemitonos).clamp(0, 127);
      }
    }
    return GeometriaTeclado._(
      alturaMinima: grave,
      alturaMaxima: agudo,
      ancho: ancho,
    );
  }

  /// Los 88 de un piano de cola: A0 (21) a C8 (108), 52 blancas.
  ///
  /// Dibujar el teclado entero y no solo el ámbito de la pieza sitúa la
  /// música donde está de verdad en el instrumento. Un pasaje agudo se ve
  /// arriba a la derecha, que es donde hay que poner las manos.
  factory GeometriaTeclado.completo({required double ancho}) =>
      GeometriaTeclado(alturaMinima: 21, alturaMaxima: 108, ancho: ancho);

  GeometriaTeclado._({
    required this.alturaMinima,
    required this.alturaMaxima,
    required this.ancho,
  })  : _origen = _indiceBlanca(_ajustarGrave(alturaMinima)),
        blancas = _indiceBlanca(_ajustarAgudo(alturaMaxima)) -
            _indiceBlanca(_ajustarGrave(alturaMinima)) +
            1;

  /// El teclado empieza y acaba en blanca: una negra en el borde se vería
  /// cortada por la mitad y no se podría pulsar.
  static int _ajustarGrave(int altura) => esNegra(altura) ? altura - 1 : altura;
  static int _ajustarAgudo(int altura) => esNegra(altura) ? altura + 1 : altura;

  final int alturaMinima;
  final int alturaMaxima;
  final double ancho;
  final int _origen;

  /// Número de teclas blancas visibles.
  final int blancas;

  double get anchoBlanca => ancho / blancas;

  /// Las negras son más estrechas y se pintan encima de las blancas.
  double get anchoNegra => anchoBlanca * 0.62;

  /// Borde izquierdo de la tecla, en píxeles desde el origen del teclado.
  ///
  /// Una blanca ocupa su celda completa. Una negra se centra en la frontera
  /// entre las dos blancas que la rodean, que es donde está en un piano.
  double izquierdaDe(int altura) {
    final blanca = _indiceBlanca(altura) - _origen;
    if (!esNegra(altura)) return blanca * anchoBlanca;
    // `_indiceBlanca` ya cuenta las blancas que quedan por debajo, así que
    // ese índice ES la frontera donde va la negra.
    return blanca * anchoBlanca - anchoNegra / 2;
  }

  double anchoDe(int altura) => esNegra(altura) ? anchoNegra : anchoBlanca;

  double centroDe(int altura) => izquierdaDe(altura) + anchoDe(altura) / 2;

  /// Las alturas que el teclado dibuja, de grave a aguda.
  Iterable<int> get alturas sync* {
    for (var a = _ajustarGrave(alturaMinima);
        a <= _ajustarAgudo(alturaMaxima);
        a++) {
      yield a;
    }
  }

  Iterable<int> get alturasBlancas => alturas.where((a) => !esNegra(a));
  Iterable<int> get alturasNegras => alturas.where(esNegra);
}
