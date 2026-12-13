import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import 'image_crop_service.dart';
import 'table_structure_detector.dart';
import 'table_text_parser.dart';
import 'table_column_order_normalizer.dart';
import 'hocr_table_parser.dart';
import 'ocr_cell_text_selector.dart';

class OcrService {
  final TableStructureDetector _tableDetector = TableStructureDetector();
  final ImageCropService _cropService = ImageCropService();

  Future<String> extractText(String imagePath) async {
    if (!await File(imagePath).exists()) {
      throw const FileSystemException('الصورة غير موجودة.');
    }
    return _recognize(imagePath, pageSegmentationMode: '3');
  }

  /// A cell crop has a simpler layout than a full invoice page. PSM 6 is
  /// therefore a better first pass than automatic full-page segmentation.
  Future<String> _extractCellText(String imagePath) async {
    // Seven raw hypotheses plus one Otsu-upscaled automatic Arabic pass.
    // The latter recovers decorative item labels that block/line modes miss.
    final tempDirectory = await Directory.systemTemp.createTemp('ocr_cell_');
    String? optimizedPath;
    String? adaptivePath;
    try {
      try {
        optimizedPath = await _createOtsuCellCopy(imagePath, tempDirectory);
      } catch (_) {
        // Keep the original seven-pass route if Otsu enhancement fails.
      }
      try {
        adaptivePath = await _createAdaptiveCellCopy(imagePath, tempDirectory);
      } catch (_) {
        // Keep the other OCR hypotheses if adaptive enhancement fails.
      }
      final futures = <Future<String>>[
        _recognize(imagePath, pageSegmentationMode: '6'),
        _recognize(imagePath, pageSegmentationMode: '11'),
        _recognize(imagePath, pageSegmentationMode: '11', language: 'ara'),
        _recognize(imagePath, pageSegmentationMode: '13', language: 'ara'),
        _recognize(imagePath, pageSegmentationMode: '6', language: 'eng'),
        _recognize(imagePath, pageSegmentationMode: '7', language: 'ara'),
        _recognize(imagePath, pageSegmentationMode: '7', language: 'eng'),
      ];
      if (optimizedPath != null) {
        futures.add(_recognize(
          optimizedPath,
          pageSegmentationMode: '3',
          language: 'ara',
        ));
      }
      if (adaptivePath != null) {
        futures.add(_recognize(
          adaptivePath,
          pageSegmentationMode: '7',
          language: 'ara',
        ));
      }
      final candidates = await Future.wait(futures);
      return const OcrCellTextSelector().select(
        combined: candidates[0],
        sparse: candidates[1],
        arabic: candidates[2],
        arabicSparse: candidates[3],
        english: candidates[4],
        arabicLine: candidates[5],
        englishLine: candidates[6],
        arabicAuto: candidates.length > 7 ? candidates[7] : '',
        arabicAdaptive: candidates.length > 8 ? candidates[8] : '',
      );
    } finally {
      try {
        await tempDirectory.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<String> _createOtsuCellCopy(
    String sourcePath,
    Directory tempDirectory,
  ) async {
    final source = img.decodeImage(await File(sourcePath).readAsBytes());
    if (source == null) throw const FormatException('Unable to decode OCR cell.');
    final gray = img.grayscale(source);
    final scaled = img.copyResize(
      gray,
      width: source.width * 3,
      height: source.height * 3,
      interpolation: img.Interpolation.linear,
    );
    final histogram = List<int>.filled(256, 0);
    var total = 0;
    var totalSum = 0.0;
    for (var y = 0; y < scaled.height; y++) {
      for (var x = 0; x < scaled.width; x++) {
        final pixel = scaled.getPixel(x, y);
        final value = (0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b)
            .round()
            .clamp(0, 255)
            .toInt();
        histogram[value]++;
        total++;
        totalSum += value;
      }
    }

    var backgroundWeight = 0;
    var backgroundSum = 0.0;
    var bestVariance = -1.0;
    var threshold = 127;
    for (var value = 0; value < 256; value++) {
      backgroundWeight += histogram[value];
      if (backgroundWeight == 0) continue;
      final foregroundWeight = total - backgroundWeight;
      if (foregroundWeight == 0) break;
      backgroundSum += value * histogram[value];
      final backgroundMean = backgroundSum / backgroundWeight;
      final foregroundMean = (totalSum - backgroundSum) / foregroundWeight;
      final difference = backgroundMean - foregroundMean;
      final variance = backgroundWeight * foregroundWeight * difference * difference;
      if (variance > bestVariance) {
        bestVariance = variance;
        threshold = value;
      }
    }

    final binary = img.Image(width: scaled.width, height: scaled.height);
    for (var y = 0; y < scaled.height; y++) {
      for (var x = 0; x < scaled.width; x++) {
        final pixel = scaled.getPixel(x, y);
        final luminance = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        final shade = luminance < threshold ? 0 : 255;
        binary.setPixel(x, y, img.ColorRgb8(shade, shade, shade));
      }
    }
    final output = File(tempDirectory.path + '/cell-otsu.png');
    await output.writeAsBytes(img.encodePng(binary));
    return output.path;
  }

  /// Local-mean thresholding keeps thin Arabic strokes visible when Otsu
  /// collapses connected letters or decorative dots into the background.
  Future<String> _createAdaptiveCellCopy(
    String sourcePath,
    Directory tempDirectory,
  ) async {
    final source = img.decodeImage(await File(sourcePath).readAsBytes());
    if (source == null) throw const FormatException('Unable to decode OCR cell.');
    final gray = img.grayscale(source);
    final scaled = img.copyResize(
      gray,
      width: source.width * 3,
      height: source.height * 3,
      interpolation: img.Interpolation.cubic,
    );
    final width = scaled.width;
    final height = scaled.height;
    final stride = width + 1;
    final integral = List<int>.filled((width + 1) * (height + 1), 0);
    for (var y = 0; y < height; y++) {
      var rowSum = 0;
      for (var x = 0; x < width; x++) {
        final pixel = scaled.getPixel(x, y);
        final value = (0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b)
            .round()
            .clamp(0, 255)
            .toInt();
        rowSum += value;
        integral[(y + 1) * stride + x + 1] =
            integral[y * stride + x + 1] + rowSum;
      }
    }

    const radius = 15;
    const offset = 11;
    final binary = img.Image(width: width, height: height);
    for (var y = 0; y < height; y++) {
      final top = math.max(0, y - radius);
      final bottom = math.min(height - 1, y + radius);
      for (var x = 0; x < width; x++) {
        final left = math.max(0, x - radius);
        final right = math.min(width - 1, x + radius);
        final sum = integral[(bottom + 1) * stride + right + 1] -
            integral[top * stride + right + 1] -
            integral[(bottom + 1) * stride + left] +
            integral[top * stride + left];
        final area = (right - left + 1) * (bottom - top + 1);
        final mean = sum / area;
        final pixel = scaled.getPixel(x, y);
        final luminance = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        final shade = luminance < mean - offset ? 0 : 255;
        binary.setPixel(x, y, img.ColorRgb8(shade, shade, shade));
      }
    }
    final output = File(tempDirectory.path + '/cell-adaptive.png');
    await output.writeAsBytes(img.encodePng(binary));
    return output.path;
  }

  Future<String> _recognize(
    String imagePath, {
    required String pageSegmentationMode,
    String language = 'ara+eng',
  }) async {
    final config = OCRConfig(
      language: language,
      engine: OCREngine.tesseract,
      options: {
        'preserve_interword_spaces': '1',
        'tessedit_pageseg_mode': pageSegmentationMode,
      },
    );
    return TesseractOcr.extractText(imagePath, config: config);
  }

  /// For clearly ruled tables, crops each detected cell and OCRs it separately.
  /// Returns null when no reliable ruled grid is found, allowing the caller to
  /// fall back to full-page OCR and conservative text parsing.
  Future<List<List<String>>?> extractStructuredRows(
    String imagePath, {
    void Function(int completed, int total)? onProgress,
  }) async {
    final detection = await _tableDetector.detectFromFile(imagePath);
    if (detection == null) return null;

    final rowCount = detection.horizontalBoundaries.length - 1;
    final columnCount = detection.verticalBoundaries.length - 1;
    final totalCells = rowCount * columnCount;

    // Avoid turning a page into hundreds of tiny OCR calls on a phone.
    if (rowCount < 1 || columnCount < 2 || totalCells < 4 || totalCells > 80) {
      return null;
    }

    final rows = <List<String>>[];
    var completed = 0;
    var nonEmptyCells = 0;

    for (var row = 0; row < rowCount; row++) {
      final values = <String>[];
      for (var column = 0; column < columnCount; column++) {
        final left = detection.verticalBoundaries[column];
        final right = detection.verticalBoundaries[column + 1];
        // The detector samples a resized photo; its horizontal rule center
        // can land 2–3 px below the physical ink line. Move both crop edges
        // slightly upward so the cell inset does not clip the tops of digits.
        final top = (detection.horizontalBoundaries[row] - 0.003).clamp(0.0, 1.0);
        final bottom = (detection.horizontalBoundaries[row + 1] - 0.003)
            .clamp(0.0, 1.0);
        final insetX = math.min((right - left) * 0.025, 0.004).toDouble();
        final insetY = math.min((bottom - top) * 0.035, 0.006).toDouble();

        final cropPath = await _cropService.createCroppedCopy(
          imagePath,
          RectValues(
            left: left + insetX,
            top: top + insetY,
            right: right - insetX,
            bottom: bottom - insetY,
          ),
        );

        try {
          final raw = await _extractCellText(cropPath);
          final value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
          values.add(value);
          if (value.isNotEmpty) nonEmptyCells++;
        } finally {
          try {
            await File(cropPath).delete();
          } catch (_) {}
        }

        completed++;
        onProgress?.call(completed, totalCells);
      }
      rows.add(values);
    }

    // A grid with almost no recognized content is likely a false detection.
    if (nonEmptyCells < 2 || nonEmptyCells / totalCells < 0.08) {
      return null;
    }
    return const TableColumnOrderNormalizer().normalize(rows);
  }

  /// Uses Tesseract's hOCR output to retain word coordinates when a ruled
  /// table cannot be detected. This allows row and cell reconstruction without
  /// relying on OCR's whitespace formatting.
  Future<List<List<String>>?> extractLayoutRows(String imagePath) async {
    if (!await File(imagePath).exists()) {
      throw const FileSystemException('الصورة غير موجودة.');
    }
    Future<String> recognizeLayout(String psm) {
      final config = OCRConfig(
        language: 'ara+eng',
        engine: OCREngine.tesseract,
        options: {
          'preserve_interword_spaces': '1',
          'tessedit_pageseg_mode': psm,
        },
      );
      return TesseractOcr.extractHocr(imagePath, config: config);
    }

    // PSM 3 can classify a designed invoice as a photo and skip the table.
    // Sparse-text (11) and uniform-block (6) passes expose more table lines.
    final hocrCandidates = await Future.wait([
      recognizeLayout('11'),
      recognizeLayout('6'),
    ]);
    final parsedCandidates = hocrCandidates
        .map((hocr) => const HocrTableParser().parse(hocr))
        .where((rows) => rows.length >= 2)
        .toList();
    if (parsedCandidates.isEmpty) return null;

    int score(List<List<String>> rows) {
      final cells = rows.fold<int>(0, (sum, row) => sum + row.length);
      final text = rows.expand((row) => row).join(' ');
      final arabic = RegExp(r'[\u0600-\u06FF]').allMatches(text).length;
      final digits = RegExp(r'[0-9٠-٩۰-۹]').allMatches(text).length;
      return rows.length * 10 + cells * 4 + arabic + digits * 2;
    }

    parsedCandidates.sort((a, b) => score(b).compareTo(score(a)));
    return parsedCandidates.first;
  }

  /// Runs both geometry-based extraction paths and selects the grid whose
  /// row/column structure and cell contents are most consistent. Plain OCR is
  /// used only when neither structured result is trustworthy.
  Future<List<List<String>>> extractBestRows(
    String imagePath, {
    void Function(int completed, int total)? onProgress,
  }) async {
    final candidates = <List<List<String>>>[];

    try {
      final structured = await extractStructuredRows(
        imagePath,
        onProgress: onProgress,
      );
      if (_isStructuredCandidate(structured)) candidates.add(structured!);
    } catch (_) {
      // Continue to hOCR; one failed extraction path must not block the import.
    }

    try {
      final layout = await extractLayoutRows(imagePath);
      if (_isStructuredCandidate(layout)) candidates.add(layout!);
    } catch (_) {
      // Plain OCR remains the final fallback below.
    }

    if (candidates.isEmpty) {
      return toRows(await extractText(imagePath));
    }

    candidates.sort((a, b) => _scoreRows(b).compareTo(_scoreRows(a)));
    return candidates.first;
  }

  bool _isStructuredCandidate(List<List<String>>? rows) {
    if (rows == null || rows.length < 2) return false;
    final width = rows.fold<int>(
      0,
      (maxWidth, row) => row.length > maxWidth ? row.length : maxWidth,
    );
    if (width < 2) return false;
    final consistentRows = rows.where((row) => row.length == width).length;
    final populated = rows.fold<int>(
      0,
      (count, row) => count + row.where((cell) => cell.trim().isNotEmpty).length,
    );
    return consistentRows / rows.length >= 0.7 && populated >= 4;
  }

  int _scoreRows(List<List<String>> rows) {
    final width = rows.fold<int>(
      0,
      (maxWidth, row) => row.length > maxWidth ? row.length : maxWidth,
    );
    final consistentRows = rows.where((row) => row.length == width).length;
    final populated = rows.fold<int>(
      0,
      (count, row) => count + row.where((cell) => cell.trim().isNotEmpty).length,
    );
    final empty = rows.length * width - populated;
    final firstRow = rows.first.map(_normalizeCell).join(' ');
    const headers = [
      'الصنف', 'اسم الصنف', 'البيان', 'الوصف', 'الكمية', 'الكميه',
      'السعر', 'سعر الوحدة', 'العدد', 'item', 'quantity', 'price',
    ];
    final headerSignals = headers.where(firstRow.contains).length;

    var numericCells = 0;
    var arabicItemRows = 0;
    for (final row in rows.skip(1)) {
      if (row.isEmpty) continue;
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(row.first)) {
        arabicItemRows++;
      }
      if (row.length >= 3) {
        if (_looksNumeric(row[1])) numericCells++;
        if (_looksNumeric(row[2])) numericCells++;
      }
    }

    return headerSignals * 30 +
        (consistentRows * 12) +
        (numericCells * 15) +
        (arabicItemRows * 8) +
        (populated * 2) -
        (empty * 4);
  }

  String _normalizeCell(String value) => value
      .replaceAll(RegExp(r'[:：،,]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();

  bool _looksNumeric(String value) {
    final normalized = value
        .replaceAll('ج.م', '')
        .replaceAll('ج م', '')
        .replaceAll('EGP', '')
        .replaceAll('LE', '')
        .replaceAll(' ', '')
        .trim();
    return RegExp(r'^[+\-]?[0-9٠-٩۰-۹][0-9٠-٩۰-۹,٬.٫]*$')
        .hasMatch(normalized);
  }

  List<List<String>> toRows(String text) => const TableTextParser().parse(text);
}
