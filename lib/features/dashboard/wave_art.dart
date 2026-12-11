import 'package:flutter/material.dart';

/// Static vector artwork, painted once at the dashboard card's actual resolution.
class WaveArt extends StatelessWidget {
  const WaveArt({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: const RepaintBoundary(
              child: CustomPaint(painter: _WavePainter()))));
}

class _WavePainter extends CustomPainter {
  const _WavePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
        area,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF223865),
                Color(0xFF668BCC),
                Color(0xFFB5D6FF)
              ]).createShader(area));
    canvas.scale(size.width, size.height);
    final ribbon = Path()
      ..moveTo(0, .72)
      ..cubicTo(.36, .86, .45, .30, .76, .09)
      ..quadraticBezierTo(.92, -.03, 1, .04)
      ..lineTo(1, 1)
      ..lineTo(0, 1)
      ..close();
    const bounds = Rect.fromLTWH(0, 0, 1, 1);
    canvas.drawPath(
        ribbon,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF0F6FF),
                Color(0xFFACCFFF),
                Color(0xFF628ADF),
                Color(0xFF345491)
              ]).createShader(bounds));
    final trough = Path()
      ..moveTo(0, .82)
      ..cubicTo(.39, .91, .51, .49, .76, .51)
      ..quadraticBezierTo(.88, .51, 1, .67)
      ..lineTo(1, 1)
      ..lineTo(0, 1)
      ..close();
    canvas.drawPath(
        trough,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFB1CEFF),
                Color(0xFF527AC5),
                Color(0xFF142744)
              ]).createShader(bounds));
    final edge = Path()
      ..moveTo(0, .82)
      ..cubicTo(.39, .91, .51, .49, .76, .51)
      ..quadraticBezierTo(.88, .51, 1, .67);
    canvas.drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .008
          ..color = const Color(0xBBD5E7FF));
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => false;
}
