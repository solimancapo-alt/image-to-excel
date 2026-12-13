import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/models/extracted_document.dart';
import 'package:image_to_excel/screens/review_screen.dart';

// Regression coverage for the interactive review grid.
void main() {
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
