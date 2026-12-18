/// El acierto se decide por ataques, no por las teclas que están bajadas.
///
/// Cada prueba es una forma de tocar: lo que hace el pianista con los dedos y
/// lo que la música dice que eso vale.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/dominio/nota.dart';
import 'package:app/sesion/evaluacion.dart';
import 'package:app/sesion/motor.dart';

import 'apoyo/pianista.dart';

Nota _nota(int altura, int inicio, {int duracion = 250}) => Nota(
      altura: altura,
      inicioMs: inicio,
      duracionMs: duracion,
      velocidad: 64,
      pista: 0,
      canal: 0,
      mano: Mano.derecha,
    );

Cancion _cancion(List<Nota> notas) => Cancion(
      notas: notas,
      pulsosPorNegra: 480,
      nombresPistas: const ['Piano'],
      tempos: const [(0, 500000)],
    );

/// Un acorde de [alturas] que empieza en [inicio].
List<Nota> _acorde(List<int> alturas, int inicio, {int duracion = 250}) =>
    [for (final a in alturas) _nota(a, inicio, duracion: duracion)];

void main() {
  group('una nota repetida se vuelve a pulsar', () {
    test('un acorde repetido sin volver a pulsarlo queda incompleto', () {
      // Do mayor dos veces, en 0 y en 1000 ms.
      final motor = MotorPractica(_cancion([
        ..._acorde([60, 64, 67], 0, duracion: 1000),
        ..._acorde([60, 64, 67], 1000),
      ]));
      final pianista = Pianista(motor);

      pianista.tocar([60, 64, 67]);
      expect(motor.aciertos, 1);
      expect(motor.indice, 1);

      // Deja el acorde abajo y vuelve a pulsar solo el do.
      pianista.soltar(60);
      final r = pianista.pulsar(60);
      expect(r!.veredicto, Veredicto.incompleto);
      expect(r.faltan, {64, 67},
          reason: 'mi y sol siguen bajados desde el primer acorde, sin ataque');
      expect(motor.aciertos, 1);
      expect(motor.fallos, 0);

      // Al repetir las otras dos, el acorde vale.
      final fin = pianista.tocar([64, 67], mantener: {60});
      expect(fin!.veredicto, Veredicto.correcto);
      expect(motor.aciertos, 2);
    });

    test('un acorde que es parte del anterior no se acierta levantando un dedo',
        () {
      // El caso de los grupos 10 y 11 de la pieza: [C3 E3 A3 C4] y [C3 E3 A3].
      final motor = MotorPractica(_cancion([
        ..._acorde([48, 52, 57, 60], 0, duracion: 1000),
        ..._acorde([48, 52, 57], 1000),
      ]));
      final pianista = Pianista(motor);
      pianista.tocar([48, 52, 57, 60]);
      expect(motor.indice, 1);

      pianista.soltar(60);
      expect(pianista.bajadas, {48, 52, 57});
      expect(motor.aciertos, 1,
          reason: 'lo que queda bajado es el acorde, pero nadie lo atacó');
      expect(motor.indice, 1);

      final r = pianista.tocar([48, 52, 57]);
      expect(r!.veredicto, Veredicto.correcto);
      expect(motor.aciertos, 2);
      expect(motor.fallos, 0);
    });
  });

  group('sostener con el dedo', () {
    test('mantener una nota más allá de su fin escrito no es error', () {
      // Bajo Alberti en corcheas: do, sol, mi, sol. El do termina en 250 ms
      // y el pianista lo mantiene bajado toda la figura.
      final motor = MotorPractica(_cancion([
        _nota(48, 0),
        _nota(55, 250),
        _nota(52, 500),
        _nota(55, 750),
      ]));
      final pianista = Pianista(motor);

      pianista.pulsar(48);
      pianista.tocar([55], mantener: {48});
      pianista.tocar([52], mantener: {48});
      expect(motor.indice, 3);
      expect(motor.toleradas, contains(48),
          reason: 'la pantalla no debe pintar en rojo el do sostenido');

      pianista.soltar(48);
      expect(motor.toleradas, isNot(contains(48)),
          reason: 'al soltarla deja de tolerarse');

      pianista.tocar([55]);
      expect(motor.aciertos, 4);
      expect(motor.fallos, 0);
    });

    test('a tempo, el mismo bajo sostenido tampoco suma fallos', () {
      final motor = MotorPractica(
        _cancion([
          _nota(48, 0),
          _nota(55, 250),
          _nota(52, 500),
          _nota(55, 750),
        ]),
        modo: ModoPractica.tempo,
      );
      final pianista = Pianista(motor);
      pianista.pulsar(48);
      for (final (ms, altura) in [(250, 55), (500, 52), (750, 55)]) {
        motor.avanzar(ms - motor.cabezaMs);
        pianista.tocar([altura], mantener: {48});
      }
      expect(motor.aciertos, 4);
      expect(motor.fallos, 0);
      expect(motor.perdidos, 0);
    });
  });

  group('un error por ataque', () {
    test('una tecla ajena mantenida durante varios eventos es un solo error',
        () {
      final motor = MotorPractica(_cancion(_acorde([60, 64, 67, 72], 0)));
      final pianista = Pianista(motor);

      final r = pianista.pulsar(61);
      expect(r!.veredicto, Veredicto.erroneo);
      expect(r.sobran, {61});

      // El do sostenido sigue abajo mientras arma el acorde y suelta otras.
      pianista.pulsar(60);
      pianista.pulsar(64);
      pianista.soltar(64);
      pianista.pulsar(64);
      pianista.pulsar(67);
      expect(motor.fallos, 1);

      // La tecla equivocada no invalida el acorde que sí se tocó.
      pianista.pulsar(72);
      expect(motor.aciertos, 1);
      expect(motor.fallos, 1);
    });
  });

  group('a tempo con ventanas solapadas', () {
    test('saltar un grupo y tocar el siguiente a tiempo: 1 perdido, 1 acierto',
        () {
      // A 250 ms de distancia y con 250 de tolerancia, la ventana del
      // segundo grupo abre justo en el inicio del primero.
      final motor = MotorPractica(
        _cancion([_nota(60, 1000), ..._acorde([64, 67], 1250)]),
        modo: ModoPractica.tempo,
      );
      final pianista = Pianista(motor);

      motor.avanzar(1250);
      pianista.tocar([64, 67]);
      expect(motor.aciertos, 1);
      expect(motor.fallos, 0,
          reason: 'las notas del segundo grupo no son ajenas al primero');

      motor.avanzar(1);
      expect(motor.perdidos, 1);
      expect(motor.aciertos, 1);
      expect(motor.fallos, 0);
      expect(motor.terminada, isTrue);
    });

    test('un acorde repetido se asigna al grupo de hora más cercana', () {
      final motor = MotorPractica(
        _cancion([
          ..._acorde([60, 64], 1000),
          ..._acorde([60, 64], 1250),
        ]),
        modo: ModoPractica.tempo,
      );
      final pianista = Pianista(motor);

      motor.avanzar(1000);
      pianista.tocar([60, 64]);
      expect(motor.indice, 1, reason: 'en 1000 ms el más cercano es el primero');

      motor.avanzar(250);
      pianista.tocar([60, 64]);
      expect(motor.aciertos, 2);
      expect(motor.fallos, 0);
    });
  });

  group('ataques dentro de la ventana antes de llegar al grupo', () {
    test('un acorde atacado mientras el motor espera al anterior cuenta', () {
      // [do mi] en 0 y [sol do'] en 150. El pianista empieza el primero,
      // adelanta el segundo dentro de su ventana y termina el primero.
      final motor = MotorPractica(
        _cancion([..._acorde([60, 64], 0), ..._acorde([67, 72], 150)]),
        modo: ModoPractica.tempo,
      );
      final pianista = Pianista(motor);

      pianista.pulsar(60);
      motor.avanzar(100);
      pianista.tocar([67, 72], mantener: {60});
      expect(motor.indice, 0, reason: 'el primer grupo sigue pendiente');
      expect(motor.aciertos, 1, reason: 'el segundo ya cuenta');
      expect(motor.fallos, 0);

      motor.avanzar(20);
      pianista.tocar([64], mantener: pianista.bajadas);
      expect(motor.aciertos, 2);
      expect(motor.fallos, 0);
      expect(motor.terminada, isTrue);
    });

    test('dentro de la anticipación cuenta; antes de la ventana no', () {
      final motor = MotorPractica(
        _cancion(_acorde([60, 64], 1000)),
        modo: ModoPractica.tempo,
      );
      final pianista = Pianista(motor);

      // A 260 ms del tiempo escrito: la ventana aún no abre.
      motor.avanzar(740);
      final antes = pianista.tocar([60, 64]);
      expect(antes!.veredicto, Veredicto.fueraDeTiempo);
      expect(motor.fallos, 0);

      // Abrir la ventana con el acorde bajado no lo convierte en ataque.
      motor.avanzar(20);
      expect(motor.aciertos, 0);

      // A 240 ms del tiempo escrito, dentro de la ventana, sí cuenta.
      final dentro = pianista.tocar([60, 64]);
      expect(dentro!.veredicto, Veredicto.correcto);
      expect(motor.aciertos, 1);
      expect(motor.perdidos, 0);
    });
  });
}
