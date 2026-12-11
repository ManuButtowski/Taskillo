import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Logo de Taskillo (FR-001, research R7). No se redibuja: reproduce los dos
/// trazados de `assets/marca/logo.svg` (copia de
/// `specs/005-diseno-interfaz/marca/logo.svg`), en su viewBox de 72 × 72:
///
/// - la T, trazo de 4,5 con uniones redondeadas, recortada por la marca de
///   verificación engordada 8,5 (la máscara del SVG);
/// - la marca de verificación, rellena.
///
/// Las dos con el degradado lineal `#5BB8F0` → `#2C82DC` del SVG o, si se da
/// [color], de un solo color (variante monocroma, la del icono de
/// notificación).
class TaskilloLogo extends StatelessWidget {
  const TaskilloLogo({super.key, this.size = 48, this.color});

  final double size;

  /// Color único para la variante monocroma; nulo, el degradado de la marca.
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Taskillo',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: TaskilloLogoPainter(color: color),
    ),
  );
}

class TaskilloLogoPainter extends CustomPainter {
  const TaskilloLogoPainter({this.color});

  final Color? color;

  // viewBox="13.25 16.5 72 72"
  static const _origen = Offset(13.25, 16.5);
  static const _lado = 72.0;

  static const colorClaro = Color(0xFF5BB8F0);
  static const colorOscuro = Color(0xFF2C82DC);

  /// `<path d="M 41.75 70 L 41.75 39.5 L 22 39.5 L 28.5 30 L 72 30 L 65.5 39.5
  /// L 52.25 39.5 L 52.25 70"/>`, trazo abierto.
  static Path trazadoT() => Path()
    ..moveTo(41.75, 70)
    ..lineTo(41.75, 39.5)
    ..lineTo(22, 39.5)
    ..lineTo(28.5, 30)
    ..lineTo(72, 30)
    ..lineTo(65.5, 39.5)
    ..lineTo(52.25, 39.5)
    ..lineTo(52.25, 70);

  /// `<path d="M 34.021 61.519 L 45.324 70.201 L 76.482 42.408 A 2.200 2.200 0
  /// 0 1 79.518 45.592 L 48.054 77.677 A 3.700 3.700 0 0 1 43.163 77.868
  /// L 29.979 66.481 A 3.200 3.200 0 0 1 34.021 61.519 Z"/>`. En SVG el
  /// indicador de barrido 1 es el sentido de las agujas del reloj con el eje y
  /// hacia abajo, igual que `clockwise: true` en Flutter.
  static Path trazadoMarca() => Path()
    ..moveTo(34.021, 61.519)
    ..lineTo(45.324, 70.201)
    ..lineTo(76.482, 42.408)
    ..arcToPoint(const Offset(79.518, 45.592), radius: const Radius.circular(2.2))
    ..lineTo(48.054, 77.677)
    ..arcToPoint(const Offset(43.163, 77.868), radius: const Radius.circular(3.7))
    ..lineTo(29.979, 66.481)
    ..arcToPoint(const Offset(34.021, 61.519), radius: const Radius.circular(3.2))
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final escala = size.shortestSide / _lado;
    canvas
      ..save()
      ..translate(
        (size.width - size.shortestSide) / 2,
        (size.height - size.shortestSide) / 2,
      )
      ..scale(escala)
      ..translate(-_origen.dx, -_origen.dy);

    final pintura = Paint()..isAntiAlias = true;
    if (color case final c?) {
      pintura.color = c;
    } else {
      // gradientUnits="userSpaceOnUse" x1="85.25" y1="16.5" x2="13.25" y2="88.5"
      pintura.shader = ui.Gradient.linear(
        const Offset(85.25, 16.5),
        const Offset(13.25, 88.5),
        [colorClaro, colorOscuro],
      );
    }

    final marca = trazadoMarca();
    final limites = Rect.fromLTWH(_origen.dx, _origen.dy, _lado, _lado);

    // La T con la máscara: se pinta en una capa y se borra la marca engordada.
    canvas.saveLayer(limites.inflate(8), Paint());
    canvas.drawPath(
      trazadoT(),
      Paint()
        ..shader = pintura.shader
        ..color = pintura.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.butt,
    );
    final borrar = Paint()..blendMode = BlendMode.dstOut;
    canvas
      ..drawPath(marca, borrar..style = PaintingStyle.fill)
      ..drawPath(
        marca,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8.5
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();

    canvas
      ..drawPath(marca, pintura..style = PaintingStyle.fill)
      ..restore();
  }

  @override
  bool shouldRepaint(TaskilloLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
