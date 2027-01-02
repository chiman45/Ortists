import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/features/gallery/utils/dimensions.dart';

void main() {
  test('reads sizes the way the website does', () {
    expect(parseDimensions('40x60')?.label, '40 × 60 cm');
    expect(parseDimensions('24 x 36 in')?.label, '24 × 36 in · 61 × 91 cm');
    expect(parseDimensions('12×16 inches')?.widthCm, closeTo(30.48, 0.01));
    expect(parseDimensions('500 x 700 mm')?.heightCm, 70);
    expect(parseDimensions('A4 print')?.label, 'A4 · 21 × 29.7 cm');
    expect(parseDimensions('2 x 3 ft')?.widthCm, closeTo(60.96, 0.01));
  });

  test('gives up on sizes it cannot draw', () {
    expect(parseDimensions(null), isNull);
    expect(parseDimensions(''), isNull);
    expect(parseDimensions('large'), isNull);
    expect(parseDimensions('0 x 20'), isNull);
    expect(parseDimensions('2000 x 20'), isNull); // over 10 m
  });
}
