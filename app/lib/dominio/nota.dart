/// Una nota y la mano que la toca.
library;

/// Nombres de las doce clases de altura, en la convención donde C4 es el do
/// central y corresponde al número MIDI 60.
const _nombres = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
];

enum Mano { derecha, izquierda }

/// Una nota del archivo, con los tiempos ya convertidos a milisegundos.
///
/// Los ticks del archivo no sobreviven a esta capa: el motor de práctica
/// trabaja en tiempo real y la conversión depende de los cambios de tempo,
/// que solo el lector conoce.
class Nota implements Comparable<Nota> {
  const Nota({
    required this.altura,
    required this.inicioMs,
    required this.duracionMs,
    required this.velocidad,
    required this.pista,
    required this.canal,
    this.mano,
  });

  /// Número MIDI, de 0 a 127. 60 es el do central.
  final int altura;
  final int inicioMs;
  final int duracionMs;

  /// Fuerza del ataque, de 1 a 127. Un NOTE_ON con velocidad 0 es un NOTE_OFF
  /// y nunca llega hasta aquí.
  final int velocidad;

  final int pista;
  final int canal;

  /// Queda en nulo mientras nadie haya decidido el reparto de manos.
  final Mano? mano;

  int get finMs => inicioMs + duracionMs;

  /// `60` produce `C4`; `45`, `A2`.
  String get nombre => '${_nombres[altura % 12]}${altura ~/ 12 - 1}';

  Nota conMano(Mano m) => Nota(
        altura: altura,
        inicioMs: inicioMs,
        duracionMs: duracionMs,
        velocidad: velocidad,
        pista: pista,
        canal: canal,
        mano: m,
      );

  /// Ordena por tiempo y, dentro del mismo instante, de grave a agudo. El
  /// segundo criterio hace que los acordes salgan siempre en el mismo orden,
  /// que es lo que permite comparar dos lecturas del mismo archivo.
  @override
  int compareTo(Nota otra) => inicioMs != otra.inicioMs
      ? inicioMs.compareTo(otra.inicioMs)
      : altura.compareTo(otra.altura);

  @override
  String toString() => '$nombre @${inicioMs}ms x${duracionMs}ms p$pista';
}
