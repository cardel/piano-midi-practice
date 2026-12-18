/// Notas que caen hacia el teclado.
library;

import 'package:flutter/material.dart';

import '../dominio/cancion.dart';
import '../dominio/nota.dart';
import 'geometria_teclado.dart';
import 'paleta.dart';

/// Cuánta música se ve por encima de la línea de ataque.
///
/// Tres segundos dan tiempo a leer el acorde que viene sin que la pantalla se
/// llene de notas ilegibles. A media velocidad se ven seis segundos de
/// partitura en el mismo espacio, que es parte de lo que hace más fácil
/// practicar despacio.
const ventanaVisibleMs = 3000;

class VistaCascada extends StatelessWidget {
  const VistaCascada({
    super.key,
    required this.cancion,
    required this.ahoraMs,
    required this.esperadas,
    required this.sonando,
    this.toleradas = const {},
    this.acertadas = const {},
    this.alturaTeclado = 128,
    this.tecladoCompleto = true,
  });

  final Cancion cancion;

  /// Posición del cabezal en tiempo musical.
  final int ahoraMs;

  /// Alturas que el motor espera ahora mismo.
  final Set<int> esperadas;

  /// Alturas que el instrumento tiene pulsadas.
  final Set<int> sonando;

  /// Alturas que pueden sonar sin ser error: notas largas que vienen de
  /// grupos anteriores. Se pintan en neutro, ni acierto ni fallo.
  final Set<int> toleradas;

  /// Alturas del grupo actual que el motor ya recibió por ataque. Solo estas
  /// se pintan como acierto; una esperada bajada sin ataque se ve sostenida.
  final Set<int> acertadas;

  final double alturaTeclado;

  /// Dibuja las 88 teclas del piano en vez de solo el ámbito de la pieza.
  final bool tecladoCompleto;

  @override
  Widget build(BuildContext context) => ClipRect(
        // Sin recorte, las notas que aún no entran tapan los controles.
        child: CustomPaint(
          painter: _PintorCascada(
            cancion: cancion,
            ahoraMs: ahoraMs,
            esperadas: esperadas,
            sonando: sonando,
            toleradas: toleradas,
            acertadas: acertadas,
            alturaTeclado: alturaTeclado,
            tecladoCompleto: tecladoCompleto,
          ),
          size: Size.infinite,
        ),
      );
}

class _PintorCascada extends CustomPainter {
  _PintorCascada({
    required this.cancion,
    required this.ahoraMs,
    required this.esperadas,
    required this.sonando,
    required this.toleradas,
    required this.acertadas,
    required this.alturaTeclado,
    required this.tecladoCompleto,
  });

  final Cancion cancion;
  final int ahoraMs;
  final Set<int> esperadas;
  final Set<int> sonando;
  final Set<int> toleradas;
  final Set<int> acertadas;
  final double alturaTeclado;
  final bool tecladoCompleto;

  @override
  void paint(Canvas lienzo, Size medida) {
    final geo = tecladoCompleto
        ? GeometriaTeclado.completo(ancho: medida.width)
        : GeometriaTeclado(
            alturaMinima: cancion.alturaMinima,
            alturaMaxima: cancion.alturaMaxima,
            ancho: medida.width,
          );
    final lineaY = medida.height - alturaTeclado;

    _pintarFondo(lienzo, medida, geo, lineaY);
    _pintarNotas(lienzo, geo, lineaY);
    _pintarLineaDeAtaque(lienzo, medida, lineaY);
    _pintarTeclado(lienzo, geo, lineaY, medida);
  }

  void _pintarFondo(
      Canvas lienzo, Size medida, GeometriaTeclado geo, double lineaY) {
    lienzo.drawRect(
      Offset.zero & medida,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Paleta.fondoAlto, Paleta.fondoBajo],
        ).createShader(Offset.zero & medida),
    );

    // Guías verticales en las fronteras de las blancas: dan sensación de
    // carril y ayudan a seguir con la vista qué nota cae sobre qué tecla.
    final trazo = Paint()
      ..color = Paleta.rejilla
      ..strokeWidth = 1;
    for (final altura in geo.alturasBlancas) {
      final x = geo.izquierdaDe(altura);
      lienzo.drawLine(Offset(x, 0), Offset(x, lineaY), trazo);
    }
  }

  void _pintarNotas(Canvas lienzo, GeometriaTeclado geo, double lineaY) {
    final pixelesPorMs = lineaY / ventanaVisibleMs;
    final desde = ahoraMs - 600; // deja ver un instante lo ya tocado
    final hasta = ahoraMs + ventanaVisibleMs;

    for (final nota in cancion.notas) {
      if (nota.finMs < desde || nota.inicioMs > hasta) continue;

      final abajo = lineaY - (nota.inicioMs - ahoraMs) * pixelesPorMs;
      final alto = (nota.duracionMs * pixelesPorMs).clamp(6.0, double.infinity);
      final arriba = abajo - alto;
      if (abajo < 0) continue;

      final izquierda = geo.izquierdaDe(nota.altura);
      final ancho = geo.anchoDe(nota.altura);
      final margen = ancho * 0.08;
      final caja = Rect.fromLTRB(
        izquierda + margen,
        arriba,
        izquierda + ancho - margen,
        abajo.clamp(double.negativeInfinity, lineaY),
      );
      if (caja.height <= 0) continue;

      final derecha = nota.mano == Mano.derecha;
      final base = derecha ? Paleta.derecha : Paleta.izquierda;
      final clara = derecha ? Paleta.derechaClara : Paleta.izquierdaClara;
      final esperada = esperadas.contains(nota.altura);
      final acertada = esperada &&
          sonando.contains(nota.altura) &&
          acertadas.contains(nota.altura);

      final forma = RRect.fromRectAndRadius(caja, const Radius.circular(5));

      if (esperada) {
        // Halo bajo la nota que toca ahora: es la única señal que el ojo pilla
        // sin dejar de mirar el teclado.
        lienzo.drawRRect(
          RRect.fromRectAndRadius(caja.inflate(4), const Radius.circular(7)),
          Paint()
            ..color = (acertada ? Paleta.acierto : clara).withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
      }

      lienzo.drawRRect(
        forma,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: acertada
                ? [Paleta.acierto, Paleta.acierto.withValues(alpha: 0.75)]
                : [clara, base],
          ).createShader(caja),
      );
      lienzo.drawRRect(
        forma,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: esperada ? 0.55 : 0.18),
      );
    }
  }

  void _pintarLineaDeAtaque(Canvas lienzo, Size medida, double lineaY) {
    lienzo.drawLine(
      Offset(0, lineaY),
      Offset(medida.width, lineaY),
      Paint()
        ..color = Paleta.lineaAtaque.withValues(alpha: 0.9)
        ..strokeWidth = 2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  void _pintarTeclado(
      Canvas lienzo, GeometriaTeclado geo, double lineaY, Size medida) {
    final altoNegra = alturaTeclado * 0.62;

    for (final altura in geo.alturasBlancas) {
      final caja = Rect.fromLTWH(
        geo.izquierdaDe(altura),
        lineaY,
        geo.anchoBlanca,
        alturaTeclado,
      );
      _pintarTecla(lienzo, caja, altura,
          arriba: Paleta.blancaArriba, abajo: Paleta.blancaAbajo, radio: 4);
    }

    // Las negras van después para quedar por encima de las blancas.
    for (final altura in geo.alturasNegras) {
      final caja = Rect.fromLTWH(
        geo.izquierdaDe(altura),
        lineaY,
        geo.anchoNegra,
        altoNegra,
      );
      _pintarTecla(lienzo, caja, altura,
          arriba: Paleta.negraArriba, abajo: Paleta.negraAbajo, radio: 3);
    }
  }

  void _pintarTecla(Canvas lienzo, Rect caja, int altura,
      {required Color arriba, required Color abajo, required double radio}) {
    final esperada = esperadas.contains(altura);

    var colorArriba = arriba;
    var colorAbajo = abajo;
    final estado = estadoDeTecla(
      altura: altura,
      esperadas: esperadas,
      sonando: sonando,
      toleradas: toleradas,
      acertadas: acertadas,
    );
    if (estado == EstadoTecla.acertada) {
      colorArriba = Paleta.acierto;
      colorAbajo = Paleta.acierto.withValues(alpha: 0.8);
    } else if (estado == EstadoTecla.sostenida) {
      colorArriba = Paleta.sostenida;
      colorAbajo = Paleta.sostenida.withValues(alpha: 0.8);
    } else if (estado == EstadoTecla.fallo) {
      colorArriba = Paleta.fallo;
      colorAbajo = Paleta.fallo.withValues(alpha: 0.8);
    } else if (esperada) {
      colorArriba = Color.lerp(arriba, Paleta.lineaAtaque, 0.45)!;
      colorAbajo = Color.lerp(abajo, Paleta.lineaAtaque, 0.30)!;
    }

    final forma = RRect.fromRectAndCorners(
      caja.deflate(0.5),
      bottomLeft: Radius.circular(radio),
      bottomRight: Radius.circular(radio),
    );
    lienzo.drawRRect(
      forma,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colorArriba, colorAbajo],
        ).createShader(caja),
    );
    lienzo.drawRRect(
      forma,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_PintorCascada anterior) =>
      anterior.ahoraMs != ahoraMs ||
      anterior.esperadas != esperadas ||
      anterior.sonando != sonando ||
      anterior.toleradas != toleradas ||
      anterior.acertadas != acertadas ||
      anterior.cancion != cancion ||
      anterior.tecladoCompleto != tecladoCompleto;
}

/// Cómo se ve una tecla.
enum EstadoTecla { reposo, esperada, acertada, sostenida, fallo }

/// Decide el estado de una tecla. El acierto sale de [acertadas], el estado
/// del motor (ataques recibidos por el grupo actual), nunca de [sonando]: una
/// esperada que sigue bajada sin ataque nuevo es [EstadoTecla.sostenida], el
/// gris neutro de la paleta que ya usan las notas largas toleradas, y no verde.
EstadoTecla estadoDeTecla({
  required int altura,
  required Set<int> esperadas,
  required Set<int> sonando,
  required Set<int> toleradas,
  required Set<int> acertadas,
}) {
  final esperada = esperadas.contains(altura);
  final pulsada = sonando.contains(altura);
  if (pulsada && esperada && acertadas.contains(altura)) {
    return EstadoTecla.acertada;
  }
  if (pulsada && (esperada || toleradas.contains(altura))) {
    return EstadoTecla.sostenida;
  }
  if (pulsada) return EstadoTecla.fallo;
  return esperada ? EstadoTecla.esperada : EstadoTecla.reposo;
}
