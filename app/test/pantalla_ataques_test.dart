/// La pantalla pinta el acierto desde el estado del motor, no desde las
/// teclas bajadas.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/sesion/motor.dart';
import 'package:app/ui/vista_cascada.dart';

import 'apoyo/pianista.dart';

Nota _nota(int altura, int inicio) => Nota(
      altura: altura,
      inicioMs: inicio,
      duracionMs: 250,
      velocidad: 64,
      pista: 0,
      canal: 0,
      mano: Mano.derecha,
    );

void main() {
  test('grupo N+1 igual al N con las teclas mantenidas: nada se pinta acertado',
      () {
    final motor = MotorPractica(Cancion(
      notas: [for (final a in [60, 64, 67]) _nota(a, 0)] +
          [for (final a in [60, 64, 67]) _nota(a, 1000)],
      pulsosPorNegra: 480,
      nombresPistas: const ['Piano'],
      tempos: const [(0, 500000)],
    ));
    final pianista = Pianista(motor);
    pianista.tocar([60, 64, 67]);
    expect(motor.indice, 1);

    // Las tres teclas siguen abajo, sin ataque nuevo.
    expect(motor.recibidasActual, isEmpty);
    final esperadas = motor.grupoActual!.alturas;
    for (final a in [60, 64, 67]) {
      expect(
        estadoDeTecla(
          altura: a,
          esperadas: esperadas,
          sonando: {60, 64, 67},
          toleradas: motor.toleradas,
          acertadas: motor.recibidasActual,
        ),
        isNot(EstadoTecla.acertada),
        reason: 'la tecla $a no recibió ataque en el grupo actual',
      );
    }

    // Al volver a pulsar una, solo esa pasa a acertada.
    pianista.soltar(60);
    pianista.pulsar(60);
    expect(motor.recibidasActual, {60});
    expect(
      estadoDeTecla(
        altura: 60,
        esperadas: esperadas,
        sonando: {60, 64, 67},
        toleradas: motor.toleradas,
        acertadas: motor.recibidasActual,
      ),
      EstadoTecla.acertada,
    );
  });
}
