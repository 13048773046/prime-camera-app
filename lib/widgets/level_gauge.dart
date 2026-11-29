import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Doka `CameraLevelGaugeView` / `LevelOverlayView` 的 Flutter 版本。
///
/// 一条横跨取景框的水平参考线：随手机横滚实时旋转，水平（±0.8°）时
/// 变成 Doka 的黄色 `#FFD76A`，否则是 50% 白。中间留缺口并带一个小三角，
/// 避免挡住主体。
class DokaLevelGauge extends StatelessWidget {
  const DokaLevelGauge({super.key, required this.roll});

  /// 横滚角，单位度。
  final double roll;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _LevelGaugePainter(roll: roll)),
    );
  }
}

class _LevelGaugePainter extends CustomPainter {
  const _LevelGaugePainter({required this.roll});

  final double roll;

  @override
  void paint(Canvas canvas, Size size) {
    final leveled = roll.abs() <= 0.8;
    final color = leveled ? const Color(0xFFFFD76A) : const Color(0x80FFFFFF);
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    final center = size.center(Offset.zero);
    final half = size.width * 0.36;
    const gap = 26.0;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-roll * math.pi / 180);
    canvas.drawLine(Offset(-half, 0), Offset(-gap, 0), line);
    canvas.drawLine(Offset(gap, 0), Offset(half, 0), line);

    // 中心基准：两个小三角，水平时合并成一条。
    final marker = Path()
      ..moveTo(-gap + 4, 0)
      ..lineTo(-gap - 4, -5)
      ..lineTo(-gap - 4, 5)
      ..close();
    final markerRight = Path()
      ..moveTo(gap - 4, 0)
      ..lineTo(gap + 4, -5)
      ..lineTo(gap + 4, 5)
      ..close();
    canvas.drawPath(marker, Paint()..color = color);
    canvas.drawPath(markerRight, Paint()..color = color);

    // 刻度：每 12dp 一根短竖线，越靠中间越短。
    for (var x = -half + 12; x <= half - 12; x += 12) {
      if (x.abs() < gap + 6) continue;
      final long = (x / 48).round().isEven;
      canvas.drawLine(
        Offset(x, long ? -4 : -2),
        Offset(x, long ? 4 : 2),
        line..strokeWidth = 1,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LevelGaugePainter old) => old.roll != roll;
}
