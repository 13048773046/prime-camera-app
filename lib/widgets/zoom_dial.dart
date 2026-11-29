import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Doka `ZoomDialView` 的 1:1 Flutter 复刻。
///
/// 几何、刻度生成、旋转方向、拖动换算全部按反编译源码逐行对照：
/// - 圆心 `(width / 2, 0.45 * height + width)`，半径 = 控件宽度；
/// - 外层 `#4D000000`，内层 `#33000000`，内圈半径 `width - 0.35 * height`；
/// - 刻度按 0.1 / 0.2 / 0.5 / 1.0 的步长从 min 生成到 max，再补 1、2、10；
/// - 角度 = log10 归一化后映射到 ±35°，画布反向旋转，让当前倍率停在顶部红线；
/// - 横向拖动 `dx / (width * 0.8)` 弧度，正负方向与 Doka 一致；
/// - 主刻度 4px 白、次刻度 2px 50% 白，数字 36px（12dp）50% 白；
/// - 当前倍率 60px（20dp）粗体白字，红线 `#FF3B30` 5px。
class ZoomDial extends StatefulWidget {
  const ZoomDial({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onPreset,
    required this.onClose,
    this.min = 0.5,
    this.max = 10.0,
    this.presets = const [0.5, 1.0, 2.0, 10.0],
  });

  final double value;
  final double min;
  final double max;
  final List<double> presets;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onPreset;
  final VoidCallback onClose;

  @override
  State<ZoomDial> createState() => _ZoomDialState();
}

class _ZoomDialState extends State<ZoomDial> {
  late double _value = widget.value.clamp(widget.min, widget.max);
  late double _angle = _angleFor(_value);
  bool _dragging = false;
  double _lastDx = 0;

  static const double _maxAngle = 35 * math.pi / 180;

  double get _logMin => math.log(widget.min) / math.ln10;
  double get _logMax => math.log(widget.max) / math.ln10;

  double _fractionFor(double value) {
    final span = _logMax - _logMin;
    if (span <= 0) return 0;
    return ((math.log(value) / math.ln10) - _logMin) / span;
  }

  double _angleFor(double value) =>
      (_fractionFor(value.clamp(widget.min, widget.max)) * 2 - 1) * _maxAngle;

  double _valueForAngle(double angle) {
    final fraction = ((angle / _maxAngle) + 1) / 2;
    final log = _logMin + fraction.clamp(0.0, 1.0) * (_logMax - _logMin);
    return math.pow(10, log).toDouble().clamp(widget.min, widget.max);
  }

  @override
  void didUpdateWidget(covariant ZoomDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.min != widget.min || oldWidget.max != widget.max) {
      _value = widget.value.clamp(widget.min, widget.max);
      _angle = _angleFor(_value);
      return;
    }
    // Doka 在拖动过程中忽略外部 setZoom，避免动画和手指互相抢。
    if (_dragging) return;
    if (oldWidget.value != widget.value) {
      _value = widget.value.clamp(widget.min, widget.max);
      _angle = _angleFor(_value);
    }
  }

  void _onDragStart(DragStartDetails details) {
    _dragging = true;
    _lastDx = details.localPosition.dx;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final width = context.size?.width ?? 1;
    final dx = details.localPosition.dx - _lastDx;
    _lastDx = details.localPosition.dx;
    if (width <= 1) return;
    // Doka: angle -= toDegrees(dx / (width * 0.8))，再换算回弧度。
    final delta = -(dx / (width * 0.8));
    final next = (_angle + delta).clamp(-_maxAngle, _maxAngle);
    if (next == _angle) return;
    final value = _valueForAngle(next);
    setState(() {
      _angle = next;
      _value = value;
    });
    widget.onChanged(value);
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    // 松手吸附：与 Doka `onZoomSelected` 的 6% 容差一致。
    double? snapped;
    for (final preset in widget.presets) {
      if (preset <= 0) continue;
      if ((preset - _value).abs() / preset <= 0.06) {
        snapped = preset;
        break;
      }
    }
    if (snapped != null && (snapped - _value).abs() > 0.005) {
      setState(() {
        _value = snapped!;
        _angle = _angleFor(snapped);
      });
      widget.onPreset(snapped);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onHorizontalDragCancel: () => _dragging = false,
          child: CustomPaint(
            size: Size(width, 140),
            painter: _ZoomDialPainter(
              value: _value,
              angle: _angle,
              min: widget.min,
              max: widget.max,
              presets: widget.presets,
            ),
          ),
        );
      },
    );
  }
}

class _ZoomDialPainter extends CustomPainter {
  const _ZoomDialPainter({
    required this.value,
    required this.angle,
    required this.min,
    required this.max,
    required this.presets,
  });

  final double value;
  final double angle;
  final double min;
  final double max;
  final List<double> presets;

  double get _logMin => math.log(min) / math.ln10;
  double get _logMax => math.log(max) / math.ln10;

  double _angleFor(double v) {
    final span = _logMax - _logMin;
    final fraction = span <= 0
        ? 0.0
        : (((math.log(v) / math.ln10) - _logMin) / span).clamp(0.0, 1.0);
    return (fraction * 2 - 1) * 35 * math.pi / 180;
  }

  List<double> _ticks() {
    final values = <double>[];
    var current = min;
    while (current <= max + 0.0001) {
      values.add(_round1(current));
      double step;
      if (current < 1) {
        step = 0.1;
      } else if (current < 2) {
        step = 0.2;
      } else if (current < 5) {
        step = 0.5;
      } else {
        step = 1;
      }
      current = _round1(current + step);
    }
    if (!values.any((v) => (v - max).abs() < 0.0001)) values.add(max);
    for (final preset in presets) {
      if (preset < min - 0.0001 || preset > max + 0.0001) continue;
      if (!values.any((v) => (v - preset).abs() < 0.05)) values.add(preset);
    }
    values.sort();
    return values;
  }

  double _round1(double v) => (v * 10).round() / 10;

  bool _isMajor(double v) {
    final fixed = presets.any((p) => (p - v).abs() < 0.05);
    if (fixed) return true;
    return (v - v.roundToDouble()).abs() < 0.0001;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, 0.45 * h + w);
    final radius = w;

    canvas.save();
    final clip = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.clipPath(clip);
    canvas.drawCircle(center, radius, Paint()..color = const Color(0x4D000000));
    canvas.drawCircle(
      center,
      radius - h * 0.35,
      Paint()..color = const Color(0x33000000),
    );
    canvas.restore();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    // Doka: canvas.rotate(-currentAngle)，当前值的刻度正好停在顶部红线。
    canvas.rotate(-angle);

    final labelStyle = const TextStyle(
      color: Color(0xB3FFFFFF),
      fontSize: 12,
      height: 1,
    );

    for (final tick in _ticks()) {
      final major = _isMajor(tick);
      canvas.save();
      canvas.rotate(_angleFor(tick));
      final startY = -radius + h * 0.05;
      final len = major ? h * 0.1 : h * 0.05;
      canvas.drawLine(
        Offset(0, startY),
        Offset(0, startY + len),
        Paint()
          ..color = major ? Colors.white : const Color(0x80FFFFFF)
          ..strokeWidth = major ? 4 / 3 : 2 / 3
          ..strokeCap = StrokeCap.round,
      );
      if (major) {
        final text = TextPainter(
          text: TextSpan(
            text: _numberLabel(tick),
            style: labelStyle,
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(-text.width / 2, startY + len + 5),
        );
      }
      canvas.restore();
    }
    canvas.restore();

    // 红色指针：5px 宽，从画面中线到 0.6 高度。
    canvas.drawLine(
      Offset(w / 2, h * 0.5),
      Offset(w / 2, h * 0.6),
      Paint()
        ..color = const Color(0xFFFF3B30)
        ..strokeWidth = 5 / 3
        ..strokeCap = StrokeCap.round,
    );

    // 当前倍率：60px 粗体白字，基线在 0.5 * height - 40。
    final current = TextPainter(
      text: TextSpan(
        text: _currentLabel(value),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    current.paint(
      canvas,
      Offset(w / 2 - current.width / 2, h * 0.5 - 40 / 3 - current.height),
    );
  }

  double _displayValue(double v) {
    if (v < 0.95) return (v * 10).floor() / 10;
    if (v >= 2.5) {
      final half = (v * 2).round() / 2;
      if (half != 0 && (half - v).abs() / half <= 0.025) return half;
      final whole = v.roundToDouble();
      if (whole != 0 && (whole - v).abs() / whole <= 0.05) return whole;
    }
    return ((v * 10) + 0.001).floor() / 10;
  }

  String _numberLabel(double v) {
    final display = _displayValue(v);
    final rounded = display.roundToDouble();
    if ((display - rounded).abs() < 0.05) return rounded.toInt().toString();
    return display.toStringAsFixed(1);
  }

  String _currentLabel(double v) => '${_numberLabel(v)}x';

  @override
  bool shouldRepaint(covariant _ZoomDialPainter old) =>
      old.value != value ||
      old.angle != angle ||
      old.min != min ||
      old.max != max;
}
