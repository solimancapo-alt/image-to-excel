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

  test('preserves a mixed Arabic label and number confirmed by both OCR modes', () {
    final value = selector.select(
      combined: 'زيت 150',
      sparse: '',
      arabic: 'زيت',
      arabicSparse: '',
      english: '150',
    );
    expect(value, 'زيت 150');
  });

  test('preserves mixed Arabic and numeric text when sparse Arabic passes agree', () {
    final value = selector.select(
      combined: 'زيت 150',
      sparse: 'زيت',
      arabic: 'زيت',
      arabicSparse: 'زيت',
      english: '150',
    );
    expect(value, 'زيت 150');
  });

  test('matches Arabic-Indic digits against Western English OCR digits', () {
    final value = selector.select(
      combined: 'زيت ١٥٠',
      sparse: 'زيت',
      arabic: 'زيت',
      arabicSparse: 'زيت',
      english: '150',
    );
    expect(value, 'زيت 150');
  });

  test('prefers a clean adaptive Arabic label over noisy line OCR', () {
    final value = selector.select(
      combined: '',
      sparse: '3 رقت و نباتى',
      arabic: '3 رقت و نباتى',
      arabicSparse: 'زيتانتاضي',
      english: '',
      arabicAdaptive: 'زيت نباتي 702',
    );
    expect(value, 'زيت نباتي');
  });

  test('does not append digits absent from the combined Arabic hypothesis', () {
    final value = selector.select(
      combined: 'زيت 00',
      sparse: '',
      arabic: 'زيت',
      arabicSparse: '',
      english: '150',
    );
    expect(value, 'زيت');
  });

  test('uses the enhanced automatic Arabic pass for decorative item labels', () {
    final value = selector.select(
      combined: '',
      sparse: '',
      arabic: '',
      arabicSparse: '',
      english: '',
      arabicAuto: 'زيت نباتي',
    );
    expect(value, 'زيت نباتي');
  });

  test('prefers non-zero English digits over Arabic zero hallucinations', () {
    final value = selector.select(
      combined: '00',
      sparse: '00',
      arabic: '00',
      arabicSparse: '00',
      english: '80',
    );
    expect(value, '80');
  });

  test('uses consensus when English OCR confuses 5 with 3', () {
    final value = selector.select(
      combined: '5',
      sparse: '',
      arabic: '5',
      arabicSparse: '00050',
      english: '3',
      arabicLine: '5',
      englishLine: '3',
    );
    expect(value, '5');
  });

  test('normalizes Arabic-Indic digits in numeric-only cells', () {
    final value = selector.select(
      combined: '١٥٠',
      sparse: '',
      arabic: '١٥٠',
      arabicSparse: '',
      english: '150',
    );
    expect(value, '150');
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



