import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../models/filters.dart';

class FaceFilterPainter extends CustomPainter {
  final List<Face> faces;
  final Size imageSize;
  final InputImageRotation rotation;
  final bool mirror;
  final FaceFilterType filterType;
  final bool coverFit;

  FaceFilterPainter({
    required this.faces,
    required this.imageSize,
    required this.rotation,
    required this.mirror,
    required this.filterType,
    this.coverFit = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (filterType == FaceFilterType.none ||
        faces.isEmpty ||
        imageSize.isEmpty) {
      return;
    }

    for (final face in faces) {
      paintSingleFace(
        canvas: canvas,
        canvasSize: size,
        face: face,
        imageSize: imageSize,
        rotation: rotation,
        mirror: mirror,
        filterType: filterType,
        coverFit: coverFit,
      );
    }
  }

  static void paintSingleFace({
    required Canvas canvas,
    required Size canvasSize,
    required Face face,
    required Size imageSize,
    required InputImageRotation rotation,
    required bool mirror,
    required FaceFilterType filterType,
    bool coverFit = true,
  }) {
    final bool isRotated = rotation == InputImageRotation.rotation90deg ||
        rotation == InputImageRotation.rotation270deg;
    final double uprightW = isRotated ? imageSize.height : imageSize.width;
    final double uprightH = isRotated ? imageSize.width : imageSize.height;

    final double scaleX = canvasSize.width / uprightW;
    final double scaleY = canvasSize.height / uprightH;
    final double scale =
        coverFit ? math.max(scaleX, scaleY) : math.min(scaleX, scaleY);
    final double offsetX = (canvasSize.width - uprightW * scale) / 2.0;
    final double offsetY = (canvasSize.height - uprightH * scale) / 2.0;

    Offset mapPoint(double x, double y) {
      double px = x * scale + offsetX;
      final double py = y * scale + offsetY;
      if (mirror) {
        px = canvasSize.width - px;
      }
      return Offset(px, py);
    }

    final Rect rawBox = face.boundingBox;
    final Offset topLeft = mapPoint(rawBox.left, rawBox.top);
    final Offset bottomRight = mapPoint(rawBox.right, rawBox.bottom);
    final Rect box = Rect.fromPoints(topLeft, bottomRight);
    final Offset center = box.center;
    final double faceW = box.width.abs();
    final double faceH = box.height.abs();

    final double rawRoll = face.headEulerAngleZ ?? 0.0;
    final double rollRad =
        (mirror ? rawRoll : -rawRoll) * math.pi / 180.0;

    Offset? landmarkPos(FaceLandmarkType type) {
      final lm = face.landmarks[type];
      if (lm == null) return null;
      return mapPoint(lm.position.x.toDouble(), lm.position.y.toDouble());
    }

    final Offset leftEyeRaw = landmarkPos(FaceLandmarkType.leftEye) ??
        Offset(center.dx - faceW * 0.2, center.dy - faceH * 0.12);
    final Offset rightEyeRaw = landmarkPos(FaceLandmarkType.rightEye) ??
        Offset(center.dx + faceW * 0.2, center.dy - faceH * 0.12);
    final Offset noseBase = landmarkPos(FaceLandmarkType.noseBase) ??
        Offset(center.dx, center.dy + faceH * 0.08);
    final Offset mouthBottom = landmarkPos(FaceLandmarkType.bottomMouth) ??
        Offset(center.dx, center.dy + faceH * 0.30);

    final Offset eyeCenter = Offset(
      (leftEyeRaw.dx + rightEyeRaw.dx) / 2.0,
      (leftEyeRaw.dy + rightEyeRaw.dy) / 2.0,
    );
    final double eyeDist = (rightEyeRaw - leftEyeRaw).distance;
    final double refW = eyeDist > 10 ? eyeDist * 2.5 : faceW;

    canvas.save();

    switch (filterType) {
      case FaceFilterType.none:
        break;
      case FaceFilterType.sunglasses:
        _drawSunglasses(canvas, eyeCenter, refW, rollRad);
        break;
      case FaceFilterType.dog:
        _drawDogFilter(
          canvas,
          center,
          eyeCenter,
          noseBase,
          mouthBottom,
          refW,
          faceH,
          rollRad,
        );
        break;
      case FaceFilterType.crown:
        _drawCrown(canvas, box, center, refW, faceH, rollRad);
        break;
      case FaceFilterType.hearts:
        _drawHeartsFilter(canvas, box, eyeCenter, center, refW, faceH, rollRad);
        break;
      case FaceFilterType.cat:
        _drawCatFilter(canvas, box, center, noseBase, refW, faceH, rollRad);
        break;
      case FaceFilterType.stars:
        _drawStarsFilter(canvas, eyeCenter, center, refW, faceH, rollRad);
        break;
      case FaceFilterType.butterflies:
        _drawButterfliesFilter(canvas, box, center, refW, faceH, rollRad);
        break;
    }

    canvas.restore();
  }

  static void _drawSunglasses(
    Canvas canvas,
    Offset eyeCenter,
    double w,
    double rollRad,
  ) {
    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy);
    canvas.rotate(rollRad);

    final double glassW = w * 0.37;
    final double glassH = w * 0.23;
    final double gap = w * 0.05;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.32)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    final lensGrad = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1A237E), Color(0xFF000000), Color(0xFF311B92)],
    );

    final framePaint = Paint()
      ..color = const Color(0xFFD4AF37)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.022).clamp(2.5, 10.0);

    final leftRect = Rect.fromCenter(
      center: Offset(-(glassW / 2 + gap / 2), 0),
      width: glassW,
      height: glassH,
    );
    final rightRect = Rect.fromCenter(
      center: Offset(glassW / 2 + gap / 2, 0),
      width: glassW,
      height: glassH,
    );

    final leftRRect =
        RRect.fromRectAndRadius(leftRect, Radius.circular(glassH * 0.42));
    final rightRRect =
        RRect.fromRectAndRadius(rightRect, Radius.circular(glassH * 0.42));

    canvas.drawRRect(leftRRect.shift(const Offset(0, 6)), shadowPaint);
    canvas.drawRRect(rightRRect.shift(const Offset(0, 6)), shadowPaint);

    final leftLensPaint = Paint()
      ..shader = lensGrad.createShader(leftRect);
    final rightLensPaint = Paint()
      ..shader = lensGrad.createShader(rightRect);

    canvas.drawRRect(leftRRect, leftLensPaint);
    canvas.drawRRect(rightRRect, rightLensPaint);
    canvas.drawRRect(leftRRect, framePaint);
    canvas.drawRRect(rightRRect, framePaint);

    // Bridge
    canvas.drawLine(
      Offset(-gap / 2, -glassH * 0.14),
      Offset(gap / 2, -glassH * 0.14),
      framePaint,
    );

    // Temples
    canvas.drawLine(
      Offset(leftRect.left, -glassH * 0.15),
      Offset(leftRect.left - w * 0.14, -glassH * 0.30),
      framePaint,
    );
    canvas.drawLine(
      Offset(rightRect.right, -glassH * 0.15),
      Offset(rightRect.right + w * 0.14, -glassH * 0.30),
      framePaint,
    );

    // Specular shine streaks
    final shinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = (w * 0.025).clamp(2.0, 9.0)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(leftRect.left + glassW * 0.22, leftRect.top + glassH * 0.22),
      Offset(leftRect.left + glassW * 0.45, leftRect.top + glassH * 0.60),
      shinePaint,
    );
    canvas.drawLine(
      Offset(rightRect.left + glassW * 0.22, rightRect.top + glassH * 0.22),
      Offset(rightRect.left + glassW * 0.45, rightRect.top + glassH * 0.60),
      shinePaint,
    );

    canvas.restore();
  }

  static void _drawDogFilter(
    Canvas canvas,
    Offset faceCenter,
    Offset eyeCenter,
    Offset noseBase,
    Offset mouthBottom,
    double w,
    double faceH,
    double rollRad,
  ) {
    // Ears
    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy - faceH * 0.36);
    canvas.rotate(rollRad);

    final earOuter = Paint()..color = const Color(0xFF795548);
    final earInner = Paint()..color = const Color(0xFFFFB2C1);

    for (final dir in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(dir * w * 0.44, 0);
      canvas.rotate(dir * 0.35);
      final earRect = Rect.fromCenter(
        center: Offset(0, faceH * 0.08),
        width: w * 0.30,
        height: faceH * 0.34,
      );
      canvas.drawOval(earRect, earOuter);
      canvas.drawOval(
        earRect.deflate(w * 0.055),
        earInner,
      );
      canvas.restore();
    }
    canvas.restore();

    // Nose
    canvas.save();
    canvas.translate(noseBase.dx, noseBase.dy);
    canvas.rotate(rollRad);

    final noseRect = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.22,
      height: w * 0.14,
    );
    canvas.drawOval(noseRect, Paint()..color = const Color(0xFF3E2723));
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-w * 0.04, -w * 0.03),
        width: w * 0.06,
        height: w * 0.035,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
    canvas.restore();

    // Tongue
    canvas.save();
    canvas.translate(mouthBottom.dx, mouthBottom.dy);
    canvas.rotate(rollRad);
    final tongueRect = Rect.fromCenter(
      center: Offset(0, w * 0.09),
      width: w * 0.17,
      height: w * 0.22,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tongueRect, Radius.circular(w * 0.085)),
      Paint()..color = const Color(0xFFFF6E8D),
    );
    canvas.drawLine(
      Offset(0, 0),
      Offset(0, w * 0.14),
      Paint()
        ..color = const Color(0xFFD8436A)
        ..strokeWidth = (w * 0.015).clamp(1.5, 5.0)
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  static void _drawCrown(
    Canvas canvas,
    Rect box,
    Offset center,
    double w,
    double faceH,
    double rollRad,
  ) {
    canvas.save();
    canvas.translate(center.dx, box.top - faceH * 0.04);
    canvas.rotate(rollRad);

    final double cw = w * 0.88;
    final double ch = faceH * 0.30;

    final path = Path()
      ..moveTo(-cw * 0.48, ch * 0.45)
      ..lineTo(-cw * 0.52, -ch * 0.28)
      ..lineTo(-cw * 0.22, ch * 0.05)
      ..lineTo(0, -ch * 0.55)
      ..lineTo(cw * 0.22, ch * 0.05)
      ..lineTo(cw * 0.52, -ch * 0.28)
      ..lineTo(cw * 0.48, ch * 0.45)
      ..close();

    final rect = Rect.fromCenter(center: Offset.zero, width: cw, height: ch);
    final goldPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF176), Color(0xFFFFD54F), Color(0xFFF59E0B)],
      ).createShader(rect);

    canvas.drawPath(
      path.shift(const Offset(0, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(path, goldPaint);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFB45309)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.015).clamp(2.0, 6.0),
    );

    // Gems
    final gemPositions = [
      (Offset(0, ch * 0.16), const Color(0xFFE91E63)),
      (Offset(-cw * 0.28, ch * 0.22), const Color(0xFF00BCD4)),
      (Offset(cw * 0.28, ch * 0.22), const Color(0xFF00BCD4)),
    ];
    for (final (pos, color) in gemPositions) {
      canvas.drawCircle(pos, cw * 0.048, Paint()..color = color);
      canvas.drawCircle(
        pos.translate(-cw * 0.014, -cw * 0.014),
        cw * 0.016,
        Paint()..color = Colors.white.withValues(alpha: 0.7),
      );
    }

    // Top pearl dots
    for (final tip in [
      Offset(-cw * 0.52, -ch * 0.32),
      Offset(0, -ch * 0.60),
      Offset(cw * 0.52, -ch * 0.32),
    ]) {
      canvas.drawCircle(tip, cw * 0.036, Paint()..color = const Color(0xFFFFF9C4));
    }

    canvas.restore();
  }

  static void _drawHeartsFilter(
    Canvas canvas,
    Rect box,
    Offset eyeCenter,
    Offset faceCenter,
    double w,
    double faceH,
    double rollRad,
  ) {
    // Rosy cheeks
    final blushPaint = Paint()
      ..color = const Color(0xFFFF5286).withValues(alpha: 0.34)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.07);
    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy + faceH * 0.22);
    canvas.rotate(rollRad);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-w * 0.28, 0), width: w * 0.22, height: w * 0.13),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.28, 0), width: w * 0.22, height: w * 0.13),
      blushPaint,
    );
    canvas.restore();

    // Crown of floating hearts
    canvas.save();
    canvas.translate(faceCenter.dx, box.top - faceH * 0.05);
    canvas.rotate(rollRad);

    final angles = [-0.95, -0.5, 0.0, 0.5, 0.95];
    for (int i = 0; i < angles.length; i++) {
      final a = angles[i];
      final hx = math.sin(a) * w * 0.58;
      final hy = -math.cos(a) * faceH * 0.16 + faceH * 0.08;
      final hs = w * (i == 2 ? 0.14 : (i == 1 || i == 3 ? 0.11 : 0.085));
      _drawHeart(
        canvas,
        Offset(hx, hy),
        hs,
        i.isEven ? const Color(0xFFFF4081) : const Color(0xFFFF80AB),
      );
    }
    canvas.restore();
  }

  static void _drawHeart(Canvas canvas, Offset center, double size, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy + size * 0.35)
      ..cubicTo(
        center.dx - size * 0.75,
        center.dy - size * 0.15,
        center.dx - size * 0.4,
        center.dy - size * 0.75,
        center.dx,
        center.dy - size * 0.25,
      )
      ..cubicTo(
        center.dx + size * 0.4,
        center.dy - size * 0.75,
        center.dx + size * 0.75,
        center.dy - size * 0.15,
        center.dx,
        center.dy + size * 0.35,
      )
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawCircle(
      Offset(center.dx - size * 0.18, center.dy - size * 0.22),
      size * 0.09,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  static void _drawCatFilter(
    Canvas canvas,
    Rect box,
    Offset center,
    Offset noseBase,
    double w,
    double faceH,
    double rollRad,
  ) {
    // Ears
    canvas.save();
    canvas.translate(center.dx, box.top - faceH * 0.03);
    canvas.rotate(rollRad);

    for (final dir in [-1.0, 1.0]) {
      final base = Offset(dir * w * 0.30, faceH * 0.08);
      final tip = Offset(dir * w * 0.46, -faceH * 0.24);
      final outer = Offset(dir * w * 0.14, faceH * 0.02);

      final path = Path()
        ..moveTo(base.dx, base.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(outer.dx, outer.dy)
        ..close();

      canvas.drawPath(path, Paint()..color = const Color(0xFF212121));

      final innerPath = Path()
        ..moveTo(base.dx - dir * w * 0.03, base.dy - faceH * 0.02)
        ..lineTo(tip.dx - dir * w * 0.05, tip.dy + faceH * 0.07)
        ..lineTo(outer.dx + dir * w * 0.03, outer.dy)
        ..close();
      canvas.drawPath(innerPath, Paint()..color = const Color(0xFFF48FB1));
    }
    canvas.restore();

    // Nose & whiskers
    canvas.save();
    canvas.translate(noseBase.dx, noseBase.dy);
    canvas.rotate(rollRad);

    final nosePath = Path()
      ..moveTo(-w * 0.06, -w * 0.02)
      ..lineTo(w * 0.06, -w * 0.02)
      ..lineTo(0, w * 0.04)
      ..close();
    canvas.drawPath(nosePath, Paint()..color = const Color(0xFFF48FB1));

    final whiskerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = (w * 0.012).clamp(1.5, 4.5)
      ..strokeCap = StrokeCap.round;

    for (final dir in [-1.0, 1.0]) {
      canvas.drawLine(
        Offset(dir * w * 0.14, 0),
        Offset(dir * w * 0.46, -w * 0.08),
        whiskerPaint,
      );
      canvas.drawLine(
        Offset(dir * w * 0.15, w * 0.03),
        Offset(dir * w * 0.49, w * 0.04),
        whiskerPaint,
      );
      canvas.drawLine(
        Offset(dir * w * 0.14, w * 0.06),
        Offset(dir * w * 0.45, w * 0.15),
        whiskerPaint,
      );
    }
    canvas.restore();
  }

  static void _drawStarsFilter(
    Canvas canvas,
    Offset eyeCenter,
    Offset faceCenter,
    double w,
    double faceH,
    double rollRad,
  ) {
    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy);
    canvas.rotate(rollRad);

    _drawStar(canvas, Offset(-w * 0.21, 0), w * 0.13, const Color(0xFFFFD54F));
    _drawStar(canvas, Offset(w * 0.21, 0), w * 0.13, const Color(0xFFFFD54F));
    _drawStar(canvas, Offset(-w * 0.42, -faceH * 0.22), w * 0.07, const Color(0xFFB388FF));
    _drawStar(canvas, Offset(w * 0.44, -faceH * 0.18), w * 0.08, const Color(0xFF80D8FF));
    _drawStar(canvas, Offset(0, -faceH * 0.35), w * 0.09, const Color(0xFFFF80AB));
    canvas.restore();
  }

  static void _drawStar(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final rad = i.isEven ? r : r * 0.42;
      final p = Offset(c.dx + math.cos(angle) * rad, c.dy + math.sin(angle) * rad);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawCircle(c, r * 0.18, Paint()..color = Colors.white.withValues(alpha: 0.8));
  }

  static void _drawButterfliesFilter(
    Canvas canvas,
    Rect box,
    Offset center,
    double w,
    double faceH,
    double rollRad,
  ) {
    canvas.save();
    canvas.translate(center.dx, box.top - faceH * 0.02);
    canvas.rotate(rollRad);

    _drawButterfly(canvas, Offset(-w * 0.42, faceH * 0.10), w * 0.13, -0.35, const Color(0xFF4DD0E1));
    _drawButterfly(canvas, Offset(w * 0.44, faceH * 0.04), w * 0.15, 0.32, const Color(0xFFCE93D8));
    _drawButterfly(canvas, Offset(-w * 0.16, -faceH * 0.12), w * 0.11, -0.18, const Color(0xFFFFD54F));
    _drawButterfly(canvas, Offset(w * 0.18, -faceH * 0.14), w * 0.10, 0.2, const Color(0xFFFF80AB));
    canvas.restore();
  }

  static void _drawButterfly(
    Canvas canvas,
    Offset pos,
    double s,
    double angle,
    Color color,
  ) {
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(angle);

    final wingPaint = Paint()..color = color.withValues(alpha: 0.9);
    for (final dir in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(dir * s * 0.52, -s * 0.2), width: s * 0.85, height: s * 0.62),
        wingPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(dir * s * 0.38, s * 0.30), width: s * 0.55, height: s * 0.48),
        wingPaint,
      );
      canvas.drawCircle(
        Offset(dir * s * 0.48, -s * 0.22),
        s * 0.12,
        Paint()..color = Colors.white.withValues(alpha: 0.6),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: s * 0.14, height: s * 0.85),
        Radius.circular(s * 0.07),
      ),
      Paint()..color = const Color(0xFF212121),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FaceFilterPainter oldDelegate) {
    return oldDelegate.faces != faces ||
        oldDelegate.filterType != filterType ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.mirror != mirror;
  }
}
