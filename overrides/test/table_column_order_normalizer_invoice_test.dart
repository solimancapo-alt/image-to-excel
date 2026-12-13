import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/table_column_order_normalizer.dart';

void main() {
  const normalizer = TableColumnOrderNormalizer();

  test('reorders photographed Arabic invoice columns into item, quantity, price', () {
    final normalized = normalizer.normalize(<List<String>>[
      <String>['السعر', 'الكمية', 'الصنف'],
      <String>['120', '5', 'أرز فاخر'],
      <String>['80', '2', 'سكر أبيض'],
      <String>['150', '1', 'زيت نباتي'],
    ]);

    expect(normalized[0], <String>['الصنف', 'الكمية', 'السعر']);
    expect(normalized[1], <String>['أرز فاخر', '5', '120']);
    expect(normalized[2], <String>['سكر أبيض', '2', '80']);
    expect(normalized[3], <String>['زيت نباتي', '1', '150']);
  });

  test('keeps English left-to-right tables unchanged', () {
    final rows = <List<String>>[
      <String>['Item', 'Quantity', 'Price'],
      <String>['Pen', '2', '15'],
    ];
    expect(normalizer.normalize(rows), rows);
  });
}
