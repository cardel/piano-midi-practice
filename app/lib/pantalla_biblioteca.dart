/// Elegir qué canción se practica.
library;

import 'package:flutter/material.dart';

import 'dominio/biblioteca.dart';
import 'dominio/cancion.dart';
import 'ui/paleta.dart';

class PantallaBiblioteca extends StatefulWidget {
  const PantallaBiblioteca({
    super.key,
    required this.biblioteca,
    required this.seleccionada,
    required this.onElegir,
  });

  final Biblioteca biblioteca;
  final EntradaCatalogo? seleccionada;
  final ValueChanged<EntradaCatalogo> onElegir;

  @override
  State<PantallaBiblioteca> createState() => _PantallaBibliotecaState();
}

class _PantallaBibliotecaState extends State<PantallaBiblioteca> {
  List<EntradaCatalogo>? _catalogo;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final lista = await widget.biblioteca.catalogo();
      if (mounted) setState(() => _catalogo = lista);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) return Center(child: Text(error));
    final catalogo = _catalogo;
    if (catalogo == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (catalogo.isEmpty) return const _Vacia();

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: catalogo.length + 1,
      itemBuilder: (context, i) {
        if (i == catalogo.length) return const _ComoAnadir();
        final entrada = catalogo[i];
        return _Ficha(
          entrada: entrada,
          biblioteca: widget.biblioteca,
          elegida: entrada == widget.seleccionada,
          onElegir: () => widget.onElegir(entrada),
        );
      },
    );
  }
}

class _Ficha extends StatelessWidget {
  const _Ficha({
    required this.entrada,
    required this.biblioteca,
    required this.elegida,
    required this.onElegir,
  });

  final EntradaCatalogo entrada;
  final Biblioteca biblioteca;
  final bool elegida;
  final VoidCallback onElegir;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: elegida ? esquema.primaryContainer : null,
      child: ListTile(
        onTap: onElegir,
        leading: Icon(
          elegida ? Icons.play_circle_fill : Icons.music_note,
          color: elegida ? esquema.onPrimaryContainer : null,
        ),
        title: Text(entrada.titulo),
        subtitle: FutureBuilder<Cancion>(
          future: biblioteca.cargar(entrada),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('no se pudo leer: ${snapshot.error}',
                  style: const TextStyle(color: Paleta.fallo));
            }
            final cancion = snapshot.data;
            if (cancion == null) return const Text('leyendo…');
            final grupos = cancion.agrupar();
            final acordes = grupos.where((g) => g.esAcorde).length;
            return Text(
              '${(cancion.duracionMs / 1000 / 60).floor()}:'
              '${((cancion.duracionMs / 1000) % 60).round().toString().padLeft(2, '0')}'
              ' · ${cancion.notas.length} notas'
              ' · ${grupos.length} grupos'
              ' · ${(acordes / grupos.length * 100).round()} % acordes'
              ' · ${cancion.ambito} semitonos',
            );
          },
        ),
        trailing: elegida ? const Text('en práctica') : null,
      ),
    );
  }
}

class _ComoAnadir extends StatelessWidget {
  const _ComoAnadir();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Text(
          'Para añadir una canción, deja su archivo .mid en '
          '$carpetaDeCanciones y vuelve a compilar. La lista se lee del '
          'paquete, así que no hay que registrarla en ningún sitio.',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      );
}

class _Vacia extends StatelessWidget {
  const _Vacia();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No hay canciones en $carpetaDeCanciones.',
            textAlign: TextAlign.center,
          ),
        ),
      );
}
