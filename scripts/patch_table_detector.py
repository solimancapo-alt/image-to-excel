from pathlib import Path

path = Path("lib/services/table_structure_detector.dart")
source = path.read_text(encoding="utf-8")

old_block = """  final horizontal = _lineRuns(analysis, horizontal: true);
  final vertical = _lineRuns(analysis, horizontal: false);
  if (horizontal.length < 2 || vertical.length < 2) return null;

  final selectedHorizontal = tableSpan?.lines ?? horizontal;
  final top = selectedHorizontal.first.start;
  final bottom = selectedHorizontal.last.end;
  final left = vertical.first.start;
  final right = vertical.last.end;
"""
new_block = """  final horizontal = _lineRuns(analysis, horizontal: true);
  final vertical = _lineRuns(analysis, horizontal: false);
  if (horizontal.length < 2 || vertical.length < 2) return null;

  // A page border can be stronger than the table border, while a blue or
  // anti-aliased table edge may fall just below the full-height threshold.
  // Repeated horizontal rules reveal the table's true left/right extent.
  final tableSpan = _dominantHorizontalSpan(analysis, horizontal);
  final selectedVertical = <_LineRun>[];
  if (tableSpan != null) {
    selectedVertical.add(_LineRun(tableSpan.left, tableSpan.left + 1, 1));
    for (final line in vertical) {
      final center = (line.start + line.end) / 2;
      if (center > tableSpan.left + 2 && center < tableSpan.right - 2) {
        selectedVertical.add(line);
      }
    }
    selectedVertical.add(_LineRun(tableSpan.right - 1, tableSpan.right, 1));
    selectedVertical.sort((a, b) => a.start.compareTo(b.start));
  } else {
    selectedVertical.addAll(vertical);
  }
  if (selectedVertical.length < 2) return null;

  final top = horizontal.first.start;
  final bottom = horizontal.last.end;
  final left = selectedVertical.first.start;
  final right = selectedVertical.last.end;
"""
if old_block not in source:
    raise SystemExit("Table detector anchor not found; no changes made.")
source = source.replace(old_block, new_block, 1)
source = source.replace(
    """  final verticalBoundaries = vertical
      .map((line) => ((line.start + line.end) / 2) / analysis.width)
      .toList(growable: false);
""",
    """  final verticalBoundaries = selectedVertical
      .map((line) => ((line.start + line.end) / 2) / analysis.width)
      .toList(growable: false);
""",
    1,
)
helper = """
_HorizontalSpan? _dominantHorizontalSpan(
  img.Image image,
  List<_LineRun> horizontalLines,
) {
  final spans = <_HorizontalSpan>[];
  for (final line in horizontalLines) {
    final y = ((line.start + line.end) / 2).floor().clamp(0, image.height - 1);
    var left = -1;
    var right = -1;
    for (var x = 0; x < image.width; x++) {
      final pixel = image.getPixel(x, y);
      final luminance = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
      if (luminance < 125) {
        if (left < 0) left = x;
        right = x;
      }
    }
    if (left >= 0 && right - left >= image.width * 0.20) {
      spans.add(_HorizontalSpan(left, right + 1, line));
    }
  }
  if (spans.length < 3) return null;

  final tolerance = (image.width * 0.012).round().clamp(3, 12);
  List<_HorizontalSpan> bestGroup = const [];
  for (final candidate in spans) {
    final group = spans.where((span) =>
      (span.left - candidate.left).abs() <= tolerance &&
      (span.right - candidate.right).abs() <= tolerance
    ).toList();
    if (group.length > bestGroup.length) bestGroup = group;
  }
  if (bestGroup.length < 3) return null;

  final lefts = bestGroup.map((span) => span.left).toList()..sort();
  final rights = bestGroup.map((span) => span.right).toList()..sort();
  final left = lefts[lefts.length ~/ 2];
  final right = rights[rights.length ~/ 2];
  final selectedLines = bestGroup.map((span) => span.line!).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  return _HorizontalSpan(left, right, null, selectedLines);
}

class _HorizontalSpan {
  const _HorizontalSpan(this.left, this.right, this.line, [this.lines = const []]);
  final int left;
  final int right;
  final _LineRun? line;
  final List<_LineRun> lines;
}

"""
marker = "class _LineRun {"
if marker not in source:
    raise SystemExit("Line-run declaration anchor not found; no changes made.")
source = source.replace(marker, helper + marker, 1)
path.write_text(source, encoding="utf-8")
print("Updated table detection to infer table edges from repeated horizontal rules.")
