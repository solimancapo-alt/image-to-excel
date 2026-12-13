import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/hocr_table_parser.dart';

void main() {
  const parser = HocrTableParser();

  test('keeps Arabic invoice item, quantity and price in fixed columns', () {
    final rows = parser.parse(_invoiceHocr());

    expect(rows, [
      ['الصنف', 'الكمية', 'السعر'],
      ['أرز فاخر', '5', '120'],
      ['سكر أبيض', '2', '80'],
      ['زيت نباتي', '1', '150'],
      ['مكرونة', '3', '90'],
      ['شاي', '1', '100'],
    ]);
  });
}

String _invoiceHocr() {
  final lines = <String>[];
  var lineNumber = 0;

  void addLine(int top, List<_Word> words) {
    lineNumber++;
    final markup = words.map((word) {
      return '<span class="ocrx_word" title="bbox ${word.left} $top ${word.right} ${top + 28}; x_wconf 95">${word.text}</span>';
    }).join(' ');
    lines.add('<span class="ocr_line" id="line_$lineNumber" title="bbox 80 $top 1000 ${top + 28}">$markup</span>');
  }

  addLine(100, [
    _Word('السعر', 110, 205),
    _Word('الكمية', 440, 560),
    _Word('الصنف', 820, 940),
  ]);

  final items = [
    ['أرز', 'فاخر', '5', '120'],
    ['سكر', 'أبيض', '2', '80'],
    ['زيت', 'نباتي', '1', '150'],
    ['مكرونة', '', '3', '90'],
    ['شاي', '', '1', '100'],
  ];
  for (var index = 0; index < items.length; index++) {
    final rowTop = 160 + index * 60;
    final itemWords = items[index].take(2).where((value) => value.isNotEmpty).toList();
    final itemMarkup = <_Word>[];
    if (itemWords.length == 2) {
      // Arabic reading order starts at the rightmost word.
      itemMarkup.add(_Word(itemWords[0], 880, 940));
      itemMarkup.add(_Word(itemWords[1], 820, 875));
    } else {
      itemMarkup.add(_Word(itemWords.first, 820, 940));
    }
    addLine(rowTop, [
      _Word(items[index][3], 110, 205),
      _Word(items[index][2], 465, 535),
      ...itemMarkup,
    ]);
  }
  return '<html><body>${lines.join()}</body></html>';
}

class _Word {
  const _Word(this.text, this.left, this.right);
  final String text;
  final int left;
  final int right;
}
