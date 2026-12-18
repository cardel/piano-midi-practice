/// Descubrimiento de dispositivos MIDI y flujo de notas pulsadas.
///
/// Envuelve `flutter_midi_command` para que el resto de la aplicación no
/// dependa de sus tipos. El motor de práctica solo necesita saber qué alturas
/// están sonando; de qué transporte llegaron es asunto de esta capa.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_midi_command/flutter_midi_command_messages.dart';

/// Una tecla pulsada o soltada en el instrumento.
class Pulsacion {
  const Pulsacion({
    required this.altura,
    required this.velocidad,
    required this.canal,
    required this.presionada,
  });

  final int altura;
  final int velocidad;
  final int canal;

  /// Falso cuando la tecla se soltó.
  final bool presionada;

  @override
  String toString() =>
      '${presionada ? "on " : "off"} $altura v$velocidad c$canal';
}

class EntradaMidi {
  EntradaMidi._(this._comando);

  /// Una sola por aplicación.
  ///
  /// `MidiCommand` ya es un singleton, así que varias `EntradaMidi` envolverían
  /// el mismo objeto con estados distintos: conectar desde una pantalla no se
  /// vería en la otra, y cerrar cualquiera de las dos desconectaría el
  /// instrumento para ambas. Hay un solo subsistema MIDI y aquí hay un solo
  /// objeto que lo represente.
  static EntradaMidi? _instancia;

  factory EntradaMidi() => _instancia ??= EntradaMidi._(MidiCommand());

  /// Instancia aislada con un doble, para pruebas.
  @visibleForTesting
  EntradaMidi.paraPruebas(this._comando);

  final MidiCommand _comando;
  final _pulsaciones = StreamController<Pulsacion>.broadcast();
  StreamSubscription<MidiDataReceivedEvent>? _suscripcion;
  MidiDevice? _conectado;

  /// Las teclas que el instrumento tiene pulsadas ahora mismo.
  final Set<int> sonando = {};

  Stream<Pulsacion> get pulsaciones => _pulsaciones.stream;
  MidiDevice? get conectado => _conectado;

  /// Cambios en la lista de dispositivos: alguien enchufó o desenchufó algo.
  Stream<MidiSetupChange>? get cambiosDeConfiguracion =>
      _comando.onMidiSetupChanged;

  Future<List<MidiDevice>> dispositivos() async {
    final lista = await _comando.devices ?? const <MidiDevice>[];
    if (registrarEnConsola) {
      for (final d in lista) {
        _trazar('DISPOSITIVO id=${d.id} tipo=${d.type.name} '
            'entradas=${d.inputPorts.length} salidas=${d.outputPorts.length} '
            '${d.name}');
      }
    }
    return lista;
  }

  Future<void> conectar(MidiDevice dispositivo) async {
    await desconectar();
    await _comando.connectToDevice(dispositivo);
    _conectado = dispositivo;
    if (registrarEnConsola) _trazar('CONECTADO ${dispositivo.name}');
    _suscripcion = _comando.onMidiDataReceived?.listen(_alRecibir);
  }

  Future<void> desconectar() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
    final anterior = _conectado;
    if (anterior != null) _comando.disconnectDevice(anterior);
    _conectado = null;
    sonando.clear();
  }

  /// Mete un evento como si viniera del instrumento.
  ///
  /// Existe porque el descubrimiento de dispositivos del paquete solo admite
  /// puertos ALSA marcados como hardware: un puerto virtual del kernel no
  /// sirve para probar, así que la cadena se cierra por aquí, que es el
  /// límite de lo que este proyecto controla.
  @visibleForTesting
  void inyectar(MidiDataReceivedEvent evento) => _alRecibir(evento);

  void _alRecibir(MidiDataReceivedEvent evento) {
    final mensaje = evento.message;
    // Un NOTE_ON con velocidad 0 es el NOTE_OFF que usan casi todos los
    // instrumentos; el paquete ya lo entrega como NoteOffMessage, pero se
    // comprueba igual por si algún firmware envía el otro.
    if (mensaje is NoteOnMessage) {
      if (mensaje.velocity > 0) {
        sonando.add(mensaje.note);
        _emitir(mensaje.note, mensaje.velocity, mensaje.channel, true);
      } else {
        sonando.remove(mensaje.note);
        _emitir(mensaje.note, 0, mensaje.channel, false);
      }
    } else if (mensaje is NoteOffMessage) {
      sonando.remove(mensaje.note);
      _emitir(mensaje.note, 0, mensaje.channel, false);
    }
  }

  /// Reloj desde la primera nota recibida, para medir la llegada de cada
  /// pulsación sin depender de la hora del sistema.
  final _reloj = Stopwatch();

  void _emitir(int altura, int velocidad, int canal, bool presionada) {
    if (!_reloj.isRunning) _reloj.start();
    if (registrarEnConsola) {
      // Una línea por evento, con el desfase desde la primera nota. Es lo
      // que permite contrastar lo recibido contra los tiempos del archivo.
      // Va por stderr porque stdout se queda en el búfer al redirigir a un
      // archivo, y entonces la traza no aparece hasta que el proceso muere.
      _trazar('MIDI ${_reloj.elapsedMilliseconds} '
          '${presionada ? 1 : 0} $altura $velocidad $canal');
    }
    _pulsaciones.add(Pulsacion(
      altura: altura,
      velocidad: velocidad,
      canal: canal,
      presionada: presionada,
    ));
  }

  /// Deja una traza por consola de cada evento entrante. Sirve para medir la
  /// entrada contra un archivo conocido.
  ///
  /// `bool.fromEnvironment` solo lee el valor de `--dart-define` cuando se
  /// evalúa como constante; fuera de un contexto `const` devuelve siempre el
  /// valor por defecto.
  static const registrarEnConsola = bool.fromEnvironment('TRAZA_MIDI');

  void _trazar(String linea) {
    stderr.writeln(linea);
  }

  /// Busca dispositivos y se engancha al primero que pueda mandar notas.
  ///
  /// Se llama al arrancar la aplicación y no al abrir una pestaña: las
  /// pestañas se construyen la primera vez que se visitan, así que el piano
  /// no se habría conectado hasta que alguien entrara en la de MIDI.
  Future<MidiDevice?> conectarAlPrimero() async {
    if (_conectado != null) return _conectado;
    final lista = await dispositivos();
    final candidato = lista.where((d) => d.outputPorts.isNotEmpty).firstOrNull;
    if (candidato == null) return null;
    await conectar(candidato);
    return candidato;
  }

  /// Suelta el instrumento y cierra el flujo.
  ///
  /// No se llama al cerrar una pantalla: la instancia es compartida y hacerlo
  /// dejaría a las demás sin entrada. Es para el cierre de la aplicación o
  /// para una prueba que quiera empezar de cero.
  Future<void> liberar() async {
    await desconectar();
    await _pulsaciones.close();
    if (identical(_instancia, this)) _instancia = null;
  }
}
