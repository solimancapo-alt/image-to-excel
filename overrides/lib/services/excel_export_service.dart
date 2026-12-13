import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../models/extracted_document.dart';

class ExcelExportService {
  Future<String?> exportDocuments(List<ExtractedDocument> documents) async {
    if (documents.isEmpty) {
      throw StateError('لا توجد بيانات لتصديرها.');
    }

    final workbook = Excel.createExcel();
    final firstSheetName = workbook.tables.keys.first;
    var firstSheetUsed = false;

    for (var index = 0; index < documents.length; index++) {
      final document = documents[index];
      final sheetName = _uniqueSheetName(
        workbook,
        document.title,
        index + 1,
        firstSheetName,
        index == 0,
      );
      final sheet = index == 0 ? workbook[firstSheetName] : workbook[sheetName];

      if (index == 0) {
        firstSheetUsed = true;
        if (firstSheetName != sheetName) workbook.rename(firstSheetName, sheetName);
      }

      for (var rowIndex = 0; rowIndex < document.rows.length; rowIndex++) {
        final row = document.rows[rowIndex];
        for (var colIndex = 0; colIndex < row.length; colIndex++) {
          final cell = CellIndex.indexByString(
            '${_columnLetters(colIndex)}${rowIndex + 1}',
          );
          sheet.updateCell(cell, TextCellValue(row[colIndex]));
        }
      }
    }

    if (!firstSheetUsed) throw StateError('تعذر إنشاء ورقة العمل.');

    final bytes = workbook.save();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('تعذر إنشاء ملف Excel.');
    }

    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final baseName = _safeFileName(documents.first.title);
    return FilePicker.platform.saveFile(
      dialogTitle: 'اختيار مكان حفظ ملف Excel',
      fileName: '${baseName}_$timestamp.xlsx',
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      bytes: Uint8List.fromList(bytes),
    );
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
      candidate = '${base.substring(0, base.length > allowed ? allowed : base.length)}$ending';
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
