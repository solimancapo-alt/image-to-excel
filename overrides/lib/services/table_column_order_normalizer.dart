/// Restores right-to-left column order for Arabic invoices when the
/// structure detector reports cells in physical left-to-right order.
class TableColumnOrderNormalizer {
  const TableColumnOrderNormalizer();

  static final RegExp _arabic = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _number = RegExp(r'^[\s+\-0-9٠-٩۰-۹,٬.٫]+$');

  static const Set<String> _itemHeaders = {
    'الصنف', 'اسم الصنف', 'البيان', 'الوصف', 'المنتج',
  };
  static const Set<String> _priceHeaders = {
    'السعر', 'سعر الوحدة', 'الثمن', 'price', 'unit price',
  };

  List<List<String>> normalize(List<List<String>> rows) {
    if (rows.isEmpty || rows.first.length < 2) return rows;
    final header = rows.first.map(_clean).toList();
    final itemIndex = header.indexWhere(_itemHeaders.contains);
    final priceIndex = header.indexWhere(
      (value) => _priceHeaders.contains(value.toLowerCase()),
    );
    final headerSignalsRtl =
        itemIndex == header.length - 1 && priceIndex == 0;

    var dataRows = 0;
    var rtlDataRows = 0;
    for (final row in rows.skip(1)) {
      if (row.length < 2) continue;
      final first = _clean(row.first);
      final last = _clean(row.last);
      if (first.isEmpty || last.isEmpty) continue;
      dataRows++;
      if (_number.hasMatch(first) && _arabic.hasMatch(last)) {
        rtlDataRows++;
      }
    }
    final dataSignalsRtl = dataRows >= 2 && rtlDataRows / dataRows >= 0.6;
    if (!headerSignalsRtl && !dataSignalsRtl) return rows;
    return rows.map((row) => row.reversed.toList(growable: false)).toList();
  }

  String _clean(String value) => value
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[:：]$'), '')
      .trim();
}
