/// El catálogo se descubre del paquete: añadir una canción es dejar el archivo
/// en su carpeta. Estas pruebas fijan ese contrato.
@Tags(['pieza-local'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/dominio/biblioteca.dart';
import 'package:app/midi/lector_smf.dart';

/// Paquete de mentira con los archivos que se le indiquen.
///
/// `AssetManifest.loadFromAssetBundle` lee la clave `AssetManifest.bin`, en
/// formato binario estándar de mensajes de Flutter.
class PaqueteFalso extends CachingAssetBundle {
  PaqueteFalso(this.archivos);

  /// Clave de recurso a contenido.
  final Map<String, Uint8List> archivos;

  @override
  Future<ByteData> load(String clave) async {
    if (clave == 'AssetManifest.bin') {
      final manifiesto = <String, Object>{
        for (final k in archivos.keys) k: <Object>[],
      };
      return const StandardMessageCodec().encodeMessage(manifiesto)!;
    }
    final datos = archivos[clave];
    if (datos == null) throw FlutterError('sin recurso $clave');
    return ByteData.view(datos.buffer);
  }

  @override
  Future<String> loadString(String clave, {bool cache = true}) async =>
      utf8.decode((await load(clave)).buffer.asUint8List());
}

Uint8List _midiDePrueba() =>
    File('assets/canciones/saint-seiya-ost-elysium.mid').readAsBytesSync();

void main() {
  group('títulos a partir del nombre', () {
    test('separa guiones y pone mayúscula inicial', () {
      expect(tituloDesdeNombre('assets/canciones/saint-seiya-ost-elysium.mid'),
          'Saint Seiya Ost Elysium');
    });

    test('acepta guion bajo y la extensión larga', () {
      expect(tituloDesdeNombre('para_elisa.midi'), 'Para Elisa');
    });

    test('no se atraganta con un nombre ya limpio', () {
      expect(tituloDesdeNombre('Nocturno.mid'), 'Nocturno');
    });

    test('tolera espacios de más', () {
      expect(tituloDesdeNombre('dos--guiones__seguidos.mid'),
          'Dos Guiones Seguidos');
    });
  });

  group('catálogo del paquete', () {
    test('lista solo los MIDI de la carpeta de canciones', () async {
      final paquete = PaqueteFalso({
        'assets/canciones/una.mid': _midiDePrueba(),
        'assets/canciones/otra.midi': _midiDePrueba(),
        'assets/canciones/leeme.txt': Uint8List(4),
        'assets/otra-carpeta/intrusa.mid': _midiDePrueba(),
        'AssetManifest.bin': Uint8List(0),
      });
      final catalogo = await Biblioteca.delPaquete(paquete).catalogo();

      expect(catalogo.map((e) => e.titulo), ['Otra', 'Una']);
      expect(catalogo.every((e) => e.origen == OrigenCancion.paquete), isTrue);
    });

    test('un paquete sin canciones da un catálogo vacío', () async {
      final catalogo = await Biblioteca.delPaquete(
        PaqueteFalso({'AssetManifest.bin': Uint8List(0)}),
      ).catalogo();
      expect(catalogo, isEmpty);
    });

    test('añadir un archivo lo hace aparecer sin tocar código', () async {
      // Cada paquete es una compilación: añadir una canción al proyecto pasa
      // por recompilar, y el manifiesto se genera entonces.
      final antes = await Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/una.mid': _midiDePrueba(),
      })).catalogo();

      final despues = await Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/una.mid': _midiDePrueba(),
        'assets/canciones/dos.mid': _midiDePrueba(),
      })).catalogo();

      expect(antes.map((e) => e.titulo), ['Una']);
      expect(despues.map((e) => e.titulo), ['Dos', 'Una'],
          reason: 'la nueva aparece sola, ordenada por clave');
    });
  });

  group('cargar una canción', () {
    test('lee, analiza y reparte manos', () async {
      final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/elysium.mid': _midiDePrueba(),
      }));
      final catalogo = await biblioteca.catalogo();
      final cancion = await biblioteca.cargar(catalogo.single);

      expect(cancion.notas.length, 534);
      expect(cancion.agrupar().length, 193);
      expect(cancion.notas.every((n) => n.mano != null), isTrue,
          reason: 'la biblioteca entrega la canción con manos repartidas');
    });

    test('la segunda carga no vuelve a analizar', () async {
      final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/elysium.mid': _midiDePrueba(),
      }));
      final entrada = (await biblioteca.catalogo()).single;
      final primera = await biblioteca.cargar(entrada);
      final segunda = await biblioteca.cargar(entrada);
      expect(identical(primera, segunda), isTrue);
    });

    test('una entrada que no está en el catálogo se rechaza', () async {
      final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/elysium.mid': _midiDePrueba(),
      }));
      expect(
        () => biblioteca.cargar(const EntradaCatalogo(
          id: 'assets/canciones/fantasma.mid',
          titulo: 'Fantasma',
          origen: OrigenCancion.paquete,
        )),
        throwsA(isA<ErrorMidi>()),
      );
    });

    test('un archivo corrupto no tumba el catálogo', () async {
      final biblioteca = Biblioteca.delPaquete(PaqueteFalso({
        'assets/canciones/buena.mid': _midiDePrueba(),
        'assets/canciones/rota.mid': Uint8List.fromList(List.filled(40, 0x41)),
      }));
      final catalogo = await biblioteca.catalogo();
      expect(catalogo.length, 2, reason: 'ambas se listan');

      final rota = catalogo.firstWhere((e) => e.titulo == 'Rota');
      expect(() => biblioteca.cargar(rota), throwsA(isA<ErrorMidi>()));

      final buena = catalogo.firstWhere((e) => e.titulo == 'Buena');
      expect((await biblioteca.cargar(buena)).notas.length, 534,
          reason: 'la canción sana sigue funcionando');
    });
  });

  group('el paquete real', () {
    testWidgets('lista lo que hay en assets/canciones, sea lo que sea',
        (tester) async {
      // No fija cuántas ni cuáles: eso cambia cada vez que alguien añade una
      // canción, y añadirlas es el objetivo. Fija que se encuentran y se leen.
      final catalogo = await Biblioteca.delPaquete().catalogo();
      expect(catalogo, isNotEmpty,
          reason: 'la carpeta declarada en pubspec debe traer algo');
      for (final entrada in catalogo) {
        expect(entrada.id, startsWith(carpetaDeCanciones));
        expect(entrada.titulo, isNotEmpty);
      }
    });

    testWidgets('todas las canciones del paquete se analizan sin error',
        (tester) async {
      final biblioteca = Biblioteca.delPaquete();
      for (final entrada in await biblioteca.catalogo()) {
        final cancion = await biblioteca.cargar(entrada);
        expect(cancion.notas, isNotEmpty, reason: '${entrada.titulo} sin notas');
        expect(cancion.agrupar(), isNotEmpty);
        expect(cancion.notas.every((n) => n.mano != null), isTrue);
      }
    });
  });

  group('identidad de las entradas', () {
    test('dos entradas con el mismo id y origen son la misma', () {
      const a = EntradaCatalogo(
          id: 'x.mid', titulo: 'X', origen: OrigenCancion.paquete);
      const b = EntradaCatalogo(
          id: 'x.mid', titulo: 'Otro título', origen: OrigenCancion.paquete);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('el mismo nombre desde otro origen no lo es', () {
      const a = EntradaCatalogo(
          id: 'x.mid', titulo: 'X', origen: OrigenCancion.paquete);
      const b = EntradaCatalogo(
          id: 'x.mid', titulo: 'X', origen: OrigenCancion.archivo);
      expect(a, isNot(b));
    });
  });
}
