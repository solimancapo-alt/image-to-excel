/// Selects the strongest OCR hypothesis for an isolated table cell.
///
/// Arabic item cells and Western-digit cells are scored separately. Arabic
/// hypotheses are compared by readable Arabic word structure, not raw output
/// length (which often rewards PSM 13's decorative-glyph hallucinations).
class OcrCellTextSelector {
  const OcrCellTextSelector();

  static final RegExp _arabic = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _digits = RegExp(r'[0-9٠-٩۰-۹]');
  static final RegExp _latin = RegExp(r'[A-Za-z]');
  static final RegExp _directionMarks = RegExp(r'[\u200E\u200F\u202A-\u202E]');
  static final RegExp _arabicTextOnly = RegExp(r'[^\u0600-\u06FF\s]');

  String select({
    required String combined,
    required String sparse,
    required String arabic,
    required String arabicSparse,
    required String english,
    String arabicLine = '',
    String englishLine = '',
  }) {
    final candidates = [combined, sparse, arabic, arabicSparse]
        .followedBy([arabicLine])
        .map(_clean)
        .where((value) => _count(_arabic, value) > 0)
        .map(_arabicOnly)
        .where((value) => value.isNotEmpty)
        .toList(growable: false);

    if (candidates.isNotEmpty) {
      var best = candidates.first;
      var bestScore = _arabicScore(best) + _consensusScore(best, candidates) * 12;
      for (final candidate in candidates.skip(1)) {
        final score = _arabicScore(candidate) + _consensusScore(candidate, candidates) * 12;
        if (score > bestScore) {
          best = candidate;
          bestScore = score;
        }
      }
      // Preserve a numeric token only when the mixed-language pass saw it in
      // the same Arabic cell AND the independent English pass confirms it.
      // This keeps valid combined cells such as "زيت 150" intact without
      // reintroducing PSM 13's uncorroborated trailing-zero hallucinations.
      final combinedText = _clean(combined);
      final englishText = _clean(english);
      final confirmedDigits = _confirmedDigits(combinedText, englishText);
      return confirmedDigits.isEmpty ? best : '$best $confirmedDigits';
    }

    // Quantity and price cells are best handled by the English model.
    final englishText = _clean(english);
    final englishLineText = _clean(englishLine);
    // A line-mode pass can recover a truncated number (for example 12 -> 120).
    // Otherwise vote across independent OCR passes instead of preferring English
    // merely because it returned the same number of digits.
    if (_count(_digits, englishLineText) > _count(_digits, englishText) &&
        _isNumericOnly(englishLineText)) {
      return _normalizeNumericToken(englishLineText);
    }
    final numeric = _selectNumericHypothesis([
      combined,
      sparse,
      arabic,
      arabicSparse,
      english,
      arabicLine,
      englishLine,
    ]);
    if (numeric != null) return numeric;

    final selectedEnglish = englishText;
    final combinedText = _clean(combined);
    if (selectedEnglish.isNotEmpty && combinedText.isEmpty) {
      return selectedEnglish;
    }
    if (combinedText.isNotEmpty) return combinedText;
    final sparseText = _clean(sparse);
    if (sparseText.isNotEmpty) return sparseText;
    final arabicText = _clean(arabic);
    if (arabicText.isNotEmpty) return arabicText;
    return selectedEnglish;
  }

  String _clean(String value) => value
      .replaceAll(_directionMarks, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // Arabic item cells should not retain PSM 13's frequent trailing zeroes or
  // Latin look-alikes. Numeric-only cells never enter this branch.
  String _arabicOnly(String value) => value
      .replaceAll(_arabicTextOnly, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  int _arabicScore(String value) {
    final letters = _count(_arabic, value);
    final words = value.split(' ').where((word) => word.isNotEmpty).length;
    final digits = _count(_digits, value);
    final latin = _count(_latin, value);
    // Prefer compact, coherent item labels; penalize fragmented hallucinations.
    final fragmentationPenalty = words > 2 ? (words - 2) * 30 : 0;
    return letters * 2 + words * 7 - digits * 8 - latin * 8 - fragmentationPenalty;
  }

  bool _isNumericOnly(String value) =>
      RegExp(r'^[0-9٠-٩۰-۹][0-9٠-٩۰-۹,٬.٫]*
    final combinedTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(combined)
        .map((match) => match.group(0)!)
        .toSet();
    final englishTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(english)
        .map((match) => match.group(0)!)
        .toSet();
    final confirmed = combinedTokens.intersection(englishTokens).toList();
    return confirmed.join(' ');
  }

  int _consensusScore(String candidate, List<String> candidates) =>
      candidates.where((value) => value == candidate).length;

  int _count(RegExp expression, String value) =>
      expression.allMatches(value).length;
}
).hasMatch(value.trim());

  String _normalizeNumericToken(String value) => value
      .replaceAllMapped(RegExp(r'[٠-٩]'), (match) =>
          String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0x0660 + 0x30))
      .replaceAllMapped(RegExp(r'[۰-۹]'), (match) =>
          String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0x06F0 + 0x30))
      .replaceAll('٬', ',')
      .replaceAll('٫', '.');

  String? _selectNumericHypothesis(List<String> hypotheses) {
    final tokens = <String>[];
    for (final hypothesis in hypotheses) {
      final cleaned = _clean(hypothesis);
      if (_isNumericOnly(cleaned)) {
        tokens.add(_normalizeNumericToken(cleaned));
      }
    }
    if (tokens.isEmpty) return null;

    final counts = <String, int>{};
    for (final token in tokens) {
      counts[token] = (counts[token] ?? 0) + 1;
    }
    tokens.sort((a, b) {
      final byConsensus = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      if (byConsensus != 0) return byConsensus;
      // Stable tie-break: keep the first high-level mixed OCR result.
      return hypotheses.indexWhere((value) =>
          _isNumericOnly(_clean(value)) &&
          _normalizeNumericToken(_clean(value)) == a)
          .compareTo(hypotheses.indexWhere((value) =>
          _isNumericOnly(_clean(value)) &&
          _normalizeNumericToken(_clean(value)) == b));
    });
    return tokens.first;
  }

  String _confirmedDigits(String combined, String english) {
    final combinedTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(combined)
        .map((match) => match.group(0)!)
        .toSet();
    final englishTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(english)
        .map((match) => match.group(0)!)
        .toSet();
    final confirmed = combinedTokens.intersection(englishTokens).toList();
    return confirmed.join(' ');
  }

  int _consensusScore(String candidate, List<String> candidates) =>
      candidates.where((value) => value == candidate).length;

  int _count(RegExp expression, String value) =>
      expression.allMatches(value).length;
}
