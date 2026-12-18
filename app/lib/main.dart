import 'package:flutter/material.dart';

import 'dominio/biblioteca.dart';
import 'dominio/cancion.dart';
import 'midi/entrada.dart';
import 'pantalla_biblioteca.dart';
import 'pantalla_cancion.dart';
import 'pantalla_midi.dart';
import 'pantalla_practica.dart';

void main() => runApp(const AplicacionPiano());

class AplicacionPiano extends StatelessWidget {
  const AplicacionPiano({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Piano MIDI Practice',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF3B5BA5),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const Inicio(),
      );
}

/// Sostiene qué canción está en práctica y reparte las cuatro pantallas.
///
/// La canción vive aquí y no en cada pantalla: elegir otra en la biblioteca
/// tiene que cambiar lo que se practica y lo que se diagnostica a la vez.
class Inicio extends StatefulWidget {
  const Inicio({super.key, this.biblioteca});

  /// Se inyecta en las pruebas; en la aplicación se construye la del paquete.
  final Biblioteca? biblioteca;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  late final Biblioteca _biblioteca =
      widget.biblioteca ?? Biblioteca.delPaquete();

  EntradaCatalogo? _elegida;
  Cancion? _cancion;
  String? _error;

  @override
  void initState() {
    super.initState();
    _abrirLaPrimera();
    // El instrumento se busca al arrancar. Si no hay ninguno, no pasa nada:
    // la pestaña de MIDI permite reintentar.
    EntradaMidi().conectarAlPrimero();
  }

  /// Al arrancar se abre la primera del catálogo, para no dejar la aplicación
  /// mirando una lista vacía cuando solo hay una canción.
  Future<void> _abrirLaPrimera() async {
    try {
      final catalogo = await _biblioteca.catalogo();
      if (catalogo.isEmpty) {
        if (mounted) setState(() => _error = 'No hay canciones en el paquete.');
        return;
      }
      await _elegir(catalogo.first);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _elegir(EntradaCatalogo entrada) async {
    try {
      final cancion = await _biblioteca.cargar(entrada);
      if (!mounted) return;
      setState(() {
        _elegida = entrada;
        _cancion = cancion;
        _error = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final cancion = _cancion;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_elegida?.titulo ?? 'Piano MIDI Practice'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.waterfall_chart), text: 'Practicar'),
            Tab(icon: Icon(Icons.library_music), text: 'Biblioteca'),
            Tab(icon: Icon(Icons.music_note), text: 'Canción'),
            Tab(icon: Icon(Icons.piano), text: 'Entrada MIDI'),
          ]),
        ),
        body: TabBarView(
          children: [
            if (error != null)
              Center(child: Text(error))
            else if (cancion == null)
              const Center(child: CircularProgressIndicator())
            else
              // La clave fuerza un motor nuevo al cambiar de canción: sin
              // ella, la pantalla conservaría el progreso de la anterior.
              PantallaPractica(cancion: cancion, key: ValueKey(_elegida)),
            PantallaBiblioteca(
              biblioteca: _biblioteca,
              seleccionada: _elegida,
              onElegir: _elegir,
            ),
            if (cancion == null)
              const Center(child: CircularProgressIndicator())
            else
              PantallaCancion(cancion: cancion),
            const PantallaMidi(),
          ],
        ),
      ),
    );
  }
}
