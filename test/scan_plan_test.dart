import 'package:flutter_test/flutter_test.dart';
import 'package:prime_camera/services/scan_api.dart';

ScanPlan planWithFocal(String focal) => ScanPlan(
  cropRect: const [0.2, 0.2, 0.6, 0.6],
  reason: '',
  focalLength: focal,
  bodyRange: '',
  subAreaSize: '',
  filterName: '',
);

void main() {
  test('Doka ExifFocalLength 直接作为倍率', () {
    expect(planWithFocal('1.0').targetZoom, 1.0);
    expect(planWithFocal('2.0').targetZoom, 2.0);
    expect(planWithFocal('3').targetZoom, 3.0);
  });

  test('兼容后端毫米值 26/52/78', () {
    expect(planWithFocal('26').targetZoom, 1.0);
    expect(planWithFocal('52').targetZoom, closeTo(2.0, 0.001));
    expect(planWithFocal('78').targetZoom, closeTo(3.0, 0.001));
  });

  test('非法焦距不触发自动变焦', () {
    expect(planWithFocal('').targetZoom, isNull);
    expect(planWithFocal('abc').targetZoom, isNull);
    expect(planWithFocal('999').targetZoom, isNull);
  });

  test('解析 DeepSeek 视觉识别结果', () {
    final plan = ScanPlan.fromData(const {
      'SubAreaRectNorm': {'X': 0.2, 'Y': 0.1, 'W': 0.6, 'H': 0.8},
      'ExifFocalLength': '1.4',
      'ComposeReason': '让主体占画面一半',
      'SubjectLabel': '短发少女',
      'SubjectKind': 'person',
      'VisionSource': 'deepseek-vision',
    });
    expect(plan.subjectLabel, '短发少女');
    expect(plan.subjectKind, 'person');
    expect(plan.visionSource, 'deepseek-vision');
    expect(plan.targetZoom, 1.4);
  });
}
