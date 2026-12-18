/// Hito H3: enumerar dispositivos MIDI y ver los NOTE_ON en vivo.
library;

import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';

import 'dominio/nota.dart';
import 'midi/entrada.dart';

class PantallaMidi extends StatefulWidget {
  const PantallaMidi({super.key});

  @override
  State<PantallaMidi> createState() => _PantallaMidiState();
}

class _PantallaMidiState extends State<PantallaMidi> {
  final _entrada = EntradaMidi();
  List<MidiDevice> _dispositivos = const [];
  final _recibidas = <Pulsacion>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _buscar();
    _entrada.cambiosDeConfiguracion?.listen((_) => _buscar());
    _entrada.pulsaciones.listen((p) {
      if (!mounted) return;
      setState(() {
        _recibidas.insert(0, p);
        if (_recibidas.length > 40) _recibidas.removeLast();
      });
    });
  }

  Future<void> _buscar() async {
    try {
      final lista = await _entrada.dispositivos();
      if (!mounted) return;
      setState(() => _dispositivos = lista);
      // Con un solo instrumento enchufado, elegirlo a mano no aporta nada.
      await _entrada.conectarAlPrimero();
      if (mounted) setState(() {});
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    // La entrada es compartida entre pantallas: liberarla aquí dejaría a la
    // de práctica sin instrumento al cambiar de pestaña.
    super.dispose();
  }

  static String _nombreDe(int altura) => Nota(
        altura: altura,
        inicioMs: 0,
        duracionMs: 1,
        velocidad: 1,
        pista: 0,
        canal: 0,
      ).nombre;

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _buscar,
        tooltip: 'Volver a buscar',
        child: const Icon(Icons.refresh),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(error),
              ),
            ),
          Text('Dispositivos (${_dispositivos.length})',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_dispositivos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Ninguno. Conecta el piano y vuelve a buscar.'),
            ),
          for (final d in _dispositivos)
            Card(
              child: ListTile(
                title: Text(d.name),
                subtitle: Text('${d.type.name} · id ${d.id} · '
                    '${d.inputPorts.length} entradas, '
                    '${d.outputPorts.length} salidas'),
                trailing: FilledButton(
                  onPressed: () => _entrada.conectar(d).then((_) {
                    if (mounted) setState(() {});
                  }),
                  child: Text(
                      _entrada.conectado?.id == d.id ? 'Conectado' : 'Conectar'),
                ),
              ),
            ),
          const SizedBox(height: 24),
          Text('Sonando ahora', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: _entrada.sonando.isEmpty
                ? [const Text('nada')]
                : (_entrada.sonando.toList()..sort())
                    .map((a) => Chip(label: Text(_nombreDe(a))))
                    .toList(),
          ),
          const SizedBox(height: 24),
          Text('Últimos mensajes',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final p in _recibidas)
            Text(
              '${p.presionada ? "▼" : "▲"}  ${_nombreDe(p.altura)}'
              '  (${p.altura})  vel ${p.velocidad}  canal ${p.canal + 1}',
              style: TextStyle(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: p.presionada
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
            ),
        ],
      ),
    );
  }
}
