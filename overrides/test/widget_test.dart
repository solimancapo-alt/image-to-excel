import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/app/image_to_excel_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the Image to Excel home screen', (tester) async {
    await tester.pumpWidget(const ImageToExcelApp());
    await tester.pumpAndSettle();

    expect(find.text('Image to Excel'), findsOneWidget);
    expect(find.text('حوّل الصور وملفات PDF إلى Excel'), findsOneWidget);
    expect(find.byTooltip('مظهر التطبيق'), findsOneWidget);
  });

  testWidgets('switches to dark theme and persists the choice', (tester) async {
    await tester.pumpWidget(const ImageToExcelApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('مظهر التطبيق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوضع الداكن'));
    await tester.pumpAndSettle();

    final scaffold = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(scaffold).brightness, Brightness.dark);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('image_to_excel_theme_mode'), 'dark');
  });
}
