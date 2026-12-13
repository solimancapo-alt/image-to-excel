/// Selects the best OCR pass for an isolated table cell.
///
/// Arabic labels and numeric cells benefit from different language models:
/// the Arabic model avoids dropping Arabic glyphs, while the English model is
/// substantially more reliable for Western digits in many invoice fonts.
class OcrCellTextSelector {
  const OcrCellTextSelector();

  static final RegExp _arabic = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _digits = RegExp(r'[0-9٠-٩۰-۹]');
  static final RegExp _directionMarks = RegExp(r'[\u200E\u200F\u202A-\u202E]');

  String select({
    required String combined,
    required String sparse,
    required String arabic,
    required String arabicSparse,
    required String english,
  }) {
    final both = _clean(combined);
    final sparseText = _clean(sparse);
    final arabicText = _clean(arabic);
    final arabicSparseText = _clean(arabicSparse);
    final englishText = _clean(english);

    final combinedArabic = _count(_arabic, both);
    final sparseArabic = _count(_arabic, sparseText);
    final arabicLetters = _count(_arabic, arabicText);
    final sparseArabicLetters = _count(_arabic, arabicSparseText);

    // When the cell is Arabic text, prefer a result actually recognized as
    // Arabic rather than a longer Latin-looking hallucination.
    if (arabicLetters > 0 || sparseArabicLetters > 0) {
      final bestArabic = sparseArabicLetters > arabicLetters
          ? arabicSparseText
          : arabicText;
      final bestArabicCount = sparseArabicLetters > arabicLetters
          ? sparseArabicLetters
          : arabicLetters;
      if (combinedArabic >= bestArabicCount && _count(_digits, both) > 0) {
        return both;
      }
      if (sparseArabic > bestArabicCount && sparseText.length > bestArabic.length) {
        return sparseText;
      }
      return bestArabic;
    }

    // Numeric-only cells should use the English model, which recognizes
    // Western invoice digits more reliably than the mixed Arabic model.
    final englishDigits = _count(_digits, englishText);
    if (englishDigits > 0 && _count(_arabic, both) == 0) {
      final combinedDigits = _count(_digits, both);
      return englishDigits >= combinedDigits ? englishText : both;
    }

    if (both.isNotEmpty) return both;
    if (sparseText.isNotEmpty) return sparseText;
    if (arabicText.isNotEmpty) return arabicText;
    return englishText;
  }

  String _clean(String value) =>
      value.replaceAll(_directionMarks, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  int _count(RegExp expression, String value) =>
      expression.allMatches(value).length;
}
