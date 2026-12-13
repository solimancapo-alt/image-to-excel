import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/models/extracted_document.dart';
import 'package:image_to_excel/services/excel_export_service.dart';

void main() {
  final service = ExcelExportService();

  ExtractedDocument document(List<List<String>> rows, {String title = 'فاتورة'}) {
    return ExtractedDocument(
      id: 'test-id',
      imagePath: '',
      title: title,
      rows: rows,
    );
  }

  test('refuses an empty document list', () async {
    await expectLater(
      service.buildWorkbookBytes(<ExtractedDocument>[]),
      throwsA(isA<StateError>()),
    );
  });

  test('refuses placeholder-only OCR results', () async {
    await expectLater(
      service.buildWorkbookBytes(<ExtractedDocument>[
        document(<List<String>>[
          <String>['لم يتم استخراج نص من الصورة'],
        ]),
      ]),
      throwsA(isA<StateError>()),
    );
  });

  test('creates a readable workbook containing actual cell values', () async {
    final bytes = await service.buildWorkbookBytes(<ExtractedDocument>[
      document(<List<String>>[
        <String>['الصنف', 'الكمية', 'السعر', 'الإجمالي'],
        <String>['قلم رصاص', '2', '15', '30'],
      ]),
    ]);

    expect(bytes.length, greaterThan(100));
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);

    final decoded = Excel.decodeBytes(bytes);
    expect(decoded.tables.keys, contains('فاتورة'));
    final sheet = decoded['فاتورة'];
    expect(
      (sheet.cell(CellIndex.indexByString('A1')).value as TextCellValue).value.text,
      contains('الصنف'),
    );
    expect(
      (sheet.cell(CellIndex.indexByString('D2')).value as TextCellValue).value.text,
      contains('30'),
    );
  });

  test('exports multiple invoice images into separate worksheets', () async {
    final bytes = await service.buildWorkbookBytes(<ExtractedDocument>[
      document(<List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['أرز فاخر', '5', '120'],
      ], title: 'فاتورة'),
      document(<List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['سكر أبيض', '2', '80'],
      ], title: 'فاتورة'),
    ]);

    final decoded = Excel.decodeBytes(bytes);
    expect(decoded.tables.keys, contains('فاتورة'));
    expect(decoded.tables.keys, contains('فاتورة_2'));
    expect(
      (decoded['فاتورة'].cell(CellIndex.indexByString('A2')).value
          as TextCellValue).value.text,
      contains('أرز فاخر'),
    );
    expect(
      (decoded['فاتورة_2'].cell(CellIndex.indexByString('C2')).value
          as TextCellValue).value.text,
      contains('80'),
    );
  });

  test('skips empty OCR placeholder documents but keeps valid sheets', () async {
    final bytes = await service.buildWorkbookBytes(<ExtractedDocument>[
      document(<List<String>>[
        <String>['تعذر قراءة هذه الصورة'],
      ], title: 'صفحة فارغة'),
      document(<List<String>>[
        <String>['Item', 'Qty'],
        <String>['Pen', '3'],
      ], title: 'Valid'),
    ]);

    final decoded = Excel.decodeBytes(bytes);
    expect(decoded.tables.keys, contains('Valid'));
    expect(decoded.tables.keys, isNot(contains('صفحة فارغة')));
  });
}
