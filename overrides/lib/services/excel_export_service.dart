import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../models/extracted_document.dart';

class ExcelExportService {
  Future<String?> exportDocuments(List<ExtractedDocument> documents) async {
    if (documents.isEmpty) {
      throw StateError('لا توجد مستندات لتصديرها.');
    }

    final exportableDocuments = documents.where(_hasMeaningfulContent).toList();
    if (exportableDocuments.isEmpty) {
      throw StateError(
        'لم يتم العثور على بيانات قابلة للتصدير. ارجع للمراجعة وصحح نتيجة القراءة أولًا.',
      );
    }

    final workbook = Excel.createExcel();
    final firstSheetName = workbook.tables.keys.first;
    var writtenCellCount = 0;

    for (var index = 0; index < exportableDocuments.length; index++) {
      final document = exportableDocuments[index];
      final sheetName = _uniqueSheetName(
        workbook,
        document.title,
        index + 1,
        firstSheetName,
        index == 0,
      );

      if (index == 0 && firstSheetName != sheetName) {
        workbook.rename(firstSheetName, sheetName);
      }
      final sheet = workbook[sheetName];

      for (var rowIndex = 0; rowIndex < document.rows.length; rowIndex++) {
        final row = document.rows[rowIndex];
        for (var colIndex = 0; colIndex < row.length; colIndex++) {
          final value = row[colIndex].trim();
          if (value.isEmpty) continue;
          final cell = CellIndex.indexByString(
            '${_columnLetters(colIndex)}${rowIndex + 1}',
          );
          sheet.updateCell(cell, TextCellValue(value));
          writtenCellCount++;
        }
      }
    }

    if (writtenCellCount == 0) {
      throw StateError('تم إيقاف التصدير لأن ملف Excel لن يحتوي على أي بيانات.');
    }

    final bytes = workbook.save();
    if (bytes == null || bytes.length < 4 ||
        bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw StateError('تعذر إنشاء ملف Excel صالح. لم يتم حفظ أي ملف.');
    }

    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final baseName = _safeFileName(exportableDocuments.first.title);
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'اختيار مكان حفظ ملف Excel',
      fileName: '${baseName}_$timestamp.xlsx',
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      bytes: Uint8List.fromList(bytes),
    );

    if (savedPath == null || savedPath.trim().isEmpty) return null;
    return savedPath;
  }

  bool _hasMeaningfulContent(ExtractedDocument document) {
    for (final row in document.rows) {
      for (final cell in row) {
        final value = cell.trim();
        if (value.isEmpty) continue;
        if (value.startsWith('لم يتم استخراج') ||
            value.startsWith('تعذر قراءة')) {
          continue;
        }
        return true;
      }
    }
    return false;
  }

  String _safeFileName(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    return cleaned.isEmpty ? 'ImageToExcel' : cleaned;
  }

  String _uniqueSheetName(
    Excel workbook,
    String value,
    int index,
    String defaultName,
    bool isFirst,
  ) {
    final cleaned = value.replaceAll(RegExp(r'[\\/*?:\[\]]'), '_').trim();
    final base = cleaned.isEmpty ? 'Image_$index' : cleaned;
    var candidate = base.length > 31 ? base.substring(0, 31) : base;
    var suffix = 2;
    while (workbook.tables.containsKey(candidate) &&
        !(isFirst && candidate == defaultName)) {
      final ending = '_$suffix';
      final allowed = 31 - ending.length;
      candidate =
          '${base.substring(0, base.length > allowed ? allowed : base.length)}$ending';
      suffix++;
    }
    return candidate;
  }

  String _columnLetters(int zeroBasedIndex) {
    var value = zeroBasedIndex + 1;
    var result = '';
    while (value > 0) {
      final remainder = (value - 1) % 26;
      result = String.fromCharCode(65 + remainder) + result;
      value = (value - 1) ~/ 26;
    }
    return result;
  }
}
