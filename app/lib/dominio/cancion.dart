/// Canción y agrupación de notas simultáneas.
library;

import 'nota.dart';

/// Las notas que hay que pulsar a la vez.
///
/// El grupo es la unidad de práctica, no la nota: en la canción de prueba el
/// 71 % de los eventos son acordes de tres a cinco notas, así que un motor
/// que avanzara nota a nota no podría tocarla. Una nota sola es un grupo de
/// tamaño uno.
class GrupoSimultaneo {
  GrupoSimultaneo(this.notas)
      : assert(notas.isNotEmpty, 'un grupo sin notas no existe');

  final List<Nota> notas;

  int get inicioMs => notas.first.inicioMs;

  /// Las alturas que el motor espera recibir del piano.
  Set<int> get alturas => notas.map((n) => n.altura).toSet();

  /// El grupo dura lo que su nota más larga.
  int get finMs => notas.map((n) => n.finMs).reduce((a, b) => a > b ? a : b);

  bool get esAcorde => notas.length > 1;

  Set<Mano> get manos =>
      notas.map((n) => n.mano).whereType<Mano>().toSet();

  @override
  String toString() =>
      '[${notas.map((n) => n.nombre).join(' ')}] @${inicioMs}ms';
}

/// Una canción leída de un archivo MIDI.
class Cancion {
  Cancion({
    required this.notas,
    required this.pulsosPorNegra,
    required this.nombresPistas,
    required this.tempos,
    this.notasDescartadas = 0,
  });

  /// Ordenadas por tiempo y, a igual tiempo, de grave a agudo.
  final List<Nota> notas;

  final int pulsosPorNegra;
  final List<String> nombresPistas;

  /// Pares (tick, microsegundos por negra) en orden.
  final List<(int, int)> tempos;

  /// Cuántas notas del archivo no llegaron al modelo por durar cero. El dato
  /// se conserva para que un archivo raro se note al cargarlo en vez de
  /// aparecer como una discrepancia inexplicable en el conteo.
  final int notasDescartadas;

  int get duracionMs =>
      notas.isEmpty ? 0 : notas.map((n) => n.finMs).reduce((a, b) => a > b ? a : b);

  int get alturaMinima => notas.map((n) => n.altura).reduce((a, b) => a < b ? a : b);
  int get alturaMaxima => notas.map((n) => n.altura).reduce((a, b) => a > b ? a : b);

  /// Cuántas teclas distintas hay que abarcar. Decide cuánto teclado cabe en
  /// pantalla: en la canción de prueba son 44 semitonos, cuatro octavas largas.
  int get ambito => alturaMaxima - alturaMinima;

  /// Fracción de negra dentro de la cual dos ataques cuentan como uno solo.
  ///
  /// Un doceavo de negra es la fusa de tresillo: queda por debajo de la fusa
  /// (un octavo de negra), la figura sucesiva más corta de casi todo el
  /// repertorio de piano, a cualquier tempo, porque las dos escalan igual con
  /// él. A 120 BPM son 41,7 ms, holgado para los 10 a 40 ms con que se
  /// desfasa un acorde tocado en un teclado. Lo rompen dos cosas: las
  /// semifusas (un dieciseisavo de negra) quedan dentro y se funden, y por
  /// encima de 167 BPM la ventana baja de 30 ms y un acorde grabado con ese
  /// desfase vuelve a partirse.
  static const fraccionSimultaneidad = 1 / 12;

  /// Agrupa en acordes las notas que arrancan dentro de la misma ventana.
  ///
  /// La ventana se mide en tiempo musical, una fracción de negra, y se
  /// convierte a milisegundos con el tempo vigente en la primera nota del
  /// grupo. Se cuenta desde esa primera nota y no desde la última añadida:
  /// así una serie de ataques próximos no se encadena en un grupo sin fin.
  /// La comparación es estricta y descuenta un milisegundo, que es lo que
  /// puede sumar el redondeo de los dos inicios; sin eso, una fusa de
  /// tresillo redondeada hacia abajo se fundiría con la anterior.
  List<GrupoSimultaneo> agrupar({double fraccionDeNegra = fraccionSimultaneidad}) {
    if (notas.isEmpty) return const [];
    final grupos = <GrupoSimultaneo>[];
    var actual = <Nota>[notas.first];
    var ventana = _ventanaMs(notas.first.inicioMs, fraccionDeNegra);
    for (final nota in notas.skip(1)) {
      if (nota.inicioMs - actual.first.inicioMs < ventana - 1) {
        actual.add(nota);
      } else {
        grupos.add(GrupoSimultaneo(actual));
        actual = [nota];
        ventana = _ventanaMs(nota.inicioMs, fraccionDeNegra);
      }
    }
    grupos.add(GrupoSimultaneo(actual));
    return grupos;
  }

  /// La fracción de negra, en milisegundos, al tempo que rige en [ms].
  double _ventanaMs(int ms, double fraccionDeNegra) =>
      _microsegundosPorNegraEn(ms) / 1000 * fraccionDeNegra;

  /// Recorre el mapa de tempo acumulando milisegundos tramo a tramo, igual
  /// que el lector al convertir ticks, hasta pasar el instante pedido.
  int _microsegundosPorNegraEn(int ms) {
    if (tempos.isEmpty) return 500000;
    var vigente = tempos.first.$2;
    var tickPrevio = 0;
    var msPrevio = 0.0;
    for (final (tick, microsegundos) in tempos) {
      final msCambio =
          msPrevio + (tick - tickPrevio) * vigente / pulsosPorNegra / 1000;
      if (msCambio > ms) break;
      vigente = microsegundos;
      tickPrevio = tick;
      msPrevio = msCambio;
    }
    return vigente;
  }

  /// Alturas de notas que están sonando en el instante [ms].
  Set<int> sostenidasEn(int ms) => notas
      .where((n) => n.inicioMs < ms && n.finMs > ms)
      .map((n) => n.altura)
      .toSet();

  /// Alturas que pudieron estar sonando en cualquier momento del intervalo
  /// `[desde, hasta)`.
  ///
  /// El evaluador necesita el intervalo y no un instante. Dos razones:
  ///
  /// En esta pieza 112 de las 534 notas (el 21 %) siguen sonando cuando entra
  /// el grupo siguiente, una de ellas siete segundos; sin tolerarlas,
  /// sostener bien una nota larga contaría como error.
  ///
  /// Y aunque no se solapen, entre un grupo y el siguiente hay un hueco donde
  /// el pianista todavía tiene los dedos puestos. El acorde del compás 3
  /// termina en 3499 ms y el grupo siguiente empieza en 3500: soltarlo llega
  /// con el motor ya apuntando al grupo nuevo, y con un instante como
  /// referencia esas teclas parecían intrusas.
  Set<int> sonandoEntre(int desde, int hasta) => notas
      .where((n) => n.inicioMs < hasta && n.finMs >= desde)
      .map((n) => n.altura)
      .toSet();

  /// Reparte las notas entre las dos manos y devuelve una canción nueva.
  ///
  /// Solo cuentan las voces que tienen notas: una pista de director, con
  /// tempo y compás nada más, no es una mano. Las voces son las pistas con
  /// notas; si hay una sola pista, sus canales, que es como un archivo de
  /// formato 0 suele separar las manos.
  ///
  /// Con dos voces, la de altura media mayor es la derecha: en el piano la
  /// derecha lleva el registro agudo, y el número de pista no dice nada (hay
  /// quien pone el bajo primero). Con más de dos, la más aguda es la derecha,
  /// la más grave la izquierda, y cada voz intermedia va a la mano cuya
  /// altura media le queda más cerca, porque un arreglo con una tercera pista
  /// la reparte entre las dos manos según el registro.
  ///
  /// Con una sola voz no queda más que la altura, y se decide por grupo y no
  /// por nota, para no partir un acorde sin motivo: si el grupo cabe en una
  /// octava, una mano lo alcanza entero, y va a la derecha si su centro está
  /// en C4 o más arriba. Si abarca más de una octava, lo tocan las dos manos
  /// y se corta por el mayor salto entre alturas vecinas, que es el hueco que
  /// queda entre ellas.
  ///
  /// La mano solo decide el color en pantalla; el motor no la consulta.
  Cancion conManos({int corteAltura = 60}) {
    final porPista = _alturasMedias((n) => n.pista);
    final porCanal = _alturasMedias((n) => n.canal);
    // Dos voces con la misma altura media no dicen cuál es cuál; entonces
    // decide la altura, igual que con una sola.
    bool distinguibles(Map<int, double> medias) =>
        medias.length > 1 && medias.values.toSet().length > 1;
    final Map<Nota, Mano> asignadas;
    if (distinguibles(porPista)) {
      asignadas = _porVoz(porPista, (n) => n.pista);
    } else if (porPista.length == 1 && distinguibles(porCanal)) {
      asignadas = _porVoz(porCanal, (n) => n.canal);
    } else {
      asignadas = _porAltura(corteAltura);
    }
    return Cancion(
      notas: [for (final nota in notas) nota.conMano(asignadas[nota]!)],
      pulsosPorNegra: pulsosPorNegra,
      nombresPistas: nombresPistas,
      tempos: tempos,
      notasDescartadas: notasDescartadas,
    );
  }

  Map<int, double> _alturasMedias(int Function(Nota) voz) {
    final suma = <int, int>{};
    final cuenta = <int, int>{};
    for (final n in notas) {
      suma[voz(n)] = (suma[voz(n)] ?? 0) + n.altura;
      cuenta[voz(n)] = (cuenta[voz(n)] ?? 0) + 1;
    }
    return {for (final v in suma.keys) v: suma[v]! / cuenta[v]!};
  }

  Map<Nota, Mano> _porVoz(Map<int, double> medias, int Function(Nota) voz) {
    final aguda = medias.values.reduce((a, b) => a > b ? a : b);
    final grave = medias.values.reduce((a, b) => a < b ? a : b);
    final manoDe = {
      for (final MapEntry(key: v, value: media) in medias.entries)
        v: (aguda - media) < (media - grave) ? Mano.derecha : Mano.izquierda,
    };
    return Map.identity()..addAll({for (final n in notas) n: manoDe[voz(n)]!});
  }

  Map<Nota, Mano> _porAltura(int corte) {
    final asignadas = Map<Nota, Mano>.identity();
    for (final grupo in agrupar()) {
      final ordenadas = [...grupo.notas]
        ..sort((a, b) => a.altura.compareTo(b.altura));
      final grave = ordenadas.first.altura;
      final aguda = ordenadas.last.altura;
      if (aguda - grave <= 12) {
        final mano = grave + aguda >= 2 * corte ? Mano.derecha : Mano.izquierda;
        for (final n in ordenadas) {
          asignadas[n] = mano;
        }
        continue;
      }
      // El mayor salto separa las manos; a igual salto, el más cercano al
      // corte, que es donde las manos suelen encontrarse.
      var corteEn = 1;
      for (var i = 2; i < ordenadas.length; i++) {
        final salto = ordenadas[i].altura - ordenadas[i - 1].altura;
        final mejor = ordenadas[corteEn].altura - ordenadas[corteEn - 1].altura;
        final distancia = (ordenadas[i].altura + ordenadas[i - 1].altura - 2 * corte).abs();
        final distanciaMejor = (ordenadas[corteEn].altura +
                ordenadas[corteEn - 1].altura -
                2 * corte)
            .abs();
        if (salto > mejor || (salto == mejor && distancia < distanciaMejor)) {
          corteEn = i;
        }
      }
      for (var i = 0; i < ordenadas.length; i++) {
        asignadas[ordenadas[i]] = i >= corteEn ? Mano.derecha : Mano.izquierda;
      }
    }
    return asignadas;
  }
}
