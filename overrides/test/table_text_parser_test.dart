import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/table_text_parser.dart';
import 'package:image_to_excel/services/table_column_order_normalizer.dart';

void main() {
  const parser = TableTextParser();

  test('keeps ordinary spaces inside a sentence', () {
    expect(parser.parse('اسم العميل أحمد محمد'), <List<String>>[
      <String>['اسم العميل أحمد محمد'],
    ]);
  });

  test('splits tab-separated rows into cells', () {
    expect(parser.parse('الاسم\tالكمية\tالسعر\nقلم\t2\t10'), <List<String>>[
      <String>['الاسم', 'الكمية', 'السعر'],
      <String>['قلم', '2', '10'],
    ]);
  });

  test('splits pipe-separated cells and trims their edges', () {
    expect(parser.parse('| الاسم | السعر |\n| قلم | 10 |'), <List<String>>[
      <String>['الاسم', 'السعر'],
      <String>['قلم', '10'],
    ]);
  });

  test('uses repeated spaces as a column hint', () {
    expect(parser.parse('قلم رصاص    3    15'), <List<String>>[
      <String>['قلم رصاص', '3', '15'],
    ]);
  });

  test('splits common Arabic invoice header labels', () {
    expect(parser.parse('الصنف الكمية السعر الإجمالي'), <List<String>>[
      <String>['الصنف', 'الكمية', 'السعر', 'الإجمالي'],
    ]);
  });

  test('splits trailing numeric values from an OCR invoice item line', () {
    expect(parser.parse('قلم رصاص ٢ ١٥ ٣٠'), <List<String>>[
      <String>['قلم رصاص', '٢', '١٥', '٣٠'],
    ]);
  });

  test('keeps a one-number sentence together to avoid over-splitting', () {
    expect(parser.parse('تم استلام 25 جنيه'), <List<String>>[
      <String>['تم استلام 25 جنيه'],
    ]);
  });

  test('preserves a prefix before recognized invoice headings', () {
    expect(parser.parse('بيانات الصنف الكمية السعر الإجمالي'), <List<String>>[
      <String>['بيانات', 'الصنف', 'الكمية', 'السعر', 'الإجمالي'],
    ]);
  });

  test('keeps a separated Egyptian currency marker with its amount', () {
    expect(parser.parse('قلم رصاص ٢ ١٥ ج.م ٣٠ ج.م'), <List<String>>[
      <String>['قلم رصاص', '٢', '١٥ ج.م', '٣٠ ج.م'],
    ]);
  });

  test('splits three-column invoice rows with Arabic digits', () {
    expect(
      parser.parse('الصنف الكمية السعر\nقلم رصاص ٢ ١٥\nكراسة ٣ ٢٠'),
      <List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['قلم رصاص', '٢', '١٥'],
        <String>['كراسة', '٣', '٢٠'],
      ],
    );
  });

  test('ignores empty lines and normalizes Windows line endings', () {
    expect(parser.parse('A\r\n\r\nB'), <List<String>>[
      <String>['A'],
      <String>['B'],
    ]);
  });
  
  test('normalizes Arabic invoice columns from physical LTR to logical RTL', () {
    const normalizer = TableColumnOrderNormalizer();
    expect(
      normalizer.normalize([
        ['السعر', 'الكمية', 'الصنف'],
        ['120', '5', 'أرز فاخر'],
        ['80', '2', 'سكر أبيض'],
        ['150', '1', 'زيت نباتي'],
      ]),
      [
        ['الصنف', 'الكمية', 'السعر'],
        ['أرز فاخر', '5', '120'],
        ['سكر أبيض', '2', '80'],
        ['زيت نباتي', '1', '150'],
      ],
    );
  });

  test('does not reverse a left-to-right English table', () {
    const normalizer = TableColumnOrderNormalizer();
    final rows = [
      ['Item', 'Qty', 'Price'],
      ['Rice', '5', '120'],
      ['Sugar', '2', '80'],
    ];
    expect(normalizer.normalize(rows), rows);
  });
}
