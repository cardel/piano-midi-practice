/// Compara lo que se espera con lo que se toca.
///
/// Sin estado a propósito: así se prueba sin instrumento. El motor guarda el
/// estado (qué grupo va, qué alturas se atacaron para cada uno) y estas
/// funciones deciden con lo que reciben.
library;

import '../dominio/cancion.dart';

enum Veredicto {
  /// Todas las alturas del grupo se atacaron después de que el grupo quedó
  /// activo (a tempo, dentro de su ventana).
  correcto,

  /// Van bien pero falta atacar alguna del acorde.
  incompleto,

  /// Se atacó una altura que no pertenece al grupo ni se tolera.
  erroneo,

  /// Una altura del grupo pendiente atacada antes de que abra su ventana.
  /// Solo ocurre en modo a tempo; en modo espera no hay ventana.
  fueraDeTiempo,

  /// La ventana se cerró sin que sonara el grupo. Lo emite el reloj, no una
  /// pulsación.
  perdido,
}

class Resultado {
  const Resultado({
    required this.veredicto,
    required this.faltan,
    required this.sobran,
  });

  final Veredicto veredicto;
  final Set<int> faltan;
  final Set<int> sobran;

  bool get avanza => veredicto == Veredicto.correcto;
}

/// Política de acierto: el grupo se da por bueno cuando cada una de sus
/// alturas tuvo un ataque propio.
///
/// [atacadas] son las alturas que recibieron un NOTE_ON asignado a este
/// grupo. Una tecla que sigue bajada desde un grupo anterior no está aquí: en
/// el piano, repetir una nota exige levantar la tecla y volver a pulsarla. El
/// acorde se arma tecla a tecla, en cualquier orden y, en modo espera, sin
/// límite de tiempo.
///
/// Las alternativas descartadas: exigir que el acorde caiga dentro de una
/// ventana corta, que castiga al principiante; y aceptar solo la
/// fundamental, que deja de enseñar el acorde.
Resultado evaluar(GrupoSimultaneo esperado, Set<int> atacadas) {
  final faltan = esperado.alturas.difference(atacadas);
  return Resultado(
    veredicto: faltan.isEmpty ? Veredicto.correcto : Veredicto.incompleto,
    faltan: faltan,
    sobran: const <int>{},
  );
}

/// Qué significa un ataque para el ejercicio.
enum ClaseAtaque {
  /// Cuenta para un grupo: es una de sus alturas y todavía no la tenía.
  cuenta,

  /// Altura de un grupo con la ventana abierta que ya la tenía, o que ya se
  /// resolvió. Volver a golpear una tecla correcta no es error.
  repetido,

  /// Altura del grupo pendiente, atacada antes de que abra su ventana. Ni
  /// cuenta ni penaliza.
  adelantado,

  /// Altura que la partitura deja sonar en este punto (una nota larga que
  /// viene de antes). No se exige ni penaliza.
  tolerado,

  /// Altura ajena: un error, uno por ataque.
  ajeno,
}

/// Clasificación de un ataque; [grupo] solo lleva valor cuando cuenta.
typedef DestinoAtaque = ({ClaseAtaque clase, int? grupo});

/// Decide a qué grupo va un NOTE_ON de [altura] recibido en [ms] (tiempo
/// musical).
///
/// [actual] es el primer grupo sin resolver; [resueltos], los grupos ya
/// acertados o perdidos; [atacadas], lo que cada grupo lleva recibido;
/// [toleradas], las alturas que la partitura deja sonar en el grupo actual.
///
/// En modo espera ([toleranciaMs] nulo) el único grupo abierto es el actual.
/// A tempo lo están todos los que tienen la ventana abierta en [ms], y con
/// grupos separados por menos del doble de la tolerancia hay más de uno: el
/// ataque va al que lleva la altura sin haberla recibido, prefiriendo uno que
/// ya empezó a armarse (un acorde arpegiado no se reparte entre dos grupos) y,
/// entre esos, al de hora escrita más cercana; a igual distancia, al
/// primero.
DestinoAtaque clasificarAtaque({
  required int altura,
  required int ms,
  required List<GrupoSimultaneo> grupos,
  required int actual,
  required Set<int> resueltos,
  required Map<int, Set<int>> atacadas,
  required Set<int> toleradas,
  int? toleranciaMs,
}) {
  if (actual < 0 || actual >= grupos.length) {
    return (clase: ClaseAtaque.ajeno, grupo: null);
  }

  final abiertos = <int>[];
  if (toleranciaMs == null) {
    abiertos.add(actual);
  } else {
    for (var i = actual;
        i < grupos.length && grupos[i].inicioMs - toleranciaMs <= ms;
        i++) {
      if (ms <= grupos[i].inicioMs + toleranciaMs) abiertos.add(i);
    }
  }

  bool yaLaTiene(int i) => atacadas[i]?.contains(altura) ?? false;
  bool empezado(int i) => atacadas[i]?.isNotEmpty ?? false;

  final candidatos = abiertos
      .where((i) =>
          !resueltos.contains(i) &&
          grupos[i].alturas.contains(altura) &&
          !yaLaTiene(i))
      .toList();
  if (candidatos.isNotEmpty) {
    final empezados = candidatos.where(empezado).toList();
    final opciones = empezados.isEmpty ? candidatos : empezados;
    var mejor = opciones.first;
    for (final i in opciones.skip(1)) {
      final distancia = (grupos[i].inicioMs - ms).abs();
      if (distancia < (grupos[mejor].inicioMs - ms).abs()) mejor = i;
    }
    return (clase: ClaseAtaque.cuenta, grupo: mejor);
  }

  if (abiertos.any((i) => grupos[i].alturas.contains(altura))) {
    return (clase: ClaseAtaque.repetido, grupo: null);
  }

  if (toleranciaMs != null) {
    if (grupos[actual].alturas.contains(altura)) {
      return (clase: ClaseAtaque.adelantado, grupo: null);
    }
    // Grupos ya resueltos cuya ventana sigue abierta: volver a golpear una
    // de sus notas es un repetido, no una nota ajena.
    for (var i = actual - 1;
        i >= 0 && grupos[i].inicioMs + toleranciaMs >= ms;
        i--) {
      if (grupos[i].alturas.contains(altura)) {
        return (clase: ClaseAtaque.repetido, grupo: null);
      }
    }
  }

  if (toleradas.contains(altura)) {
    return (clase: ClaseAtaque.tolerado, grupo: null);
  }
  return (clase: ClaseAtaque.ajeno, grupo: null);
}
