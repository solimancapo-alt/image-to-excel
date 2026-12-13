import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_excel/services/table_structure_detector.dart';

void main() {
  test('isolates the invoice grid from a larger decorative page frame', () {
    final image = img.Image(width: 300, height: 220);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));

    // Decorative page border: it must not become the table's cell boundary.
    for (final y in [10, 210]) {
      img.drawLine(image, x1: 10, y1: y, x2: 290, y2: y,
          color: img.ColorRgb8(20, 55, 110), thickness: 3);
    }
    for (final x in [10, 290]) {
      img.drawLine(image, x1: x, y1: 10, x2: x, y2: 210,
          color: img.ColorRgb8(20, 55, 110), thickness: 3);
    }

    // A four-column receipt table with repeated horizontal rules.
    for (final y in [40, 80, 120, 160]) {
      img.drawLine(image, x1: 35, y1: y, x2: 265, y2: y,
          color: img.ColorRgb8(20, 55, 110), thickness: 3);
    }
    for (final x in [35, 110, 190, 265]) {
      img.drawLine(image, x1: x, y1: 40, x2: x, y2: 160,
          color: img.ColorRgb8(20, 55, 110), thickness: 3);
    }

    final result = detectTableInImage(image);
    expect(result, isNotNull);
    expect(result!.horizontalBoundaries, hasLength(4));
    expect(result.verticalBoundaries, hasLength(4));
    expect(result.left, closeTo(35 / 300, 0.02));
    expect(result.right, closeTo(265 / 300, 0.02));
    expect(result.top, closeTo(40 / 220, 0.02));
    expect(result.bottom, closeTo(160 / 220, 0.02));
    expect(result.cells, hasLength(9));
  });
}



