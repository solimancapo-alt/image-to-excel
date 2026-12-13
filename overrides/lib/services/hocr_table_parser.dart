/// Rebuilds a table from Tesseract hOCR coordinates.
///
/// When a recognizable header row exists, its cell positions define fixed
/// column boundaries for every row below it. This avoids the old behaviour
/// where each line was split independently and the same column could move
/// from row to row. Output columns are always ordered right-to-left for Arabic.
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

  static const Set<String> _itemHeaders = {
    'الصنف', 'اسم الصنف', 'البيان', 'الوصف', 'المنتج', 'item', 'description',
  };
  static const Set<String> _quantityHeaders = {
    'الكمية', 'الكميه', 'العدد', 'كمية', 'qty', 'quantity',
  };
  static const Set<String> _priceHeaders = {
    'السعر', 'الثمن', 'سعر الوحدة', 'price', 'unit price', 'amount',
  };

  List<List<String>> parse(String hocr) {
    final lines = _readLines(hocr);
    if (lines.isEmpty) return const [];

    final headerIndex = _findTableHeader(lines);
    if (headerIndex >= 0) {
      final fixed = _parseUsingHeader(lines, headerIndex);
      if (fixed.length >= 2) return fixed;
    }

    // Without a reliable header, accept only lines whose two trailing
    // right-to-left cells look numeric (quantity and price). Merge any
    // additional rightmost item words into one item cell. This prevents
    // per-line whitespace gaps from shifting the table columns.
    final inferredRows = <List<String>>[];
    for (final line in lines) {
      final cells = _splitLine(line);
      if (cells.length < 3 || !_hasNumericSuffix(cells)) continue;
      final itemWords = cells.take(cells.length - 2).map((cell) => cell.text);
      inferredRows.add([
        itemWords.join(' ').trim(),
        cells[cells.length - 2].text,
        cells.last.text,
      ]);
    }
    if (inferredRows.length >= 2) {
      return inferredRows;
    }

    // Keep a conservative text fallback for non-tabular layouts. The caller
    // will reject it as a structured table unless its rows are consistent.
    return lines
        .map(_splitLine)
        .where((row) => row.isNotEmpty)
        .map((cells) => cells.map((cell) => cell.text).toList(growable: false))
        .toList(growable: false);
  }

  List<_HocrLine> _readLines(String hocr) {
    final lines = <_HocrLine>[];
    for (final opening in _spanOpen.allMatches(hocr)) {
      final attributes = opening.group(1) ?? '';
      if (!_lineClass.hasMatch(attributes)) continue;
      final closing = _findMatchingSpanClose(hocr, opening.end);
      if (closing < 0) continue;
      final words = _readWords(hocr.substring(opening.end, closing))
        ..removeWhere((word) => _punctuationOnly.hasMatch(word.text));
      if (words.isEmpty) continue;
      lines.add(_HocrLine(words));
    }
    lines.sort((a, b) => a.top.compareTo(b.top));
    return lines;
  }

  int _findTableHeader(List<_HocrLine> lines) {
    for (var i = 0; i < lines.length; i++) {
      final cells = _splitLine(lines[i]);
      final text = cells.map((cell) => _normalize(cell.text)).toSet();
      final hasItem = text.any(_itemHeaders.contains);
      final hasQuantity = text.any(_quantityHeaders.contains);
      final hasPrice = text.any(_priceHeaders.contains);
      if (hasItem && hasQuantity && hasPrice) return i;
    }
    return -1;
  }

  List<List<String>> _parseUsingHeader(
    List<_HocrLine> lines,
    int headerIndex,
  ) {
    final headerLine = lines[headerIndex];
    final headerCells = _splitLine(headerLine);
    if (headerCells.length < 3) return const [];

    // Use the physical bounding boxes of the three header cells to establish
    // stable separators. Header cells are sorted right-to-left.
    final sorted = [...headerCells]
      ..sort((a, b) => b.centerX.compareTo(a.centerX));
    final item = sorted.firstWhere(
      (cell) => _itemHeaders.contains(_normalize(cell.text)),
      orElse: () => sorted[0],
    );
    final quantity = sorted.firstWhere(
      (cell) => _quantityHeaders.contains(_normalize(cell.text)),
      orElse: () => sorted[1],
    );
    final price = sorted.firstWhere(
      (cell) => _priceHeaders.contains(_normalize(cell.text)),
      orElse: () => sorted[2],
    );
    final columns = [item, quantity, price]
      ..sort((a, b) => b.centerX.compareTo(a.centerX));

    // The boundary between neighbouring columns lies in the whitespace gap
    // between their header labels, not at an independently guessed row gap.
    final boundaries = <double>[];
    for (var i = 0; i < columns.length - 1; i++) {
      boundaries.add((columns[i].left + columns[i + 1].right) / 2);
    }

    final rows = <List<String>>[];
    for (var lineIndex = headerIndex; lineIndex < lines.length; lineIndex++) {
      final cells = List<List<_HocrWord>>.generate(3, (_) => []);
      for (final word in lines[lineIndex].words) {
        final x = word.centerX;
        var column = 2;
        if (x >= boundaries[0]) {
          column = 0;
        } else if (x >= boundaries[1]) {
          column = 1;
        }
        cells[column].add(word);
      }
      final row = cells.map(_joinCellWords).toList(growable: false);
      if (row.any((cell) => cell.isNotEmpty)) rows.add(row);
    }
    return rows;
  }

  List<_HocrCell> _splitLine(_HocrLine line) {
    final words = [...line.words]
      ..sort((a, b) => b.centerX.compareTo(a.centerX));
    final heights = words.map((word) => word.bottom - word.top).toList()
      ..sort();
    final medianHeight = heights[heights.length ~/ 2].toDouble();
    final gapThreshold = _max(10, medianHeight * 0.55);
    final cells = <_HocrCell>[];
    var current = <_HocrWord>[];

    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (current.isNotEmpty) {
        final previous = words[i - 1];
        final gap = previous.left - word.right;
        if (gap > gapThreshold) {
          cells.add(_HocrCell(current));
          current = [];
        }
      }
      current.add(word);
    }
    if (current.isNotEmpty) cells.add(_HocrCell(current));
    return cells;
  }

  String _joinCellWords(List<_HocrWord> words) {
    if (words.isEmpty) return '';
    words.sort((a, b) => b.centerX.compareTo(a.centerX));
    return words.map((word) => word.text).join(' ').trim();
  }

  bool _hasNumericSuffix(List<_HocrCell> cells) {
    if (cells.length < 3) return false;
    final quantity = _normalizeNumber(cells[cells.length - 2].text);
    final price = _normalizeNumber(cells.last.text);
    return _isNumericCell(quantity) && _isNumericCell(price);
  }

  String _normalizeNumber(String value) => value
      .replaceAll('٬', ',')
      .replaceAll('٫', '.')
      .replaceAllMapped(RegExp(r'[٠-٩]'), (match) =>
          String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0x0660 + 0x30))
      .replaceAllMapped(RegExp(r'[۰-۹]'), (match) =>
          String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0x06F0 + 0x30))
      .replaceAll(RegExp(r'[^0-9+\-.,]'), '')
      .trim();

  static final RegExp _numericCell = RegExp(r'^[+\-]?[0-9][0-9, .]*');

  String _normalize(String value) => value
      .replaceAll(RegExp(r'[:：،,]'), '')
      .replaceAll(_spaces, ' ')
      .trim()
      .toLowerCase();

  bool _isNumericCell(String value) {
    final match = _numericCell.firstMatch(value);
    return match != null && match.group(0) == value;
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

  String _decodeText(String value) => value
      .replaceAll(_tag, '')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('­', '')
      .replaceAll(_spaces, ' ')
      .trim();

  double _max(double a, double b) => a > b ? a : b;
}

class _HocrLine {
  _HocrLine(this.words);
  final List<_HocrWord> words;
  int get top => words.map((word) => word.top).reduce((a, b) => a < b ? a : b);
  int get bottom => words.map((word) => word.bottom).reduce((a, b) => a > b ? a : b);
}

class _HocrCell {
  _HocrCell(this.words);
  final List<_HocrWord> words;
  int get left => words.map((word) => word.left).reduce((a, b) => a < b ? a : b);
  int get right => words.map((word) => word.right).reduce((a, b) => a > b ? a : b);
  double get centerX => (left + right) / 2;
  String get text => words.map((word) => word.text).join(' ').trim();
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
});

  String _normalize(String value) => value
      .replaceAll(RegExp(r'[:：،,]'), '')
      .replaceAll(_spaces, ' ')
      .trim()
      .toLowerCase();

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

  String _decodeText(String value) => value
      .replaceAll(_tag, '')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('­', '')
      .replaceAll(_spaces, ' ')
      .trim();

  double _max(double a, double b) => a > b ? a : b;
}

class _HocrLine {
  _HocrLine(this.words);
  final List<_HocrWord> words;
  int get top => words.map((word) => word.top).reduce((a, b) => a < b ? a : b);
  int get bottom => words.map((word) => word.bottom).reduce((a, b) => a > b ? a : b);
}

class _HocrCell {
  _HocrCell(this.words);
  final List<_HocrWord> words;
  int get left => words.map((word) => word.left).reduce((a, b) => a < b ? a : b);
  int get right => words.map((word) => word.right).reduce((a, b) => a > b ? a : b);
  double get centerX => (left + right) / 2;
  String get text => words.map((word) => word.text).join(' ').trim();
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