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

  test('uses consensus when independent OCR passes agree on an item name', () {
    final value = selector.select(
      combined: 'زيت نباتى',
      sparse: 'زيت نباتى',
      arabic: 'زيت نباتى',
      arabicSparse: 'نيف رئما يهة نباتى',
      english: '',
      arabicLine: 'نيف رئما يهة نباتى',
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

  test('uses the line-mode English pass when it recovers more digits', () {
    final value = selector.select(
      combined: '12',
      sparse: '',
      arabic: '',
      arabicSparse: '',
      english: '12',
      englishLine: '120',
    );
    expect(value, '120');
  });
}
