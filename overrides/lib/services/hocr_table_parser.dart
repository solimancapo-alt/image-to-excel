/// Rebuilds invoice rows from Tesseract hOCR word coordinates.
///
/// hOCR preserves Tesseract's line grouping and each word's bounding box.
/// Lines are kept intact, words are ordered right-to-left, and wide horizontal
/// gaps are used as conservative hints for cell boundaries.
class HocrTableParser {
  const HocrTableParser();

  static final RegExp _spanOpen =
      RegExp(r'<span\b([^>]*)>', caseSensitive: false);
  static final RegExp _spanToken =
      RegExp(r'</?span\b[^>]*>', caseSensitive: false);
  static final RegExp _lineClass =
      RegExp(r'\bocr_line\b', caseSensitive: false);
  static final RegExp _wordClass =
      RegExp(r'\bocrx_word\b', caseSensitive: false);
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
  static final RegExp _punctuationOnly = RegExp(r'^[|:;,.ـ\-]+$');

  List<List<String>> parse(String hocr) {
    final rows = <List<String>>[];
    for (final opening in _spanOpen.allMatches(hocr)) {
      final attributes = opening.group(1) ?? '';
      if (!_lineClass.hasMatch(attributes)) continue;

      final closing = _findMatchingSpanClose(hocr, opening.end);
      if (closing < 0) continue;

      final lineMarkup = hocr.substring(opening.end, closing);
      final words = _readWords(lineMarkup)
        ..removeWhere((word) => _punctuationOnly.hasMatch(word.text));
      if (words.isEmpty) continue;

      words.sort((a, b) => b.centerX.compareTo(a.centerX));
      final heights = words.map((word) => word.bottom - word.top).toList()
        ..sort();
      final medianHeight = heights[heights.length ~/ 2].toDouble();
      // Arabic words within one cell usually have a small gap. Adjacent
      // invoice columns can be close, so use a deliberately small threshold.
      final cellGap = _max(10, medianHeight * 0.15);

      final cells = <String>[];
      final current = <String>[];
      for (var index = 0; index < words.length; index++) {
        final word = words[index];
        if (current.isNotEmpty) {
          final previous = words[index - 1];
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

  int _findMatchingSpanClose(String source, int start) {
    var depth = 1;
    for (final token in _spanToken.allMatches(source, start)) {
      final value = token.group(0) ?? '';
      if (value.startsWith('</')) {
        depth--;
        if (depth == 0) return token.start;
      } else {
        depth++;
      }
    }
    return -1;
  }

  List<_HocrWord> _readWords(String markup) {
    final words = <_HocrWord>[];
    for (final opening in _spanOpen.allMatches(markup)) {
      final attributes = opening.group(1) ?? '';
      if (!_wordClass.hasMatch(attributes)) continue;

      final title = _title.firstMatch(attributes)?.group(1);
      if (title == null) continue;
      final bounds = _bbox.firstMatch(title);
      if (bounds == null) continue;

      final closing = markup.indexOf('</span>', opening.end);
      if (closing < 0) continue;
      final text = _decodeText(markup.substring(opening.end, closing));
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
}
