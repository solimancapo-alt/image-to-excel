/// Checks the declared invoice total against the two common table meanings:
/// (1) the last numeric column contains line amounts, or (2) it contains unit
/// prices that must be multiplied by the quantity column.
class InvoiceTotalsCheck {
  const InvoiceTotalsCheck({
    required this.declaredTotal,
    required this.sumOfAmounts,
    required this.sumOfQuantityTimesAmount,
  });

  final double declaredTotal;
  final double sumOfAmounts;
  final double? sumOfQuantityTimesAmount;

  bool get matchesSumOfAmounts => (declaredTotal - sumOfAmounts).abs() < 0.01;

  bool get matchesQuantityTimesAmount =>
      sumOfQuantityTimesAmount != null &&
      (declaredTotal - sumOfQuantityTimesAmount!).abs() < 0.01;

  bool get isVerified => matchesSumOfAmounts || matchesQuantityTimesAmount;

  double get differenceFromAmounts => (declaredTotal - sumOfAmounts).abs();

  String get message {
    if (matchesSumOfAmounts) {
      return 'الإجمالي مطابق لمجموع مبالغ الصفوف: ' + _format(sumOfAmounts);
    }
    if (matchesQuantityTimesAmount) {
      return 'الإجمالي مطابق لمجموع الكمية × السعر: ' +
          _format(sumOfQuantityTimesAmount!);
    }
    final productTotal = sumOfQuantityTimesAmount == null
        ? 'غير متاح'
        : _format(sumOfQuantityTimesAmount!);
    return 'مراجعة الإجمالي: المكتوب ' + _format(declaredTotal) + '، ' +
        'مجموع الأسعار ' + _format(sumOfAmounts) + '، ' +
        'ومجموع الكمية × السعر ' + productTotal + '.';
  }

  String _format(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(2);
}

class InvoiceTotalsValidator {
  static final RegExp _totalLabel = RegExp(
    r'(الإجمالي|الاجمالي|إجمالي|اجمالي|المجموع|total|grand total)',
    caseSensitive: false,
  );
  static final RegExp _digits = RegExp(r'[٠-٩۰-۹]');

  const InvoiceTotalsValidator();

  InvoiceTotalsCheck? validate(List<List<String>> rows) {
    if (rows.length < 3) return null;
    final totalRowIndex = rows.indexWhere(
      (row) => row.any((cell) => _totalLabel.hasMatch(cell)),
    );
    if (totalRowIndex < 0) return null;

    double? declaredTotal;
    for (final cell in rows[totalRowIndex]) {
      if (_totalLabel.hasMatch(cell)) continue;
      final value = _parseNumber(cell);
      if (value != null) declaredTotal = value;
    }
    if (declaredTotal == null) return null;

    final dataRows = rows.skip(1).take(totalRowIndex - 1).toList();
    if (dataRows.isEmpty) return null;
    final width = dataRows.fold<int>(
      0,
      (largest, row) => row.length > largest ? row.length : largest,
    );
    if (width < 2) return null;

    final numericCounts = List<int>.filled(width, 0);
    for (final row in dataRows) {
      for (var column = 1; column < row.length; column++) {
        if (_parseNumber(row[column]) != null) numericCounts[column]++;
      }
    }
    var amountColumn = -1;
    var mostNumeric = 0;
    for (var column = 1; column < numericCounts.length; column++) {
      if (numericCounts[column] >= mostNumeric && numericCounts[column] > 0) {
        mostNumeric = numericCounts[column];
        amountColumn = column;
      }
    }
    if (amountColumn < 0) return null;

    var sumOfAmounts = 0.0;
    var quantityTimesAmount = 0.0;
    var productRows = 0;
    for (final row in dataRows) {
      if (amountColumn >= row.length) continue;
      final amount = _parseNumber(row[amountColumn]);
      if (amount == null) continue;
      sumOfAmounts += amount;

      // In a 3+ column invoice, the first numeric column is normally quantity.
      final quantity = row.length > 2 ? _parseNumber(row[1]) : null;
      if (quantity != null) {
        quantityTimesAmount += quantity * amount;
        productRows++;
      }
    }

    return InvoiceTotalsCheck(
      declaredTotal: declaredTotal,
      sumOfAmounts: sumOfAmounts,
      sumOfQuantityTimesAmount: productRows > 0 ? quantityTimesAmount : null,
    );
  }

  double? _parseNumber(String value) {
    final normalized = value
        .replaceAllMapped(_digits, (match) {
          final code = match.group(0)!.codeUnitAt(0);
          if (code >= 0x0660 && code <= 0x0669) {
            return String.fromCharCode(code - 0x0660 + 0x30);
          }
          if (code >= 0x06F0 && code <= 0x06F9) {
            return String.fromCharCode(code - 0x06F0 + 0x30);
          }
          return match.group(0)!;
        })
        .replaceAll('٬', '')
        .replaceAll(',', '')
        .replaceAll('٫', '.')
        .replaceAll(RegExp(r'[^0-9.+-]'), '');
    if (normalized.isEmpty || normalized == '+' || normalized == '-') {
      return null;
    }
    return double.tryParse(normalized);
  }
}
