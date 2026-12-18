/// Hito H2: qué sacó el lector del archivo.
///
/// Antes de dibujar notas cayendo hay que ver que lo leído coincide con lo que
/// dice el análisis de referencia.
library;

import 'package:flutter/material.dart';

import 'dominio/cancion.dart';
import 'dominio/nota.dart';

class PantallaCancion extends StatelessWidget {
  const PantallaCancion({super.key, required this.cancion});

  final Cancion cancion;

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
    final grupos = cancion.agrupar();
    final acordes = grupos.where((g) => g.esAcorde).length;
    final bpm = 60000000 / cancion.tempos.first.$2;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Resumen(filas: {
          'Notas': '${cancion.notas.length}',
          'Descartadas': '${cancion.notasDescartadas}',
          'Grupos': '${grupos.length}',
          'Acordes': '$acordes (${(acordes / grupos.length * 100).round()} %)',
          'Duración': '${(cancion.duracionMs / 1000).toStringAsFixed(1)} s',
          'Ámbito': '${_nombreDe(cancion.alturaMinima)} a '
              '${_nombreDe(cancion.alturaMaxima)} (${cancion.ambito} semitonos)',
          'Tempo': '${bpm.round()} BPM',
          'División': '${cancion.pulsosPorNegra} PPQ',
          'Pistas': cancion.nombresPistas.join(', '),
        }),
        const SizedBox(height: 24),
        Text('Primeros 60 grupos',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...grupos.take(60).map((g) => _FilaGrupo(grupo: g)),
      ],
    );
  }
}

class _Resumen extends StatelessWidget {
  const _Resumen({required this.filas});
  final Map<String, String> filas;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Table(
            columnWidths: const {0: IntrinsicColumnWidth()},
            children: [
              for (final e in filas.entries)
                TableRow(children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 24, bottom: 6),
                    child: Text(e.key,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(e.value,
                        style: const TextStyle(fontFeatures: [
                          FontFeature.tabularFigures(),
                        ])),
                  ),
                ]),
            ],
          ),
        ),
      );
}

class _FilaGrupo extends StatelessWidget {
  const _FilaGrupo({required this.grupo});
  final GrupoSimultaneo grupo;

  @override
  Widget build(BuildContext context) {
    final segundos = (grupo.inicioMs / 1000).toStringAsFixed(2);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Text('$segundos s',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.outline,
                  fontFeatures: const [FontFeature.tabularFigures()],
                )),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children:
                  grupo.notas.map((n) => _Tecla(nota: n)).toList(growable: false),
            ),
          ),
        ],
      ),
    );
  }
}

/// El color codifica la mano: es la única forma de ver de un vistazo si el
/// reparto por pista funcionó en la zona donde los ámbitos se solapan.
class _Tecla extends StatelessWidget {
  const _Tecla({required this.nota});
  final Nota nota;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final derecha = nota.mano == Mano.derecha;
    final fondo = derecha ? esquema.primaryContainer : esquema.tertiaryContainer;
    final tinta =
        derecha ? esquema.onPrimaryContainer : esquema.onTertiaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(nota.nombre,
          style: TextStyle(
            color: tinta,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
    );
  }
}
