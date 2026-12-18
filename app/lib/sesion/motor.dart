/// Motor de práctica: dónde va el cabezal, qué toca ahora y qué se acertó.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../dominio/cancion.dart';
import 'evaluacion.dart';

/// Velocidades de práctica. Por debajo del original, nunca por encima.
const velocidadesDisponibles = [0.25, 0.5, 0.75, 1.0];

/// Cuánto puede desviarse una nota de su tiempo escrito y seguir contando.
///
/// 250 ms a cada lado. Por debajo de unos 150 ms el ejercicio se vuelve
/// injusto para un principiante, que es justo quien practica despacio; por
/// encima de 300 ms deja de medir el ritmo. La ventana va en tiempo musical,
/// así que practicar al 50 % la duplica en tiempo real: es parte de lo que
/// hace más fácil una velocidad lenta.
const toleranciaPorDefectoMs = 250;

enum ModoPractica {
  /// El cabezal se detiene en cada grupo hasta que suena. Sin límite de
  /// tiempo: el ejercicio espera.
  espera,

  /// El cabezal no se detiene. Cada grupo tiene una ventana alrededor de su
  /// tiempo escrito, y fuera de ella se da por perdido.
  tempo,
}

class MotorPractica extends ChangeNotifier {
  MotorPractica(
    this.cancion, {
    double velocidad = 1.0,
    this.modo = ModoPractica.espera,
    this.toleranciaMs = toleranciaPorDefectoMs,
  })  : grupos = cancion.agrupar(),
        _velocidad = velocidad {
    if (velocidad <= 0) {
      throw ArgumentError.value(velocidad, 'velocidad', 'debe ser positiva');
    }
    if (toleranciaMs < 0) {
      throw ArgumentError.value(toleranciaMs, 'toleranciaMs', 'no puede ser negativa');
    }
  }

  final Cancion cancion;
  final List<GrupoSimultaneo> grupos;

  ModoPractica modo;
  int toleranciaMs;

  int _indice = 0;
  int _cabezaMs = 0;
  double _velocidad;
  Resultado? _ultimo;
  final Set<int> _aciertos = {};
  int _fallos = 0;
  int _perdidos = 0;

  /// Grupos ya acertados o perdidos. A tempo un grupo posterior puede
  /// resolverse antes que el actual, y el índice lo salta al llegar a él.
  final Set<int> _resueltos = {};

  /// Alturas que cada grupo lleva recibidas como ataque propio.
  final Map<int, Set<int>> _atacadas = {};

  /// Teclas bajadas legítimamente: cuando se atacaron eran esperadas, se
  /// toleraban o se adelantaban. Siguen sin ser error mientras estén bajadas,
  /// aunque pase su fin escrito (legato, bajo Alberti, soltar tarde).
  final Set<int> _legitimas = {};

  int get indice => _indice;
  double get velocidad => _velocidad;
  Resultado? get ultimoResultado => _ultimo;
  int get fallos => _fallos;
  int get perdidos => _perdidos;
  int get aciertos => _aciertos.length;
  bool get terminada => _indice >= grupos.length;

  /// Posición del cabezal en tiempo musical.
  int get cabezaMs => _cabezaMs;

  /// Alturas del grupo actual que ya recibieron un ataque propio. La pantalla
  /// pinta el acierto con esto, no con las teclas bajadas: una tecla mantenida
  /// desde el grupo anterior no está aquí hasta que se vuelve a pulsar.
  Set<int> get recibidasActual {
    final actual = grupoActual;
    if (actual == null) return const {};
    return {...?_atacadas[_indice]}..retainAll(actual.alturas);
  }

  GrupoSimultaneo? get grupoActual => terminada ? null : grupos[_indice];

  /// Los grupos que vienen, para dibujarlos cayendo.
  Iterable<GrupoSimultaneo> siguientes(int cuantos) =>
      grupos.skip(_indice).take(cuantos);

  /// Lo que la partitura deja sonar en el grupo actual sin ser error. Se
  /// calcula una vez por grupo y no en cada pulsación, que llegan a ráfagas.
  Set<int> _toleradasCache = const {};
  int _indiceCache = -1;

  /// Alturas que pueden estar bajadas sin ser error: las que la partitura
  /// deja sonar en el grupo actual y las teclas que el pianista bajó
  /// legítimamente y no ha soltado. La interfaz las necesita para no
  /// pintarlas en rojo.
  Set<int> get toleradas =>
      _legitimas.isEmpty ? _toleradas : {..._toleradas, ..._legitimas};

  Set<int> get _toleradas {
    if (_indiceCache != _indice) {
      final actual = grupoActual;
      // Desde el grupo anterior: en el hueco entre uno y otro el pianista
      // sigue con los dedos puestos, y volver a golpear esas notas no es un
      // error.
      final desde = _indice > 0 ? grupos[_indice - 1].inicioMs : 0;
      _toleradasCache = actual == null
          ? const {}
          : cancion.sonandoEntre(desde, actual.inicioMs);
      _indiceCache = _indice;
    }
    return _toleradasCache;
  }

  /// Convierte tiempo musical en tiempo de práctica.
  ///
  /// A media velocidad, un pasaje escrito en dos segundos ocupa cuatro. La
  /// división va aquí y en ningún otro sitio: el resto del motor razona en
  /// tiempo musical.
  int aTiempoDePractica(int musicalMs) => (musicalMs / _velocidad).round();

  set velocidad(double v) {
    if (v <= 0) throw ArgumentError.value(v, 'velocidad', 'debe ser positiva');
    _velocidad = v;
    notifyListeners();
  }

  /// Ventana en la que el grupo [i] admite ser tocado, en modo a tempo.
  (int, int) ventanaDe(int i) =>
      (grupos[i].inicioMs - toleranciaMs, grupos[i].inicioMs + toleranciaMs);

  /// Si el grupo actual acepta pulsaciones ahora mismo.
  bool get enVentana {
    if (modo == ModoPractica.espera) return true;
    if (terminada) return false;
    final (desde, hasta) = ventanaDe(_indice);
    return _cabezaMs >= desde && _cabezaMs <= hasta;
  }

  /// Adelanta el cabezal [deltaMs] de tiempo musical.
  ///
  /// En modo espera el cabezal no rebasa el inicio del grupo pendiente: la
  /// música se detiene ahí, que es lo que distingue este modo. En modo a
  /// tempo no se detiene nunca y los grupos cuya ventana se cierra se dan por
  /// perdidos.
  void avanzar(int deltaMs) {
    if (deltaMs <= 0) return;
    final objetivo = _cabezaMs + deltaMs;

    if (modo == ModoPractica.espera) {
      final actual = grupoActual;
      _cabezaMs = actual == null ? objetivo : math.min(objetivo, actual.inicioMs);
      notifyListeners();
      return;
    }

    _cabezaMs = objetivo;
    var huboPerdidas = false;
    while (!terminada && _cabezaMs > ventanaDe(_indice).$2) {
      _perdidos++;
      _resueltos.add(_indice);
      _indice++;
      _saltarResueltos();
      huboPerdidas = true;
    }
    if (huboPerdidas) {
      _ultimo = const Resultado(
        veredicto: Veredicto.perdido,
        faltan: {},
        sobran: {},
      );
    }
    notifyListeners();
  }

  /// Procesa un evento del teclado: la tecla [altura] se pulsó ([abajo]) o
  /// se soltó.
  ///
  /// Lo que decide es el ataque y no el estado de las teclas: una nota que
  /// viene sostenida de antes no cumple el grupo aunque esté bajada, hay que
  /// volver a pulsarla. Un acorde se arma tecla a tecla, en cualquier orden.
  /// Una altura ajena suma un fallo por ataque, no por cada evento mientras
  /// siga bajada. Soltar no da veredicto y devuelve nulo.
  Resultado? alTocar(int altura, {required bool abajo}) {
    if (!abajo) {
      if (_legitimas.remove(altura)) notifyListeners();
      return null;
    }
    final actual = grupoActual;
    if (actual == null) return null;

    final destino = clasificarAtaque(
      altura: altura,
      ms: _cabezaMs,
      grupos: grupos,
      actual: _indice,
      resueltos: _resueltos,
      atacadas: _atacadas,
      toleradas: _toleradas,
      toleranciaMs: modo == ModoPractica.tempo ? toleranciaMs : null,
    );

    final Resultado resultado;
    final clase = destino.clase;
    if (clase == ClaseAtaque.cuenta) {
      final i = destino.grupo!;
      final atacadas = _atacadas.putIfAbsent(i, () => <int>{})..add(altura);
      resultado = evaluar(grupos[i], atacadas);
      _legitimas.add(altura);
      if (resultado.avanza) {
        _aciertos.add(i);
        _resueltos.add(i);
        _atacadas.remove(i);
        _saltarResueltos();
      }
    } else if (clase == ClaseAtaque.ajeno) {
      _fallos++;
      resultado = Resultado(
        veredicto: Veredicto.erroneo,
        faltan: _faltanDe(_indice),
        sobran: {altura},
      );
    } else if (clase == ClaseAtaque.adelantado) {
      // Adelantarse no es un error del que haya que penalizar, pero tampoco
      // cuenta: la nota se vuelve a pulsar cuando abra la ventana.
      _legitimas.add(altura);
      resultado = Resultado(
        veredicto: Veredicto.fueraDeTiempo,
        faltan: _faltanDe(_indice),
        sobran: const <int>{},
      );
    } else {
      // Repetido o tolerado: ni cuenta ni penaliza.
      _legitimas.add(altura);
      resultado = evaluar(actual, _atacadas[_indice] ?? const <int>{});
    }

    _ultimo = resultado;
    notifyListeners();
    return resultado;
  }

  Set<int> _faltanDe(int i) =>
      grupos[i].alturas.difference(_atacadas[i] ?? const <int>{});

  void _saltarResueltos() {
    while (!terminada && _resueltos.contains(_indice)) {
      _indice++;
    }
  }

  /// Vuelve al principio y borra la cuenta. Las teclas bajadas legítimamente
  /// siguen tolerándose: el pianista no las ha soltado.
  void reiniciar() {
    _indice = 0;
    _cabezaMs = 0;
    _ultimo = null;
    _aciertos.clear();
    _fallos = 0;
    _perdidos = 0;
    _resueltos.clear();
    _atacadas.clear();
    notifyListeners();
  }

  /// Salta a un grupo concreto, para repetir un fragmento.
  void irA(int indice) {
    _indice = indice.clamp(0, grupos.length);
    _resueltos.clear();
    _atacadas.clear();
    _cabezaMs = terminada ? cancion.duracionMs : grupos[_indice].inicioMs;
    _ultimo = null;
    notifyListeners();
  }
}
