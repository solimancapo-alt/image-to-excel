/// Selects the strongest OCR hypothesis for an isolated table cell.
class OcrCellTextSelector {
  const OcrCellTextSelector();

  static final RegExp _arabic = RegExp(r'[\u0621-\u064A\u066E-\u06D3\u06FA-\u06FC\u0750-\u077F\u08A0-\u08FF]');
  static final RegExp _digits = RegExp(r'[0-9٠-٩۰-۹]');
  static final RegExp _latin = RegExp(r'[A-Za-z]');
  static final RegExp _directionMarks = RegExp(r'[\u200E\u200F\u202A-\u202E]');
  static final RegExp _arabicTextOnly = RegExp(r'[^\u0621-\u064A\u066E-\u06D3\u06FA-\u06FC\u0750-\u077F\u08A0-\u08FF\s]');

  String select({
    required String combined,
    required String sparse,
    required String arabic,
    required String arabicSparse,
    required String english,
    String arabicLine = '',
    String englishLine = '',
    String arabicAuto = '',
    String arabicAdaptive = '',
  }) {
    final candidates = [combined, sparse, arabic, arabicSparse, arabicLine, arabicAuto, arabicAdaptive]
        .map(_clean)
        .where((value) => _count(_arabic, value) >= 2)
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
      final confirmedDigits = _confirmedDigits(_clean(combined), _clean(english));
      return confirmedDigits.isEmpty ? best : '$best $confirmedDigits';
    }

    final englishText = _clean(english);
    final englishLineText = _clean(englishLine);

    if (_count(_digits, englishLineText) > _count(_digits, englishText) &&
        _isNumericOnly(englishLineText)) {
      return _normalizeNumericToken(englishLineText);
    }

    final nonEnglishNumeric = [
      combined,
      sparse,
      arabic,
      arabicSparse,
      arabicLine,
    ].map(_clean).where(_isNumericOnly).toList();
    final normalizedEnglish = _normalizeNumericToken(englishText);
    final englishHasNonZero = normalizedEnglish.split('').any(
      (character) => '123456789'.contains(character),
    );
    if (_isNumericOnly(englishText) &&
        englishHasNonZero &&
        nonEnglishNumeric.isNotEmpty &&
        nonEnglishNumeric.every(
          (value) => _allZeros(_normalizeNumericToken(value)),
        )) {
      return normalizedEnglish;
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

    if (englishText.isNotEmpty) return englishText;
    final combinedText = _clean(combined);
    if (combinedText.isNotEmpty) return combinedText;
    final sparseText = _clean(sparse);
    if (sparseText.isNotEmpty) return sparseText;
    return _clean(arabic);
  }

  String _clean(String value) => value
      .replaceAll(_directionMarks, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String _arabicOnly(String value) => value
      .replaceAll(_arabicTextOnly, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  int _arabicScore(String value) {
    final letters = _count(_arabic, value);
    final words = value.split(' ').where((word) => word.isNotEmpty).length;
    final digits = _count(_digits, value);
    final latin = _count(_latin, value);
    final fragmentationPenalty = words > 2 ? (words - 2) * 30 : 0;
    return letters * 2 + words * 7 - digits * 8 - latin * 8 - fragmentationPenalty;
  }

  bool _isNumericOnly(String value) =>
      RegExp(r'^[0-9٠-٩۰-۹][0-9٠-٩۰-۹,٬.٫]*$').hasMatch(value.trim());

  bool _allZeros(String value) =>
      value.isNotEmpty && value.split('').every((character) => character == '0');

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
      final firstA = hypotheses.indexWhere((value) =>
          _isNumericOnly(_clean(value)) &&
          _normalizeNumericToken(_clean(value)) == a);
      final firstB = hypotheses.indexWhere((value) =>
          _isNumericOnly(_clean(value)) &&
          _normalizeNumericToken(_clean(value)) == b);
      return firstA.compareTo(firstB);
    });
    return tokens.first;
  }

  String _confirmedDigits(String combined, String english) {
    // Normalize Arabic-Indic and Western digits before corroborating tokens.
    final combinedTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(combined)
        .map((match) => _normalizeNumericToken(match.group(0)!))
        .toSet();
    final englishTokens = RegExp(r'[0-9٠-٩۰-۹]+')
        .allMatches(english)
        .map((match) => _normalizeNumericToken(match.group(0)!))
        .toSet();
    final confirmed = combinedTokens.intersection(englishTokens).toList();
    return confirmed.join(' ');
  }

  int _consensusScore(String candidate, List<String> candidates) =>
      candidates.where((value) => value == candidate).length;

  int _count(RegExp expression, String value) =>
      expression.allMatches(value).length;
}
