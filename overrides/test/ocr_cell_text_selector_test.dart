import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/ocr_cell_text_selector.dart';

void main() {
  const selector = OcrCellTextSelector();

  test('prefers Arabic model for Arabic product names', () {
    expect(
      selector.select(
        combined: 'ls eh',
        sparse: '',
        arabic: '',
        arabicSparse: 'أرز فاخر',
        english: 'ls eh',
      ),
      'أرز فاخر',
    );
  });

  test('prefers English model for Western numeric cells', () {
    expect(
      selector.select(
        combined: '00',
        sparse: '0',
        arabic: 'oo',
        arabicSparse: '',
        english: '80',
      ),
      '80',
    );
  });

  test('keeps mixed Arabic and numeric result when both are recognized', () {
    expect(
      selector.select(
        combined: 'زيت 150',
        sparse: 'زيت',
        arabic: 'زيت',
        arabicSparse: 'زيت',
        english: '150',
      ),
      'زيت 150',
    );
  });

  test('removes directional marks without changing the cell value', () {
    expect(
      selector.select(
        combined: '',
        sparse: '',
        arabic: '\u200Fمكرونة\u200F',
        arabicSparse: '',
        english: '',
      ),
      'مكرونة',
    );
  });
}
