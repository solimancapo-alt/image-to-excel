import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_excel/services/invoice_totals_validator.dart';

void main() {
  const validator = InvoiceTotalsValidator();

  test('detects a declared total that differs from both common calculations', () {
    final result = validator.validate(<List<String>>[
      <String>['الصنف', 'الكمية', 'السعر'],
      <String>['أرز فاخر', '5', '120'],
      <String>['سكر أبيض', '2', '80'],
      <String>['زيت نباتي', '1', '150'],
      <String>['مكرونة', '3', '90'],
      <String>['شاي', '1', '100'],
      <String>['إجمالي الأصناف:', '550', ''],
    ]);

    expect(result, isNotNull);
    expect(result!.declaredTotal, 550);
    expect(result.sumOfAmounts, 540);
    expect(result.sumOfQuantityTimesAmount, 1280);
    expect(result.isVerified, isFalse);
    expect(result.differenceFromAmounts, 10);
  });

  test('accepts a declared total equal to the sum of line amounts', () {
    final result = validator.validate(<List<String>>[
      <String>['الصنف', 'الكمية', 'السعر'],
      <String>['قلم', '2', '15'],
      <String>['كراسة', '1', '20'],
      <String>['الإجمالي', '35', ''],
    ]);

    expect(result, isNotNull);
    expect(result!.matchesSumOfAmounts, isTrue);
    expect(result.isVerified, isTrue);
  });

  test('supports Arabic-Indic numerals', () {
    final result = validator.validate(<List<String>>[
      <String>['الصنف', 'الكمية', 'السعر'],
      <String>['قلم', '٢', '١٥'],
      <String>['كراسة', '١', '٢٠'],
      <String>['الإجمالي', '٣٥', ''],
    ]);

    expect(result, isNotNull);
    expect(result!.matchesSumOfAmounts, isTrue);
  });
}
