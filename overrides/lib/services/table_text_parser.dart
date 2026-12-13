/// Converts OCR text into a conservative, editable grid.
///
/// Plain-text OCR does not expose word coordinates. This parser therefore
/// prefers explicit separators, then repeated spacing and known invoice
/// headers, and finally a numeric tail. Ambiguous prose stays in one cell.
class TableTextParser {
  const TableTextParser();

  static const List<String> _headerLabels = <String>[
    'سعر الوحدة', 'اسم الصنف', 'رقم الفاتورة', 'الإجمالي', 'الاجمالي',
    'المجموع', 'الكمية', 'الكميه', 'الوصف', 'البيان', 'الصنف', 'المنتج',
    'العدد', 'السعر', 'الخصم', 'التاريخ', 'رقم', 'quantity', 'unit price',
    'total', 'amount', 'price', 'item', 'description', 'date', 'qty',
  ];

  static const Set<String> _currencyTokens = <String>{
    'ج.م', 'ج م', 'جم', 'جنيه', 'جنيهات', 'egp', 'le', 'ر.س', 'رس',
  };

  List<List<String>> parse(String text) {
    final normalized = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00a0', ' ');
    final rows = <List<String>>[];

    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final cells = _splitExplicit(line) ??
          _splitKnownHeader(line) ??
          _splitNumericTail(line) ??
          <String>[line];
      final cleaned = cells.map((cell) => cell.trim()).toList();
      if (cleaned.any((cell) => cell.isNotEmpty)) rows.add(cleaned);
    }
    return rows;
  }

  List<String>? _splitExplicit(String line) {
    if (line.contains('\t') || line.contains('|')) {
      return line
          .replaceAll(RegExp(r'^\|+|\|+$'), '')
          .split(RegExp(r'\t+|\s*\|\s*'));
    }
    if (RegExp(r'\s{2,}').hasMatch(line)) {
      return line.split(RegExp(r'\s{2,}'));
    }
    return null;
  }

  List<String>? _splitKnownHeader(String line) {
    final labels = [..._headerLabels]
      ..sort((a, b) => b.length.compareTo(a.length));
    final escaped = labels.map(RegExp.escape).join('|');
    final expression = RegExp(
      r'(?<!\S)(' + escaped + r')(?=\s|$)',
      caseSensitive: false,
    );
    final matches = expression.allMatches(line).toList();
    if (matches.length < 2) return null;

    final cells = <String>[];
    final prefix = line.substring(0, matches.first.start).trim();
    if (prefix.isNotEmpty) cells.add(prefix);

    for (var index = 0; index < matches.length; index++) {
      final start = matches[index].start;
      final end = index + 1 < matches.length
          ? matches[index + 1].start
          : line.length;
      final cell = line.substring(start, end).trim();
      if (cell.isNotEmpty) cells.add(cell);
    }
    return cells.length >= 2 ? cells : null;
  }

  List<String>? _splitNumericTail(String line) {
    final tokens = line.split(RegExp(r'\s+'));
    if (tokens.length < 3) return null;

    var cursor = tokens.length;
    final tail = <String>[];

    while (cursor > 0) {
      final token = tokens[cursor - 1];
      if (_isNumericCell(token)) {
        tail.insert(0, token);
        cursor--;
        continue;
      }

      if (_currencyTokens.contains(token.toLowerCase()) &&
          cursor >= 2 &&
          _isNumericCell(tokens[cursor - 2])) {
        tail.insert(0, '\${tokens[cursor - 2]} $token');
        cursor -= 2;
        continue;
      }
      break;
    }

    if (tail.length < 2 || cursor == 0) return null;
    final description = tokens.take(cursor).join(' ').trim();
    if (description.isEmpty) return null;
    return <String>[description, ...tail];
  }

  bool _isNumericCell(String value) {
    final normalized = value
        .replaceAll('٠', '0').replaceAll('١', '1').replaceAll('٢', '2')
        .replaceAll('٣', '3').replaceAll('٤', '4').replaceAll('٥', '5')
        .replaceAll('٦', '6').replaceAll('٧', '7').replaceAll('٨', '8')
        .replaceAll('٩', '9').replaceAll('۰', '0').replaceAll('۱', '1')
        .replaceAll('۲', '2').replaceAll('۳', '3').replaceAll('۴', '4')
        .replaceAll('۵', '5').replaceAll('۶', '6').replaceAll('۷', '7')
        .replaceAll('۸', '8').replaceAll('۹', '9');
    return RegExp(
      r'^[+\-]?[0-9][0-9,٬.٫]*(?:ج\.?م|EGP|LE|ر\.?س)?$',
      caseSensitive: false,
    ).hasMatch(normalized);
  }
}
