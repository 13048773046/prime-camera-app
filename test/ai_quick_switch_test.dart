import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prime_camera/data/filters.dart';
import 'package:prime_camera/widgets/ai_quick_switch.dart';

void main() {
  final items = <FilterPreset>[
    filterById('f_neg'),
    filterById('f_pos'),
    filterById('k_200'),
  ];

  Widget build(int center, {ValueChanged<int>? onSelect}) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: AiQuickSwitchCards(
              items: items,
              center: center,
              onSelect: onSelect ?? (_) {},
              onMore: () {},
              previewBuilder: (f) => const ColoredBox(color: Colors.grey),
            ),
          ),
        ),
      );

  testWidgets('静态三卡：两张侧卡带 20dp 位移与 30° Y 旋转', (tester) async {
    await tester.pumpWidget(build(0));
    await tester.pump();
    final scope = find.byType(AiQuickSwitchCards);
    final transforms = tester
        .widgetList<Transform>(
          find.descendant(of: scope, matching: find.byType(Transform)),
        )
        .toList();
    expect(transforms.length, 3);
    final xs = transforms.map((t) => t.transform.getTranslation().x).toList()..sort();
    expect(xs.first, closeTo(-20, 0.01));
    expect(xs.last, closeTo(20, 0.01));
    expect(
      find.descendant(of: scope, matching: find.byType(GestureDetector)),
      findsNWidgets(3),
    );
  });

  testWidgets('切到右卡：旧卡向左 270ms，新卡 70ms 后从右 380ms 进场', (tester) async {
    await tester.pumpWidget(build(0));
    await tester.pump();
    await tester.pumpWidget(build(1));
    await tester.pump(const Duration(milliseconds: 120));

    final scope = find.byType(AiQuickSwitchCards);
    final mid = tester
        .widgetList<Transform>(
          find.descendant(of: scope, matching: find.byType(Transform)),
        )
        .toList();
    expect(mid.length, 4);
    final xs = mid.map((t) => t.transform.getTranslation().x).toList();
    expect(xs.where((x) => x < -0.5).length, greaterThanOrEqualTo(2));
    expect(xs.where((x) => x > 0.5).length, greaterThanOrEqualTo(2));

    await tester.pump(const Duration(milliseconds: 400));
    final settled = tester
        .widgetList<Transform>(
          find.descendant(of: scope, matching: find.byType(Transform)),
        )
        .toList();
    expect(settled.length, 3);
    final settledXs = settled.map((t) => t.transform.getTranslation().x).toList()..sort();
    expect(settledXs.first, closeTo(-20, 0.01));
    expect(settledXs.last, closeTo(20, 0.01));
  });

}
