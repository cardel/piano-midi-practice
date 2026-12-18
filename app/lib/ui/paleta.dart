/// Colores de la vista de práctica.
///
/// El diseño es propio. La convención de notas que caen hacia un teclado viene
/// del género —Synthesia, Guitar Hero y compañía— y no de ninguna aplicación
/// concreta; no se reproduce material de terceros.
library;

import 'package:flutter/material.dart';

class Paleta {
  const Paleta._();

  static const fondoAlto = Color(0xFF0B1020);
  static const fondoBajo = Color(0xFF141B33);

  /// Mano derecha: azul frío. Mano izquierda: magenta. Se eligieron por
  /// contraste de tono, no de brillo, para que se distingan en escala de
  /// grises y con daltonismo rojo-verde.
  static const derecha = Color(0xFF3DA5F5);
  static const derechaClara = Color(0xFF8ED0FF);
  static const izquierda = Color(0xFFD05BC4);
  static const izquierdaClara = Color(0xFFF3A0E8);

  static const acierto = Color(0xFF4ADE80);
  static const fallo = Color(0xFFF87171);

  /// Tecla pulsada que sostiene una nota de un grupo anterior: correcta, pero
  /// no es lo que toca ahora.
  static const sostenida = Color(0xFF94A3B8);

  static const blancaArriba = Color(0xFFF7F7FA);
  static const blancaAbajo = Color(0xFFD8D9E0);
  static const negraArriba = Color(0xFF23283A);
  static const negraAbajo = Color(0xFF0D1020);

  static const lineaAtaque = Color(0xFF7DD3FC);
  static const rejilla = Color(0x141FFFFF);
}
