/// Un pianista simulado que habla con el motor por eventos de tecla, como el
/// instrumento.
///
/// Lleva qué teclas tiene bajadas para que las pruebas no puedan hacer lo que
/// un piano no permite: atacar una tecla que ya está abajo. Pulsar una tecla
/// bajada la suelta primero y la vuelve a pulsar, que es lo que hace quien
/// repite una nota.
library;

import 'package:app/sesion/evaluacion.dart';
import 'package:app/sesion/motor.dart';

class Pianista {
  Pianista(this.motor);

  final MotorPractica motor;

  /// Las teclas que tiene bajadas ahora.
  final Set<int> bajadas = {};

  /// Todos los veredictos que devolvió el motor, en orden.
  final List<Resultado> resultados = [];

  /// Ataca [altura]. Si ya estaba bajada, la levanta antes.
  Resultado? pulsar(int altura) {
    if (bajadas.contains(altura)) soltar(altura);
    bajadas.add(altura);
    final r = motor.alTocar(altura, abajo: true);
    if (r != null) resultados.add(r);
    return r;
  }

  void soltar(int altura) {
    if (bajadas.remove(altura)) motor.alTocar(altura, abajo: false);
  }

  /// Levanta todo lo bajado salvo [mantener].
  void soltarSalvo(Set<int> mantener) {
    for (final altura in bajadas.difference(mantener).toList()) {
      soltar(altura);
    }
  }

  void soltarTodo() => soltarSalvo(const {});

  /// Levanta lo que no está en [mantener] y ataca [alturas] una a una, en
  /// ese orden. Devuelve el último veredicto.
  Resultado? tocar(Iterable<int> alturas, {Set<int> mantener = const {}}) {
    soltarSalvo(mantener);
    Resultado? ultimo;
    for (final altura in alturas) {
      ultimo = pulsar(altura);
    }
    return ultimo;
  }
}
