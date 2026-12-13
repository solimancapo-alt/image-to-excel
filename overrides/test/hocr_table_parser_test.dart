import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/hocr_table_parser.dart';

void main() {
  const parser = HocrTableParser();

  test('uses header positions to keep columns fixed across table rows', () {
    const hocr = '''
      <span class='ocr_line' title='bbox 10 10 270 30'>
        <span class='ocrx_word' title='bbox 20 10 60 30; x_wconf 96'>السعر</span>
        <span class='ocrx_word' title='bbox 100 10 145 30; x_wconf 95'>الكمية</span>
        <span class='ocrx_word' title='bbox 200 10 245 30; x_wconf 94'>الصنف</span>
      </span>
      <span class='ocr_line' title='bbox 10 40 270 60'>
        <span class='ocrx_word' title='bbox 20 40 45 60; x_wconf 96'>120</span>
        <span class='ocrx_word' title='bbox 110 40 125 60; x_wconf 95'>5</span>
        <span class='ocrx_word' title='bbox 200 40 225 60; x_wconf 94'>فاخر</span>
        <span class='ocrx_word' title='bbox 230 40 260 60; x_wconf 93'>أرز</span>
      </span>
      <span class='ocr_line' title='bbox 10 70 270 90'>
        <span class='ocrx_word' title='bbox 20 70 45 90'>80</span>
        <span class='ocrx_word' title='bbox 110 70 125 90'>2</span>
        <span class='ocrx_word' title='bbox 210 70 250 90'>سكر</span>
      </span>
    ''';

    expect(parser.parse(hocr), [
      ['الصنف', 'الكمية', 'السعر'],
      ['أرز فاخر', '5', '120'],
      ['سكر', '2', '80'],
    ]);
  });

  test('reconstructs three stable columns without a recognized header', () {
    const hocr = '''
      <span class='ocr_line' title='bbox 10 10 250 30'>
        <span class='ocrx_word' title='bbox 20 10 45 30'>120</span>
        <span class='ocrx_word' title='bbox 100 10 115 30'>5</span>
        <span class='ocrx_word' title='bbox 180 10 200 30'>فاخر</span>
        <span class='ocrx_word' title='bbox 216 10 240 30'>أرز</span>
      </span>
      <span class='ocr_line' title='bbox 10 40 250 60'>
        <span class='ocrx_word' title='bbox 20 40 45 60'>80</span>
        <span class='ocrx_word' title='bbox 100 40 115 60'>2</span>
        <span class='ocrx_word' title='bbox 180 40 205 60'>أبيض</span>
        <span class='ocrx_word' title='bbox 220 40 245 60'>سكر</span>
      </span>
    ''';

    expect(parser.parse(hocr), [
      ['أرز فاخر', '5', '120'],
      ['سكر أبيض', '2', '80'],
    ]);
  });


  test('merges column fragments emitted as separate OCR lines in the same visual row', () {
    const hocr = '''
      <span class='ocr_line' title='bbox 20 10 60 30'>
        <span class='ocrx_word' title='bbox 20 10 60 30'>السعر</span>
      </span>
      <span class='ocr_line' title='bbox 100 10 145 30'>
        <span class='ocrx_word' title='bbox 100 10 145 30'>الكمية</span>
      </span>
      <span class='ocr_line' title='bbox 200 10 245 30'>
        <span class='ocrx_word' title='bbox 200 10 245 30'>الصنف</span>
      </span>
      <span class='ocr_line' title='bbox 20 40 45 60'>
        <span class='ocrx_word' title='bbox 20 40 45 60'>120</span>
      </span>
      <span class='ocr_line' title='bbox 110 40 125 60'>
        <span class='ocrx_word' title='bbox 110 40 125 60'>5</span>
      </span>
      <span class='ocr_line' title='bbox 200 40 260 60'>
        <span class='ocrx_word' title='bbox 200 40 260 60'>أرز فاخر</span>
      </span>
      <span class='ocr_line' title='bbox 20 70 45 90'>
        <span class='ocrx_word' title='bbox 20 70 45 90'>80</span>
      </span>
      <span class='ocr_line' title='bbox 110 70 125 90'>
        <span class='ocrx_word' title='bbox 110 70 125 90'>2</span>
      </span>
      <span class='ocr_line' title='bbox 210 70 250 90'>
        <span class='ocrx_word' title='bbox 210 70 250 90'>سكر</span>
      </span>
    ''';

    expect(parser.parse(hocr), [
      ['الصنف', 'الكمية', 'السعر'],
      ['أرز فاخر', '5', '120'],
      ['سكر', '2', '80'],
    ]);
  });

  test('returns an empty grid when hOCR has no word bounding boxes', () {
    expect(
      parser.parse('<html><body><span class="ocr_line">فاتورة</span></body></html>'),
      isEmpty,
    );
  });

  test('does not split adjacent words inside a cell without a header', () {
    const hocr = '''
      <span class='ocr_line' title='bbox 90 10 190 30'>
        <span class='ocrx_word' title='bbox 100 10 135 30'>أرز</span>
        <span class='ocrx_word' title='bbox 140 10 180 30'>فاخر</span>
      </span>
    ''';
    expect(parser.parse(hocr), [
      ['فاخر أرز'],
    ]);
  });
}
