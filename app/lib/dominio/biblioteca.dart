/// Catálogo de canciones disponibles.
///
/// La lista no está escrita en ningún sitio: se descubre del manifiesto de
/// recursos en tiempo de ejecución. Añadir una canción es dejar el `.mid` en
/// `assets/canciones/`, sin tocar código.
library;


import 'package:flutter/services.dart';

import '../midi/lector_smf.dart';
import 'cancion.dart';

/// De dónde salió la canción. La distinción importa para el usuario: una del
/// paquete siempre está, una suya puede haberse movido o borrado.
enum OrigenCancion { paquete, archivo }

class EntradaCatalogo {
  const EntradaCatalogo({
    required this.id,
    required this.titulo,
    required this.origen,
  });

  /// Clave del recurso o ruta del archivo, según el origen.
  final String id;
  final String titulo;
  final OrigenCancion origen;

  @override
  bool operator ==(Object other) =>
      other is EntradaCatalogo && other.id == id && other.origen == origen;

  @override
  int get hashCode => Object.hash(id, origen);

  @override
  String toString() => '$titulo (${origen.name})';
}

/// De dónde salen las canciones. Hoy solo hay una fuente; el día que se
/// importen archivos del usuario, se añade otra sin tocar el resto.
abstract class FuenteDeCanciones {
  Future<List<EntradaCatalogo>> listar();
  Future<Uint8List> bytesDe(EntradaCatalogo entrada);
}

/// Prefijo bajo el que viajan las canciones dentro del paquete.
const carpetaDeCanciones = 'assets/canciones/';

/// Extensiones que se reconocen como MIDI.
const extensionesMidi = {'.mid', '.midi'};

/// Convierte el nombre de archivo en un título legible.
///
/// `saint-seiya-ost-elysium.mid` produce `Saint Seiya Ost Elysium`. No
/// pretende adivinar la puntuación del original: es un nombre provisional
/// hasta que el archivo traiga un metaevento de título.
String tituloDesdeNombre(String ruta) {
  var nombre = ruta.split('/').last;
  for (final ext in extensionesMidi) {
    if (nombre.toLowerCase().endsWith(ext)) {
      nombre = nombre.substring(0, nombre.length - ext.length);
      break;
    }
  }
  final palabras = nombre
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => p[0].toUpperCase() + p.substring(1));
  return palabras.isEmpty ? nombre : palabras.join(' ');
}

class FuenteDelPaquete implements FuenteDeCanciones {
  FuenteDelPaquete([AssetBundle? paquete]) : _paquete = paquete ?? rootBundle;

  final AssetBundle _paquete;

  @override
  Future<List<EntradaCatalogo>> listar() async {
    final manifiesto = await AssetManifest.loadFromAssetBundle(_paquete);
    final claves = manifiesto
        .listAssets()
        .where((c) => c.startsWith(carpetaDeCanciones))
        .where((c) => extensionesMidi.any((e) => c.toLowerCase().endsWith(e)))
        .toList()
      ..sort();
    return [
      for (final clave in claves)
        EntradaCatalogo(
          id: clave,
          titulo: tituloDesdeNombre(clave),
          origen: OrigenCancion.paquete,
        ),
    ];
  }

  @override
  Future<Uint8List> bytesDe(EntradaCatalogo entrada) async {
    final datos = await _paquete.load(entrada.id);
    return datos.buffer.asUint8List();
  }
}

class Biblioteca {
  Biblioteca(this.fuentes);

  /// Con la fuente del paquete, que es la única que hay hoy.
  Biblioteca.delPaquete([AssetBundle? paquete])
      : fuentes = [FuenteDelPaquete(paquete)];

  final List<FuenteDeCanciones> fuentes;

  final Map<EntradaCatalogo, Cancion> _cache = {};

  Future<List<EntradaCatalogo>> catalogo() async {
    final todas = <EntradaCatalogo>[];
    for (final fuente in fuentes) {
      todas.addAll(await fuente.listar());
    }
    return todas;
  }

  /// Lee y analiza la canción. El resultado se guarda: volver a una canción ya
  /// abierta no vuelve a analizar el archivo.
  Future<Cancion> cargar(EntradaCatalogo entrada) async {
    final guardada = _cache[entrada];
    if (guardada != null) return guardada;

    for (final fuente in fuentes) {
      final lista = await fuente.listar();
      if (!lista.contains(entrada)) continue;
      final bytes = await fuente.bytesDe(entrada);
      final cancion = LectorSmf(bytes).leer().conManos();
      _cache[entrada] = cancion;
      return cancion;
    }
    throw ErrorMidi('la canción ${entrada.titulo} no está en el catálogo');
  }
}
