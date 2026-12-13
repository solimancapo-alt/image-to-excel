import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/ocr_cell_text_selector.dart';

// Regression coverage for Arabic labels and numeric invoice cells.
void main() {
  const selector = OcrCellTextSelector();

  test('removes numeric hallucinations from Arabic item cells', () {
    final value = selector.select(
      combined: '',
      sparse: '',
      arabic: 'زيت نباتي 00',
      arabicSparse: 'زيت نباتى 000',
      english: '',
    );
    expect(value, 'زيت نباتي');
  });

  test('prefers a compact Arabic label over fragmented OCR noise', () {
    final value = selector.select(
      combined: '',
      sparse: '',
      arabic: 'نيف رئما يهة نباتى',
      arabicSparse: 'زيت نباتى 00',
      english: '',
    );
    expect(value, 'زيت نباتى');
  });

  test('uses English OCR for Western-digit-only cells', () {
    final value = selector.select(
      combined: 'a',
      sparse: '',
      arabic: '',
      arabicSparse: '',
      english: '150',
    );
    expect(value, '150');
  });
}
