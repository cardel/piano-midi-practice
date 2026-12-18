/// Cómo sigue el tiempo cada modo y cómo verifica las notas.
///
/// Modo espera: el cabezal se detiene en la nota hasta que suena.
/// Modo a tempo: el cabezal no para y hay ventana de tolerancia.
@Tags(['pieza-local'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/cancion.dart';
import 'package:app/midi/lector_smf.dart';
import 'package:app/sesion/evaluacion.dart';
import 'package:app/sesion/motor.dart';

import 'apoyo/pianista.dart';

Cancion _cancion() =>
    LectorSmf(File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync())
        .leer()
        .conManos();

/// Lo que un pianista tendría bajo los dedos en [ms], por notas largas.
Set<int> _sostenidasEn(Cancion c, int ms) => c.sostenidasEn(ms);

void main() {
  group('modo espera: el cabezal se detiene en la nota', () {
    test('no rebasa el inicio del grupo pendiente por mucho que corra', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.espera);
      final primero = motor.grupos.first.inicioMs;
      final segundo = motor.grupos[1].inicioMs;
      expect(segundo, greaterThan(primero));

      motor.avanzar(60000); // un minuto de golpe
      expect(motor.cabezaMs, primero,
          reason: 'el cabezal debe quedarse clavado en el grupo pendiente');
      expect(motor.indice, 0);
    });

    test('al acertar, el cabezal sigue hasta el grupo siguiente', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.espera);
      motor.avanzar(60000);
      Pianista(motor).tocar(motor.grupoActual!.alturas);
      expect(motor.indice, 1);

      motor.avanzar(60000);
      expect(motor.cabezaMs, motor.grupos[1].inicioMs);
    });

    test('tocar tardísimo no pierde ningún grupo', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.espera);
      final pianista = Pianista(motor);
      while (!motor.terminada) {
        // Diez segundos de retraso antes de cada nota.
        motor.avanzar(10000);
        final grupo = motor.grupoActual!;
        pianista.tocar(grupo.alturas,
            mantener: _sostenidasEn(cancion, grupo.inicioMs));
      }
      expect(motor.aciertos, 193);
      expect(motor.perdidos, 0);
      expect(motor.fallos, 0);
    });

    test('no hay ventana: siempre se admite la pulsación', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.espera);
      expect(motor.enVentana, isTrue);
      motor.avanzar(1);
      expect(motor.enVentana, isTrue);
    });
  });

  group('modo a tempo: el cabezal no se detiene', () {
    test('avanza aunque no se toque nada', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      motor.avanzar(5000);
      expect(motor.cabezaMs, 5000);
    });

    test('los grupos cuya ventana se cierra se dan por perdidos', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      // El grupo 0 va en 0 ms; su ventana cierra en +250.
      motor.avanzar(251);
      expect(motor.perdidos, 1);
      expect(motor.indice, 1);
      expect(motor.ultimoResultado!.veredicto, Veredicto.perdido);
    });

    test('no perderlo mientras la ventana siga abierta', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      motor.avanzar(250);
      expect(motor.perdidos, 0);
      expect(motor.indice, 0);
    });

    test('sin tocar nada se pierde la pieza entera', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      motor.avanzar(motor.cancion.duracionMs + 5000);
      expect(motor.terminada, isTrue);
      expect(motor.perdidos, 193);
      expect(motor.aciertos, 0);
    });
  });

  group('modo a tempo: la ventana verifica el ritmo', () {
    test('tocar en el tiempo escrito cuenta', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final grupo = motor.grupoActual!;
      expect(motor.enVentana, isTrue);
      final r = Pianista(motor).tocar(grupo.alturas);
      expect(r!.veredicto, Veredicto.correcto);
      expect(motor.aciertos, 1);
    });

    test('adelantarse fuera de la ventana no avanza ni penaliza', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);

      // Se acierta el grupo 0, que empieza en 0 ms. El cabezal sigue ahí.
      pianista.tocar(motor.grupoActual!.alturas);
      expect(motor.indice, 1);
      expect(motor.cabezaMs, 0);

      // El grupo 1 empieza en 1000 ms: su ventana abre en 750 y el cabezal
      // está en 0. Tocarlo ahora son las notas correctas a destiempo.
      final grupo1 = motor.grupoActual!;
      expect(grupo1.inicioMs, 1000);
      expect(motor.enVentana, isFalse);

      final r = pianista.tocar(grupo1.alturas,
          mantener: _sostenidasEn(cancion, grupo1.inicioMs));
      expect(r!.veredicto, Veredicto.fueraDeTiempo);
      expect(r.sobran, isEmpty, reason: 'las notas eran las correctas');
      expect(r.faltan, grupo1.alturas,
          reason: 'un ataque adelantado no cuenta: hay que repetirlo');
      expect(motor.indice, 1, reason: 'no avanza');
      expect(motor.fallos, 0, reason: 'adelantarse no es equivocarse');
      expect(motor.aciertos, 1, reason: 'solo cuenta el grupo 0');
    });

    test('esas mismas notas sí cuentan cuando la ventana abre', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);
      pianista.tocar(motor.grupoActual!.alturas);

      final grupo1 = motor.grupoActual!;
      motor.avanzar(760); // dentro de [750, 1250]
      expect(motor.enVentana, isTrue);

      final r = pianista.tocar(grupo1.alturas,
          mantener: _sostenidasEn(cancion, grupo1.inicioMs));
      expect(r!.veredicto, Veredicto.correcto);
      expect(motor.indice, 2);
    });

    test('el borde de la ventana admite, un milisegundo después no', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      final (desde, hasta) = motor.ventanaDe(0);
      expect(desde, -250);
      expect(hasta, 250);

      motor.avanzar(250);
      expect(motor.enVentana, isTrue);
      motor.avanzar(1);
      expect(motor.indice, 1, reason: 'el grupo 0 ya expiró');
    });

    test('la pieza entera tocada a tiempo no pierde nada', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);
      var anterior = 0;
      while (!motor.terminada) {
        final grupo = motor.grupoActual!;
        final salto = grupo.inicioMs - anterior;
        if (salto > 0) motor.avanzar(salto);
        anterior = grupo.inicioMs;
        if (motor.terminada) break;
        pianista.tocar(grupo.alturas,
            mantener: _sostenidasEn(cancion, grupo.inicioMs));
      }
      expect(motor.aciertos, 193);
      expect(motor.perdidos, 0);
      expect(motor.fallos, 0);
    });

    test('llegar siempre 200 ms tarde sigue dentro de tolerancia', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);
      var anterior = 0;
      while (!motor.terminada) {
        final grupo = motor.grupoActual!;
        final destino = grupo.inicioMs + 200;
        if (destino > anterior) motor.avanzar(destino - anterior);
        anterior = destino;
        if (motor.terminada) break;
        pianista.tocar(grupo.alturas,
            mantener: _sostenidasEn(cancion, grupo.inicioMs));
      }
      expect(motor.perdidos, 0, reason: '200 ms cabe en la ventana de 250');
      expect(motor.aciertos, 193);
    });

    test('llegar 300 ms tarde pierde los grupos', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);
      var anterior = 0;
      var intentos = 0;
      while (!motor.terminada && intentos < 500) {
        intentos++;
        final grupo = motor.grupoActual!;
        final destino = grupo.inicioMs + 300;
        if (destino > anterior) motor.avanzar(destino - anterior);
        anterior = destino;
        if (motor.terminada) break;
        pianista.tocar(grupo.alturas);
      }
      expect(motor.perdidos, greaterThan(0),
          reason: '300 ms se sale de la ventana de 250');
    });
  });

  group('acordes armados tecla a tecla', () {
    test('a tempo, un acorde lento cabe si la ventana aguanta', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final grupo = motor.grupoActual!;
      expect(grupo.esAcorde, isTrue);

      // 60 ms entre tecla y tecla: un principiante armando el acorde.
      final pianista = Pianista(motor);
      Resultado? ultimo;
      for (final nota in grupo.notas) {
        ultimo = pianista.pulsar(nota.altura);
        motor.avanzar(60);
      }
      expect(ultimo!.veredicto, Veredicto.correcto);
      expect(motor.aciertos, 1);
      expect(motor.perdidos, 0);
    });

    test('si el acorde tarda más que la ventana, el grupo se pierde', () {
      final cancion = _cancion();
      final motor =
          MotorPractica(cancion, modo: ModoPractica.tempo, toleranciaMs: 100);
      final grupo = motor.grupoActual!;
      final pianista = Pianista(motor);
      for (final nota in grupo.notas) {
        pianista.pulsar(nota.altura);
        motor.avanzar(80); // tres notas a 80 ms se salen de los 100
      }
      expect(motor.perdidos, greaterThan(0));
      expect(motor.aciertos, 0);
    });

    test('en modo espera, un acorde lento nunca se pierde', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.espera);
      final grupo = motor.grupoActual!;
      final pianista = Pianista(motor);
      Resultado? ultimo;
      for (final nota in grupo.notas) {
        ultimo = pianista.pulsar(nota.altura);
        motor.avanzar(5000); // cinco segundos entre tecla y tecla
      }
      expect(ultimo!.veredicto, Veredicto.correcto);
      expect(motor.perdidos, 0);
    });

    test('la pieza entera armando cada acorde tecla a tecla, a tempo', () {
      final cancion = _cancion();
      final motor = MotorPractica(cancion, modo: ModoPractica.tempo);
      final pianista = Pianista(motor);

      while (!motor.terminada) {
        final grupo = motor.grupoActual!;
        final indiceAntes = motor.indice;

        // Llegar al tiempo escrito del grupo. El cabezal del motor es el
        // reloj; llevar otro aparte fue justo el defecto que se corrigió.
        if (grupo.inicioMs > motor.cabezaMs) {
          motor.avanzar(grupo.inicioMs - motor.cabezaMs);
        }
        if (motor.indice != indiceAntes) {
          fail('el grupo $indiceAntes expiró antes de poder tocarlo');
        }

        pianista.soltarSalvo(cancion.sostenidasEn(grupo.inicioMs));
        for (final nota in grupo.notas) {
          pianista.pulsar(nota.altura);
          if (motor.indice != indiceAntes) break;
          motor.avanzar(40); // 40 ms entre tecla y tecla
        }

        if (motor.indice == indiceAntes) {
          fail('el grupo $indiceAntes no avanzó tras tocar todas sus notas');
        }
      }

      expect(motor.aciertos, 193);
      expect(motor.perdidos, 0);
      expect(motor.fallos, 0);
    });
  });

  group('la tolerancia es configurable', () {
    test('una tolerancia mayor admite más retraso', () {
      final motor =
          MotorPractica(_cancion(), modo: ModoPractica.tempo, toleranciaMs: 600);
      motor.avanzar(500);
      expect(motor.perdidos, 0);
      expect(motor.enVentana, isTrue);
    });

    test('tolerancia cero exige el instante exacto', () {
      final motor =
          MotorPractica(_cancion(), modo: ModoPractica.tempo, toleranciaMs: 0);
      expect(motor.ventanaDe(0), (0, 0));
      motor.avanzar(1);
      expect(motor.perdidos, 1);
    });

    test('rechaza una tolerancia negativa', () {
      expect(
        () => MotorPractica(_cancion(), toleranciaMs: -1),
        throwsArgumentError,
      );
    });
  });

  group('la velocidad estira la ventana en tiempo real', () {
    test('al 50 % la ventana dura el doble de tiempo real', () {
      final motor = MotorPractica(_cancion(),
          modo: ModoPractica.tempo, velocidad: 0.5);
      // La ventana son 500 ms musicales de ancho; en tiempo real, 1000.
      final (desde, hasta) = motor.ventanaDe(0);
      expect(hasta - desde, 500);
      expect(motor.aTiempoDePractica(hasta - desde), 1000);
    });
  });

  group('reinicio y salto', () {
    test('reiniciar devuelve el cabezal al cero', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      motor.avanzar(30000);
      expect(motor.cabezaMs, 30000);
      motor.reiniciar();
      expect(motor.cabezaMs, 0);
      expect(motor.perdidos, 0);
      expect(motor.indice, 0);
    });

    test('saltar a un grupo coloca el cabezal en su inicio', () {
      final motor = MotorPractica(_cancion(), modo: ModoPractica.tempo);
      motor.irA(50);
      expect(motor.cabezaMs, motor.grupos[50].inicioMs);
      expect(motor.enVentana, isTrue);
    });
  });
}
