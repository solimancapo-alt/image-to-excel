import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/models/extracted_document.dart';
import 'package:image_to_excel/screens/review_screen.dart';

// Regression coverage for the interactive review grid.
void main() {
  testWidgets('switches between multiple invoice images without losing edits', (tester) async {
    final first = ExtractedDocument(
      id: 'doc-1',
      imagePath: '',
      title: 'فاتورة أولى',
      rows: <List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['أرز', '5', '120'],
      ],
    );
    final second = ExtractedDocument(
      id: 'doc-2',
      imagePath: '',
      title: 'فاتورة ثانية',
      rows: <List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['سكر', '2', '80'],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(documents: <ExtractedDocument>[first, second]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أرز'), findsOneWidget);
    await tester.tap(find.text('فاتورة ثانية'));
    await tester.pumpAndSettle();
    expect(find.text('سكر'), findsOneWidget);
    expect(find.text('أرز'), findsNothing);

    await tester.tap(find.text('سكر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'سكر معدل');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(second.rows[1][0], 'سكر معدل');
    await tester.tap(find.text('فاتورة أولى'));
    await tester.pumpAndSettle();
    expect(find.text('أرز'), findsOneWidget);
    expect(first.rows[1][0], 'أرز');
  });

  testWidgets('shows a warning when invoice totals do not reconcile', (tester) async {
    final document = ExtractedDocument(
      id: 'invoice-total',
      imagePath: '',
      title: 'إيصال استلام',
      rows: <List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['أرز فاخر', '5', '120'],
        <String>['سكر أبيض', '2', '80'],
        <String>['زيت نباتي', '1', '150'],
        <String>['مكرونة', '3', '90'],
        <String>['شاي', '1', '100'],
        <String>['إجمالي الأصناف:', '550', ''],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: ReviewScreen(documents: <ExtractedDocument>[document])),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('مراجعة الإجمالي'), findsOneWidget);
    expect(find.textContaining('مجموع الأسعار 540'), findsOneWidget);
    expect(find.textContaining('مجموع الكمية × السعر 1280'), findsOneWidget);
  });

  testWidgets('review grid shows row numbers and edits a cell', (tester) async {
    final document = ExtractedDocument(
      id: 'doc-1',
      imagePath: '',
      title: 'فاتورة تجريبية',
      rows: <List<String>>[
        <String>['الصنف', 'الكمية', 'السعر'],
        <String>['قلم', '2', '15'],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: ReviewScreen(documents: <ExtractedDocument>[document])),
    );
    await tester.pumpAndSettle();

    expect(find.text('صف'), findsOneWidget);
    expect(find.text('عمود 1'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('قلم'), findsOneWidget);

    await tester.tap(find.text('قلم'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'قلم جديد');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('قلم جديد'), findsOneWidget);
    expect(document.rows[1][0], 'قلم جديد');
  });
}
