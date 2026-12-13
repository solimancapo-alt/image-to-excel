import 'dart:io';
import 'dart:math' as math;

import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import 'image_crop_service.dart';
import 'table_structure_detector.dart';
import 'table_text_parser.dart';

class OcrService {
  final TableStructureDetector _tableDetector = TableStructureDetector();
  final ImageCropService _cropService = ImageCropService();

  Future<String> extractText(String imagePath) async {
    if (!await File(imagePath).exists()) {
      throw const FileSystemException('الصورة غير موجودة.');
    }

    final config = OCRConfig(
      language: 'ara+eng',
      engine: OCREngine.tesseract,
      options: const {
        'preserve_interword_spaces': '1',
        'tessedit_pageseg_mode': '3',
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
        final top = detection.horizontalBoundaries[row];
        final bottom = detection.horizontalBoundaries[row + 1];
        final insetX = math.min((right - left) * 0.08, 0.012).toDouble();
        final insetY = math.min((bottom - top) * 0.12, 0.015).toDouble();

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
    return rows;
  }

  List<List<String>> toRows(String text) => const TableTextParser().parse(text);
}
