import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/filters.dart';

/// Doka `CameraAiFilterEffectController` 的 AI 滤镜三卡快捷切换。
///
/// 参数全部取自源码：
/// - 容器 100×60dp，三张 50×50dp 卡，圆角 14dp，底 #E012161C + 1dp #24FFFFFF 描边；
/// - 侧卡 alpha 0.54、translationX ±20dp、rotationY ±30°、scale 0.92、
///   cameraDistance 400dp；中间卡 elevation 4dp；
/// - 切换：旧卡 270ms 减速滑到对侧；新卡延迟 70ms、380ms 减速入场；
///   两侧卡同步 70/380ms 淡入；
/// - “更多”按钮 32dp 圆、从 -10dp 位移淡入（延迟 100ms、250ms），
///   收起时 250ms 淡出到 -10dp。
class AiQuickSwitchCards extends StatefulWidget {
  const AiQuickSwitchCards({
    super.key,
    required this.items,
    required this.center,
    required this.onSelect,
    required this.onMore,
    this.activeId,
    this.previewBuilder,
  }) : assert(items.length == 3, 'Doka 三卡固定 3 个');

  final List<FilterPreset> items;
  final int center;
  final ValueChanged<int> onSelect;
  final VoidCallback onMore;
  final String? activeId;

  /// 卡片里的滤镜预览；默认用示例片套 LUT，测试里可换成纯色。
  final Widget Function(FilterPreset item)? previewBuilder;

  @override
  State<AiQuickSwitchCards> createState() => _AiQuickSwitchCardsState();
}

class _AiQuickSwitchCardsState extends State<AiQuickSwitchCards>
    with SingleTickerProviderStateMixin {
  static const double _card = 50;
  static const double _sideShift = 20;
  static const double _sideRotate = 30 * math.pi / 180;
  static const double _sideScale = 0.92;
  static const double _sideAlpha = 0.54;
  static const Duration _total = Duration(milliseconds: 450);
  static const double _inDelay = 70 / 450;
  static const double _outSpan = 270 / 450;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _outgoing = null;
          _incoming = null;
        });
      }
    });

  late int _center = widget.center;
  FilterPreset? _outgoing;
  FilterPreset? _incoming;
  int _direction = 1;

  @override
  void didUpdateWidget(covariant AiQuickSwitchCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameSet = oldWidget.items.length == widget.items.length &&
        List<int>.generate(widget.items.length, (i) => i)
            .every((i) => oldWidget.items[i].id == widget.items[i].id);
    if (!sameSet) {
      _controller.stop();
      _outgoing = null;
      _incoming = null;
      _center = widget.center;
      return;
    }
    if (widget.center != _center) {
      final n = widget.items.length;
      final delta = (widget.center - _center + n) % n;
      _direction = delta == 1 ? 1 : -1;
      _outgoing = widget.items[_center];
      _incoming = widget.items[widget.center];
      _center = widget.center;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    final left = widget.items[(_center - 1 + n) % n];
    final right = widget.items[(_center + 1) % n];
    return SizedBox(
      width: 100,
      height: 60,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final animating = _outgoing != null && _incoming != null;
          final t = _controller.value;
          final sideT = animating
              ? Curves.decelerate.transform(
                  ((t - _inDelay) / (1 - _inDelay)).clamp(0.0, 1.0),
                )
              : 1.0;
          final outT = animating
              ? Curves.decelerate.transform((t / _outSpan).clamp(0.0, 1.0))
              : 0.0;
          final inT = animating
              ? Curves.decelerate.transform(
                  ((t - _inDelay) / (1 - _inDelay)).clamp(0.0, 1.0),
                )
              : 0.0;

          Widget side(FilterPreset item, int sign, int index) {
            return Positioned.fill(
              child: Center(
                child: _cardShell(
                  item: item,
                  transform: _matrix(
                    x: _sideShift * sign,
                    rotY: -_sideRotate * sign,
                    scale: _sideScale,
                  ),
                  opacity: _sideAlpha * (animating ? sideT : 1.0),
                  onTap: () => widget.onSelect(index),
                ),
              ),
            );
          }

          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              side(left, -1, (_center - 1 + n) % n),
              side(right, 1, (_center + 1) % n),
              if (!animating)
                Center(
                  child: _cardShell(
                    item: widget.items[_center],
                    transform: Matrix4.identity(),
                    opacity: 1,
                    center: true,
                    onTap: () => widget.onSelect(_center),
                  ),
                ),
              if (animating) ...[
                Center(
                  child: _cardShell(
                    item: _outgoing!,
                    transform: _matrix(
                      x: -_sideShift * _direction * outT,
                      rotY: _sideRotate * _direction * outT,
                      scale: 1 - (1 - _sideScale) * outT,
                    ),
                    opacity: 1 - (1 - _sideAlpha) * outT,
                    center: true,
                    ignoreTap: true,
                  ),
                ),
                Center(
                  child: _cardShell(
                    item: _incoming!,
                    transform: _matrix(
                      x: _sideShift * _direction * (1 - inT),
                      rotY: -_sideRotate * _direction * (1 - inT),
                      scale: _sideScale + (1 - _sideScale) * inT,
                    ),
                    opacity: inT,
                    center: true,
                    ignoreTap: true,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Matrix4 _matrix({
    required double x,
    required double rotY,
    required double scale,
  }) {
    // cameraDistance 400dp，避免 rotationY 变成剪切形变。
    return Matrix4.identity()
      ..setEntry(3, 2, 1 / 400)
      ..translateByDouble(x, 0, 0, 1)
      ..rotateY(rotY)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Widget _cardShell({
    required FilterPreset item,
    required Matrix4 transform,
    required double opacity,
    Widget? child,
    bool center = false,
    bool ignoreTap = false,
    VoidCallback? onTap,
  }) {
    final card = Container(
      width: _card,
      height: _card,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: const Color(0xE012161C),
        border: Border.all(color: const Color(0x24FFFFFF), width: 1),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x38FFFFFF), Color(0x0FFFFFFF), Colors.transparent],
        ),
        boxShadow: center
            ? const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: child ??
            (widget.previewBuilder?.call(item) ??
                ColorFiltered(
                  colorFilter: item.colorFilter,
                  child: Image.asset(
                    'assets/demo/scene.jpg',
                    fit: BoxFit.cover,
                  ),
                )),
      ),
    );
    final content = onTap == null
        ? card
        : GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: card,
          );
    final wrapped = Transform(
      transform: transform,
      alignment: Alignment.center,
      child: ignoreTap ? IgnorePointer(child: content) : content,
    );
    return Opacity(opacity: opacity.clamp(0.0, 1.0), child: wrapped);
  }
}

/// Doka `ivAiQuickSwitchMore`：32dp 圆、#E112161C、1dp #24FFFFFF。
class AiQuickSwitchMoreButton extends StatelessWidget {
  const AiQuickSwitchMoreButton({
    super.key,
    required this.onTap,
    this.visible = true,
  });

  final VoidCallback onTap;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.decelerate,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(-10 / 32, 0),
        duration: const Duration(milliseconds: 250),
        curve: Curves.decelerate,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xE112161C),
              border: Border.all(color: const Color(0x24FFFFFF), width: 1),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.more_horiz_rounded,
              size: 16,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
