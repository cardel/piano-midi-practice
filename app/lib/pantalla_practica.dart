/// Hito H5: las notas caen hacia el teclado en sincronía con el reloj.
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'dominio/cancion.dart';
import 'midi/entrada.dart';
import 'sesion/motor.dart';
import 'ui/paleta.dart';
import 'ui/vista_cascada.dart';

class PantallaPractica extends StatefulWidget {
  const PantallaPractica({super.key, required this.cancion});

  final Cancion cancion;

  @override
  State<PantallaPractica> createState() => _PantallaPracticaState();
}

class _PantallaPracticaState extends State<PantallaPractica>
    with SingleTickerProviderStateMixin {
  late final Ticker _reloj;
  final _entrada = EntradaMidi();

  late final MotorPractica _motor = MotorPractica(widget.cancion);

  Duration _ultimoTick = Duration.zero;
  bool _enMarcha = false;

  /// Reproduce la pista sola, sin instrumento, para ver el movimiento.
  bool _demostracion = true;

  /// Lo que la demostración tiene pulsado. Se lleva aparte de lo que pulsa el
  /// instrumento para que una cosa no tape a la otra en pantalla.
  Set<int> _demoSonando = const {};

  @override
  void initState() {
    super.initState();
    _reloj = createTicker(_alTick);
    _entrada.pulsaciones.listen((pulsacion) {
      if (!mounted) return;
      setState(() {
        // En cuanto alguien toca de verdad, la demostración se aparta: dos
        // pianistas a la vez sobre el mismo ejercicio no tiene sentido.
        if (_demostracion && pulsacion.presionada) {
          _soltarDemo();
          _demostracion = false;
        }
        _motor.alTocar(pulsacion.altura, abajo: pulsacion.presionada);
      });
    });
  }

  void _alTick(Duration transcurrido) {
    final motor = _motor;
    final delta = transcurrido - _ultimoTick;
    _ultimoTick = transcurrido;
    // El reloj de pantalla corre en tiempo real; el cabezal del motor va en
    // tiempo musical, así que el delta se multiplica por la velocidad.
    final avance = (delta.inMicroseconds / 1000 * motor.velocidad).round();
    setState(() {
      // El motor decide cuánto se mueve de verdad: en modo espera se planta
      // en la nota pendiente. Aquí no hay un segundo cabezal.
      motor.avanzar(avance);
      if (_demostracion) _tocarPorEl(motor);
      if (motor.terminada ||
          motor.cabezaMs > motor.cancion.duracionMs + 2000) {
        _reiniciar();
      }
    });
  }

  /// En demostración se tocan las notas por el usuario en cuanto el cabezal
  /// las alcanza, para ver la cascada sin el piano delante. Como un pianista,
  /// suelta lo anterior y ataca cada tecla del grupo: el motor decide por
  /// ataques, y una nota repetida que no se vuelve a pulsar no cuenta.
  void _tocarPorEl(MotorPractica motor) {
    final grupo = motor.grupoActual;
    if (grupo == null) return;
    if (motor.cabezaMs < grupo.inicioMs) return;
    _soltarDemo();
    for (final altura in grupo.alturas) {
      motor.alTocar(altura, abajo: true);
    }
    _demoSonando = grupo.alturas;
  }

  /// Levanta las teclas que tiene bajadas la demostración.
  void _soltarDemo() {
    for (final altura in _demoSonando) {
      _motor.alTocar(altura, abajo: false);
    }
    _demoSonando = const {};
  }

  void _alternarMarcha() {
    setState(() {
      _enMarcha = !_enMarcha;
      if (_enMarcha) {
        _ultimoTick = Duration.zero;
        _reloj.start();
      } else {
        _reloj.stop();
      }
    });
  }

  void _reiniciar() {
    _ultimoTick = Duration.zero;
    _motor.reiniciar();
    if (_enMarcha) {
      _reloj
        ..stop()
        ..start();
    }
  }

  @override
  void dispose() {
    _reloj.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motor = _motor;
    final esperadas = motor.grupoActual?.alturas ?? const <int>{};
    // Lo que se pinta pulsado es siempre lo que hay pulsado de verdad. Antes
    // la demostración lo tapaba, y tocar el piano no encendía ninguna tecla.
    final sonando = {..._entrada.sonando, ..._demoSonando};

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.space): _AlternarIntent(),
        SingleActivator(LogicalKeyboardKey.keyR): _ReiniciarIntent(),
      },
      child: Actions(
        actions: {
          _AlternarIntent: CallbackAction<_AlternarIntent>(
            onInvoke: (_) => _alternarMarcha(),
          ),
          _ReiniciarIntent: CallbackAction<_ReiniciarIntent>(
            onInvoke: (_) => setState(_reiniciar),
          ),
        },
        child: Focus(
          autofocus: true,
          child: _cuerpo(motor, esperadas, sonando),
        ),
      ),
    );
  }

  Widget _cuerpo(
      MotorPractica motor, Set<int> esperadas, Set<int> sonando) {
    return Column(
      children: [
        _Controles(
          motor: motor,
          enMarcha: _enMarcha,
          demostracion: _demostracion,
          ahoraMs: motor.cabezaMs,
          onMarcha: _alternarMarcha,
          onReiniciar: () => setState(_reiniciar),
          onVelocidad: (v) => setState(() => motor.velocidad = v),
          onModo: (m) => setState(() {
            motor.modo = m;
            _reiniciar();
          }),
          onDemostracion: (v) => setState(() {
            _soltarDemo();
            _demostracion = v;
            _reiniciar();
          }),
        ),
        Expanded(
          child: VistaCascada(
            cancion: motor.cancion,
            ahoraMs: motor.cabezaMs,
            esperadas: esperadas,
            sonando: sonando,
            toleradas: motor.toleradas,
            acertadas: motor.recibidasActual,
          ),
        ),
      ],
    );
  }
}

class _Controles extends StatelessWidget {
  const _Controles({
    required this.motor,
    required this.enMarcha,
    required this.demostracion,
    required this.ahoraMs,
    required this.onMarcha,
    required this.onReiniciar,
    required this.onVelocidad,
    required this.onModo,
    required this.onDemostracion,
  });

  final MotorPractica motor;
  final bool enMarcha;
  final bool demostracion;
  final int ahoraMs;
  final VoidCallback onMarcha;
  final VoidCallback onReiniciar;
  final ValueChanged<double> onVelocidad;
  final ValueChanged<ModoPractica> onModo;
  final ValueChanged<bool> onDemostracion;

  @override
  Widget build(BuildContext context) {
    final segundos = (ahoraMs / 1000).clamp(0, double.infinity);
    final total = motor.cancion.duracionMs / 1000;
    const gris = TextStyle(
      color: Colors.white70,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return Container(
      color: Paleta.fondoAlto,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      // Wrap y no Row: en una ventana estrecha o en un teléfono, una fila
      // rígida con estos controles se sale de pantalla.
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filled(
                onPressed: onMarcha,
                icon: Icon(enMarcha ? Icons.pause : Icons.play_arrow),
                tooltip: enMarcha ? 'Pausa' : 'Tocar',
              ),
              IconButton(
                onPressed: onReiniciar,
                icon: const Icon(Icons.replay),
                tooltip: 'Volver al principio',
              ),
            ],
          ),
          Text(
            '${segundos.toStringAsFixed(1)} / ${total.toStringAsFixed(1)} s',
            style: gris,
          ),
          Text('${motor.indice} / ${motor.grupos.length}', style: gris),
          _Marcador(
            aciertos: motor.aciertos,
            fallos: motor.fallos,
            perdidos: motor.perdidos,
          ),
          SegmentedButton<ModoPractica>(
            segments: const [
              ButtonSegment(
                value: ModoPractica.espera,
                label: Text('Espera'),
                tooltip: 'La música se detiene en cada nota hasta que suena',
              ),
              ButtonSegment(
                value: ModoPractica.tempo,
                label: Text('A tempo'),
                tooltip: 'La música no se detiene; hay ventana de tolerancia',
              ),
            ],
            selected: {motor.modo},
            onSelectionChanged: (s) => onModo(s.first),
            showSelectedIcon: false,
          ),
          SegmentedButton<double>(
            segments: [
              for (final v in velocidadesDisponibles)
                ButtonSegment(value: v, label: Text('${(v * 100).round()} %')),
            ],
            selected: {motor.velocidad},
            onSelectionChanged: (s) => onVelocidad(s.first),
            showSelectedIcon: false,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Demostración', style: gris),
              Switch(value: demostracion, onChanged: onDemostracion),
            ],
          ),
        ],
      ),
    );
  }
}

class _Marcador extends StatelessWidget {
  const _Marcador({
    required this.aciertos,
    required this.fallos,
    required this.perdidos,
  });

  final int aciertos;
  final int fallos;
  final int perdidos;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (etiqueta, valor, color) in [
            ('bien', aciertos, Paleta.acierto),
            ('mal', fallos, Paleta.fallo),
            ('perdidas', perdidos, Colors.white38),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text('$etiqueta $valor',
                  style: TextStyle(
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
            ),
        ],
      );
}

/// Espacio: tocar o pausar. R: volver al principio.
class _AlternarIntent extends Intent {
  const _AlternarIntent();
}

class _ReiniciarIntent extends Intent {
  const _ReiniciarIntent();
}
