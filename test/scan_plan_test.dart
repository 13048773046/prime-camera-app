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
}
