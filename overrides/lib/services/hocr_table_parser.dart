/// Rebuilds invoice rows from Tesseract hOCR word coordinates.
///
/// Unlike plain OCR text, hOCR keeps each recognized word's bounding box.
/// Words are grouped by vertical position, then separated into cells only when
/// the horizontal gap is substantially larger than an ordinary word gap.
class HocrTableParser {
  const HocrTableParser();

  static final RegExp _spanOpen = RegExp(r'<span\b([^>]*)>', caseSensitive: false);
  static final RegExp _wordClass = RegExp(r'\bocrx_word\b', caseSensitive: false);
  static final RegExp _title = RegExp(
    r'''\btitle\s*=\s*["']([^"']*)["']''',
    caseSensitive: false,
  );
  static final RegExp _bbox = RegExp(
    r'\bbbox\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)',
    caseSensitive: false,
  );
  static final RegExp _tag = RegExp(r'<[^>]+>');
  static final RegExp _spaces = RegExp(r'\s+');

  List<List<String>> parse(String hocr) {
    final words = _readWords(hocr);
    if (words.isEmpty) return const <List<String>>[];

    final heights = words.map((word) => word.bottom - word.top).toList()
      ..sort();
    final medianHeight = heights[heights.length ~/ 2].toDouble();
    final lineTolerance = _max(5, medianHeight * 0.62);
    final cellGap = _max(14, medianHeight * 1.35);

    words.sort((a, b) {
      final vertical = a.centerY.compareTo(b.centerY);
      return vertical != 0 ? vertical : b.left.compareTo(a.left);
    });

    final lines = <_HocrLine>[];
    for (final word in words) {
      if (lines.isEmpty ||
          (word.centerY - lines.last.centerY).abs() > lineTolerance) {
        lines.add(_HocrLine()..add(word));
      } else {
        lines.last.add(word);
      }
    }

    final rows = <List<String>>[];
    for (final line in lines) {
      final ordered = line.words.toList()
        ..sort((a, b) => b.centerX.compareTo(a.centerX));
      final cells = <String>[];
      final current = <String>[];

      for (var index = 0; index < ordered.length; index++) {
        final word = ordered[index];
        if (current.isNotEmpty) {
          final previous = ordered[index - 1];
          final gap = previous.left - word.right;
          if (gap > cellGap) {
            cells.add(_joinWords(current));
            current.clear();
          }
        }
        current.add(word.text);
      }
      if (current.isNotEmpty) cells.add(_joinWords(current));
      if (cells.any((cell) => cell.isNotEmpty)) rows.add(cells);
    }

    return rows;
  }

  List<_HocrWord> _readWords(String hocr) {
    final words = <_HocrWord>[];
    for (final opening in _spanOpen.allMatches(hocr)) {
      final attributes = opening.group(1) ?? '';
      if (!_wordClass.hasMatch(attributes)) continue;

      final title = _title.firstMatch(attributes)?.group(1);
      if (title == null) continue;
      final bounds = _bbox.firstMatch(title);
      if (bounds == null) continue;

      final closing = hocr.indexOf('</span>', opening.end);
      if (closing < 0) continue;
      final rawText = hocr.substring(opening.end, closing);
      final text = _decodeText(rawText);
      if (text.isEmpty) continue;

      final left = int.parse(bounds.group(1)!);
      final top = int.parse(bounds.group(2)!);
      final right = int.parse(bounds.group(3)!);
      final bottom = int.parse(bounds.group(4)!);
      if (right <= left || bottom <= top) continue;

      words.add(_HocrWord(
        text: text,
        left: left,
        top: top,
        right: right,
        bottom: bottom,
      ));
    }
    return words;
  }

  String _decodeText(String value) {
    return value
        .replaceAll(_tag, '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('\u00ad', '')
        .replaceAll(_spaces, ' ')
        .trim();
  }

  String _joinWords(List<String> words) => words.join(' ').trim();

  double _max(double a, double b) => a > b ? a : b;
}

class _HocrLine {
  final List<_HocrWord> words = <_HocrWord>[];

  double get centerY =>
      words.fold<double>(0, (sum, word) => sum + word.centerY) / words.length;

  void add(_HocrWord word) => words.add(word);
}

class _HocrWord {
  const _HocrWord({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final int left;
  final int top;
  final int right;
  final int bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}
