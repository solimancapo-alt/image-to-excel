from pathlib import Path

path = Path("lib/services/table_structure_detector.dart")
source = path.read_text(encoding="utf-8")

old_block = """  final horizontal = _lineRuns(analysis, horizontal: true);
  final vertical = _lineRuns(analysis, horizontal: false);
  if (horizontal.length < 2 || vertical.length < 2) return null;

  final top = horizontal.first.start;
  final bottom = horizontal.last.end;
  final left = vertical.first.start;
  final right = vertical.last.end;
"""
new_block = """  final horizontal = _lineRuns(analysis, horizontal: true);
  final vertical = _lineRuns(analysis, horizontal: false);
  if (horizontal.length < 2 || vertical.length < 2) return null;

  // Repeated horizontal rules reveal the actual table extent and keep a
  // decorative page frame from being mistaken for the table's outer cells.
  final tableSpan = _dominantHorizontalSpan(analysis, horizontal);
  final selectedHorizontal = tableSpan?.lines ?? horizontal;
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
  if (selectedVertical.length < 2 || selectedHorizontal.length < 2) return null;

  final top = selectedHorizontal.first.start;
  final bottom = selectedHorizontal.last.end;
  final left = selectedVertical.first.start;
  final right = selectedVertical.last.end;
"""
if old_block not in source:
    raise SystemExit("Table detector anchor not found; no changes made.")
source = source.replace(old_block, new_block, 1)

old_run = "      if (count >= 1) runs.add(_LineRun(start, end + 1, strength / count));"
new_run = """      if (count >= 1) {
        final coverage = strength / count;
        if (horizontal && count > 10) {
          // A filled header band is an area, not one boundary.
          runs.add(_LineRun(start, start + 1, coverage));
          runs.add(_LineRun(end, end + 1, coverage));
        } else {
          runs.add(_LineRun(start, end + 1, coverage));
        }
      }"""
if old_run not in source:
    raise SystemExit("Wide horizontal band anchor not found.")
source = source.replace(old_run, new_run, 1)

old_run = "      if (count >= 1) runs.add(_LineRun(start, end + 1, strength / count));"
new_run = """      if (count >= 1) {
        final coverage = strength / count;
        if (horizontal && count > 10) {
          // A filled header band is an area, not one boundary.
          runs.add(_LineRun(start, start + 1, coverage));
          runs.add(_LineRun(end, end + 1, coverage));
        } else {
          runs.add(_LineRun(start, end + 1, coverage));
        }
      }"""
if old_run not in source:
    raise SystemExit("Wide horizontal band anchor not found.")
source = source.replace(old_run, new_run, 1)

old_vertical = """  final verticalBoundaries = vertical
      .map((line) => ((line.start + line.end) / 2) / analysis.width)
      .toList(growable: false);
"""
new_vertical = """  final verticalBoundaries = selectedVertical
      .map((line) => ((line.start + line.end) / 2) / analysis.width)
      .toList(growable: false);
"""
if old_vertical not in source:
    raise SystemExit("Vertical boundary anchor not found; no changes made.")
source = source.replace(old_vertical, new_vertical, 1)

old_horizontal = """  final horizontalBoundaries = horizontal
      .map((line) => ((line.start + line.end) / 2) / analysis.height)
      .toList(growable: false);
"""
new_horizontal = """  final horizontalBoundaries = selectedHorizontal
      .map((line) => ((line.start + line.end) / 2) / analysis.height)
      .toList(growable: false);
"""
if old_horizontal not in source:
    raise SystemExit("Horizontal boundary anchor not found; no changes made.")
source = source.replace(old_horizontal, new_horizontal, 1)

source = source.replace(
    "    horizontalLineCount: horizontal.length,",
    "    horizontalLineCount: selectedHorizontal.length,",
    1,
)

helper = """
_HorizontalSpan? _dominantHorizontalSpan(
  img.Image image,
  List<_LineRun> horizontalLines,
) {
  final spans = <_HorizontalSpan>[];
  for (final line in horizontalLines) {
    // Scan a narrow band, not one row: photographed receipts are often
    // slightly skewed and a single scanline can miss the pale blue rule.
    final bandTop = (line.start - 2).clamp(0, image.height - 1);
    final bandBottom = (line.end + 2).clamp(bandTop + 1, image.height);
    var runStart = -1;
    var longestStart = -1;
    var longestEnd = -1;
    for (var x = 0; x <= image.width; x++) {
      var hasInk = false;
      if (x < image.width) {
        for (var y = bandTop; y < bandBottom; y++) {
          final pixel = image.getPixel(x, y);
          final luminance = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
          if (luminance < 125) {
            hasInk = true;
            break;
          }
        }
      }
      if (hasInk) {
        if (runStart < 0) runStart = x;
      } else if (runStart >= 0) {
        if (x - runStart > longestEnd - longestStart) {
          longestStart = runStart;
          longestEnd = x;
        }
        runStart = -1;
      }
    }
    if (longestStart >= 0 && longestEnd - longestStart >= image.width * 0.20) {
      spans.add(_HorizontalSpan(longestStart, longestEnd, line));
    }
  }
  if (spans.length < 3) return null;

  // The filled header's top edge can be partly washed out in a photo.
  // Allow a wider left-edge tolerance while keeping the right edge tight.
  final leftTolerance = (image.width * 0.15).round();
  final rightTolerance = (image.width * 0.03).round().clamp(4, 24);
  List<_HorizontalSpan> bestGroup = const [];
  for (final candidate in spans) {
    final group = spans.where((span) =>
      (span.left - candidate.left).abs() <= leftTolerance &&
      (span.right - candidate.right).abs() <= rightTolerance
    ).toList();
    if (group.length > bestGroup.length) bestGroup = group;
  }
  if (bestGroup.length < 3) return null;

  // Exclude unrelated headings with a similar width: real table rules form
  // a dense sequence with approximately regular vertical spacing.
  final ordered = [...bestGroup]
    ..sort((a, b) => a.line!.start.compareTo(b.line!.start));
  final gaps = <int>[
    for (var i = 1; i < ordered.length; i++)
      ordered[i].line!.start - ordered[i - 1].line!.start,
  ]..sort();
  final medianGap = gaps[gaps.length ~/ 2];
  final maxGap = medianGap * 1.8 + 4;
  List<_HorizontalSpan> bestSequence = [];
  var sequence = <_HorizontalSpan>[];
  for (final span in ordered) {
    if (sequence.isNotEmpty &&
        span.line!.start - sequence.last.line!.start > maxGap) {
      if (sequence.length > bestSequence.length) bestSequence = sequence;
      sequence = [];
    }
    sequence.add(span);
  }
  if (sequence.length > bestSequence.length) bestSequence = sequence;
  if (bestSequence.length < 3) return null;

  final lefts = bestSequence.map((span) => span.left).toList()..sort();
  final rights = bestSequence.map((span) => span.right).toList()..sort();
  final left = lefts[lefts.length ~/ 2];
  final right = rights[rights.length ~/ 2];
  final selectedLines = bestSequence.map((span) => span.line!).toList()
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
print("Updated table detection to isolate repeated invoice grid rules.")
