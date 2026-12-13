from pathlib import Path

home = Path("lib/screens/home_screen.dart")
if not home.is_file():
    raise SystemExit("lib/screens/home_screen.dart was not found.")

source = home.read_text(encoding="utf-8")
old_call = """final text = await _ocrService.extractText(ocrPath);
            final rows = _ocrService.toRows(text);"""
new_call = """final rows = await _extractRows(ocrPath);"""

count = source.count(old_call)
if count != 2:
    raise SystemExit(
        "Expected exactly two image/PDF OCR call sites; "
        f"found {count}. Refusing to patch an unexpected source layout."
    )
source = source.replace(old_call, new_call)

anchor = "  Future<void> _extractAndExport() async {"
if source.count(anchor) != 1:
    raise SystemExit("Could not uniquely locate _extractAndExport().")

helper = """  /// Prefer geometry-aware table extraction. Plain-text OCR is only the
  /// final fallback because whitespace cannot reliably preserve columns.
  Future<List<List<String>>> _extractRows(String imagePath) async {
    try {
      final structured = await _ocrService.extractStructuredRows(imagePath);
      if (_hasMultipleColumns(structured)) return structured!;
    } catch (error) {
      debugPrint('Structured table OCR failed; trying hOCR: $error');
    }

    try {
      final layout = await _ocrService.extractLayoutRows(imagePath);
      if (_hasMultipleColumns(layout)) return layout!;
    } catch (error) {
      debugPrint('hOCR table reconstruction failed; using plain OCR: $error');
    }

    final text = await _ocrService.extractText(imagePath);
    return _ocrService.toRows(text);
  }

  bool _hasMultipleColumns(List<List<String>>? rows) {
    if (rows == null || rows.length < 2) return false;
    final widest = rows.fold<int>(
      0,
      (current, row) => row.length > current ? row.length : current,
    );
    final populatedCells = rows.fold<int>(
      0,
      (count, row) => count + row.where((cell) => cell.trim().isNotEmpty).length,
    );
    return widest >= 2 && populatedCells >= 4;
  }

"""
source = source.replace(anchor, helper + anchor)
home.write_text(source, encoding="utf-8")
print("Connected structured-cell OCR and hOCR extraction to image and PDF imports.")
