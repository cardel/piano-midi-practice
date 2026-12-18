/// Lector de Standard MIDI File.
///
/// Escrito a mano porque `dart_midi`, el único paquete que hacía esto, lleva
/// siete años sin publicar y no es compatible con Dart 3. La implementación de
/// referencia contra la que se contrasta está en `tools/inspeccionar_midi.py`.
library;

import 'dart:typed_data';

import '../dominio/cancion.dart';
import '../dominio/nota.dart';

class ErrorMidi implements Exception {
  ErrorMidi(this.mensaje);
  final String mensaje;
  @override
  String toString() => 'ErrorMidi: $mensaje';
}

/// Microsegundos por negra cuando el archivo no declara tempo. Son 120 BPM,
/// el valor que fija la especificación.
const _tempoPorDefecto = 500000;

class LectorSmf {
  LectorSmf(this._datos);

  final Uint8List _datos;
  int _i = 0;

  int _u8() => _datos[_i++];

  int _u16() {
    final v = (_datos[_i] << 8) | _datos[_i + 1];
    _i += 2;
    return v;
  }

  int _u32() {
    final v = (_datos[_i] << 24) |
        (_datos[_i + 1] << 16) |
        (_datos[_i + 2] << 8) |
        _datos[_i + 3];
    _i += 4;
    return v;
  }

  /// Cantidad de longitud variable: siete bits por byte, el octavo indica que
  /// sigue otro. Es como el formato codifica todos los tiempos.
  int _vlq() {
    var valor = 0;
    while (true) {
      final byte = _datos[_i++];
      valor = (valor << 7) | (byte & 0x7F);
      if (byte & 0x80 == 0) return valor;
    }
  }

  String _cadena(int largo) {
    final bytes = _datos.sublist(_i, _i + largo);
    _i += largo;
    return String.fromCharCodes(bytes);
  }

  Cancion leer() {
    try {
      return _leer();
    } on RangeError catch (e) {
      // Un archivo cortado a media pista lleva al parser fuera del buffer.
      // Quien llama espera ErrorMidi para cualquier archivo mal formado, no
      // un fallo de índice que delata la implementación.
      throw ErrorMidi('archivo truncado o mal formado ($e)');
    }
  }

  Cancion _leer() {
    if (_datos.length < 14) throw ErrorMidi('archivo demasiado corto');
    if (_cadena(4) != 'MThd') throw ErrorMidi('no empieza con MThd');

    final largoCabecera = _u32();
    _u16(); // formato: 0, 1 o 2; no cambia cómo se leen las pistas
    final numeroPistas = _u16();
    final division = _u16();
    if (division & 0x8000 != 0) {
      throw ErrorMidi('división SMPTE no soportada; se espera PPQ');
    }
    _i = 8 + largoCabecera;

    final tempos = <(int, int)>[];
    final nombresPistas = <String>[];
    final crudas = <_NotaEnTicks>[];

    for (var pista = 0; pista < numeroPistas; pista++) {
      if (_cadena(4) != 'MTrk') throw ErrorMidi('pista $pista sin MTrk');
      final largo = _u32();
      final fin = _i + largo;
      _leerPista(pista, fin, tempos, nombresPistas, crudas);
      _i = fin;
    }

    if (tempos.isEmpty) tempos.add((0, _tempoPorDefecto));
    tempos.sort((a, b) => a.$1.compareTo(b.$1));

    // Una nota que abre y cierra en el mismo tick no suena ni se puede
    // dibujar. En el archivo de prueba hay exactamente una, un A3 de la
    // pista 0 que duplica el A3 que la pista 1 ya sostiene 960 ticks.
    final vivas = crudas.where((c) => c.duracion > 0).toList();

    final notas = vivas
        .map((c) => Nota(
              altura: c.altura,
              inicioMs: _aMilisegundos(c.inicio, tempos, division),
              duracionMs: _aMilisegundos(c.inicio + c.duracion, tempos, division) -
                  _aMilisegundos(c.inicio, tempos, division),
              velocidad: c.velocidad,
              pista: c.pista,
              canal: c.canal,
            ))
        .toList()
      ..sort();

    return Cancion(
      notas: notas,
      pulsosPorNegra: division,
      nombresPistas: nombresPistas,
      tempos: tempos,
      notasDescartadas: crudas.length - vivas.length + _sinCerrar,
    );
  }

  void _leerPista(
    int pista,
    int fin,
    List<(int, int)> tempos,
    List<String> nombresPistas,
    List<_NotaEnTicks> salida,
  ) {
    var tick = 0;
    int? estadoPrevio;
    var nombre = '';
    // Cada (canal, altura) puede tener varias notas abiertas si el archivo
    // vuelve a atacar antes de soltar; se cierran en el orden en que se
    // abrieron.
    final abiertas = <int, List<(int, int)>>{};

    while (_i < fin) {
      tick += _vlq();
      var estado = _datos[_i];
      if (estado & 0x80 != 0) {
        _i++;
        estadoPrevio = estado;
      } else {
        // Running status: el byte de estado se omite y vale el anterior.
        // Sin esto, la lectura se desincroniza en el primer evento
        // comprimido, y los archivos de MuseScore los comprimen.
        if (estadoPrevio == null) throw ErrorMidi('running status sin estado previo');
        estado = estadoPrevio;
      }

      if (estado == 0xFF) {
        final tipo = _u8();
        final largo = _vlq();
        final carga = _i;
        if (tipo == 0x51) {
          tempos.add((
            tick,
            (_datos[carga] << 16) | (_datos[carga + 1] << 8) | _datos[carga + 2],
          ));
        } else if (tipo == 0x03) {
          nombre = String.fromCharCodes(_datos.sublist(carga, carga + largo));
        }
        _i = carga + largo;
      } else if (estado == 0xF0 || estado == 0xF7) {
        _i += _vlq();
      } else {
        final evento = estado & 0xF0;
        final canal = estado & 0x0F;
        if (evento == 0xC0 || evento == 0xD0) {
          _i += 1; // cambio de programa y presión de canal: un solo dato
          continue;
        }
        final altura = _datos[_i];
        final velocidad = _datos[_i + 1];
        _i += 2;
        final clave = canal << 8 | altura;
        if (evento == 0x90 && velocidad > 0) {
          (abiertas[clave] ??= []).add((tick, velocidad));
        } else if (evento == 0x80 || (evento == 0x90 && velocidad == 0)) {
          // NOTE_ON con velocidad 0 es el NOTE_OFF que usan casi todos los
          // secuenciadores, porque permite aprovechar el running status.
          final pila = abiertas[clave];
          if (pila != null && pila.isNotEmpty) {
            final (inicio, vel) = pila.removeAt(0);
            salida.add(_NotaEnTicks(altura, inicio, tick - inicio, vel, pista, canal));
          }
        }
      }
    }
    nombresPistas.add(nombre);
    // Un NOTE_ON sin su NOTE_OFF no produce nota. Se cuenta para que un
    // archivo mal cerrado se note en vez de perder notas en silencio.
    _sinCerrar += abiertas.values.fold(0, (n, pila) => n + pila.length);
  }

  int _sinCerrar = 0;

  /// Convierte ticks a milisegundos acumulando tramo a tramo entre cambios de
  /// tempo. Multiplicar por un solo BPM daría mal cualquier archivo con
  /// rubato o cambios de sección.
  int _aMilisegundos(int tick, List<(int, int)> tempos, int division) {
    var microsegundos = tempos.first.$2;
    var previo = 0;
    var acumulado = 0.0;
    for (final (tickCambio, nuevo) in tempos) {
      if (tickCambio >= tick) break;
      acumulado += (tickCambio - previo) * microsegundos / division;
      previo = tickCambio;
      microsegundos = nuevo;
    }
    acumulado += (tick - previo) * microsegundos / division;
    return (acumulado / 1000).round();
  }
}

class _NotaEnTicks {
  _NotaEnTicks(this.altura, this.inicio, this.duracion, this.velocidad,
      this.pista, this.canal);
  final int altura, inicio, duracion, velocidad, pista, canal;
}
