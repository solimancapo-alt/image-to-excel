from pathlib import Path

home = Path("lib/screens/home_screen.dart")
source = home.read_text(encoding="utf-8")

old_constructor = """class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});"""
new_constructor = """class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.themeMode, required this.onThemeModeChanged});

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;"""
if old_constructor not in source:
    raise SystemExit("HomeScreen constructor anchor not found")
source = source.replace(old_constructor, new_constructor, 1)

old_export = """    final file = await _exportService.exportDocuments(edited);
    if (!mounted) return;
    setState(() => _status = 'تم إنشاء الملف: ${file.path}');
    _showSuccess('تم حفظ المشروع وملف Excel بنجاح.');"""
new_export = """    final filePath = await _exportService.exportDocuments(edited);
    if (!mounted) return;
    if (filePath == null) {
      setState(() => _status = 'تم حفظ المشروع محليًا. تم إلغاء اختيار مكان تصدير Excel.');
      _showSuccess('المشروع محفوظ داخل التطبيق. يمكنك تصدير Excel وقتما تريد.');
      return;
    }
    setState(() => _status = 'تم حفظ ملف Excel في: $filePath');
    _showSuccess('تم حفظ المشروع وملف Excel في المكان الذي اخترته.');"""
if old_export not in source:
    raise SystemExit("Excel export handler anchor not found")
source = source.replace(old_export, new_export, 1)

old_settings = """          actions: [
            IconButton(
              tooltip: 'الإعدادات - قريبًا',
              onPressed: () => _showError('إعدادات الحماية ستضاف في المرحلة التالية.'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],"""
new_settings = """          actions: [
            PopupMenuButton<ThemeMode>(
              tooltip: 'مظهر التطبيق',
              initialValue: widget.themeMode,
              onSelected: widget.onThemeModeChanged,
              icon: const Icon(Icons.contrast_outlined),
              itemBuilder: (context) => const [
                PopupMenuItem(value: ThemeMode.system, child: ListTile(leading: Icon(Icons.settings_brightness_outlined), title: Text('حسب إعدادات الجهاز'), contentPadding: EdgeInsets.zero, dense: true)),
                PopupMenuItem(value: ThemeMode.light, child: ListTile(leading: Icon(Icons.light_mode_outlined), title: Text('الوضع الفاتح'), contentPadding: EdgeInsets.zero, dense: true)),
                PopupMenuItem(value: ThemeMode.dark, child: ListTile(leading: Icon(Icons.dark_mode_outlined), title: Text('الوضع الداكن'), contentPadding: EdgeInsets.zero, dense: true)),
              ],
            ),
          ],"""
if old_settings not in source:
    raise SystemExit("Settings button anchor not found")
source = source.replace(old_settings, new_settings, 1)

# Prefer cell-by-cell OCR for clearly ruled tables. Fall back to full-page OCR
# when no reliable grid is detected or the table is too large.
import re
ocr_pattern = re.compile(
    r"(?m)^(?P<indent> *)final text = await _ocrService\.extractText\(ocrPath\);\n"
    r"(?P=indent)final rows = _ocrService\.toRows\(text\);"
)
ocr_replacement = r"""\g<indent>final rows = await _ocrService.extractBestRows(
\g<indent>  ocrPath,
\g<indent>  onProgress: (completed, total) {
\g<indent>    if (!mounted) return;
\g<indent>    setState(() => _status = 'استخراج خلايا الجدول: $completed من $total...');
\g<indent>  },
\g<indent>);"""
source, ocr_replacements = ocr_pattern.subn(ocr_replacement, source)
if ocr_replacements != 2:
    raise SystemExit(f"Expected 2 OCR extraction call sites, found {ocr_replacements}")

home.write_text(source, encoding="utf-8")

# Give the review grid stable row numbers, readable borders, and adaptive colors.
review = Path("lib/screens/review_screen.dart")
review_source = review.read_text(encoding="utf-8")
review_import = "import '../models/extracted_document.dart';"
if review_import not in review_source:
    raise SystemExit("ReviewScreen import anchor not found.")
review_source = review_source.replace(
    review_import,
    review_import + "\nimport '../services/invoice_totals_validator.dart';",
    1,
)

# Keep the generated app compatible with the repository's strict lint rules.
review_source = review_source.replace(
    "for (final row in document.rows) row.add('');",
    "for (final row in document.rows) { row.add(''); }",
)

totals_anchor = "            _buildToolbar(document),"
if totals_anchor not in review_source:
    raise SystemExit("ReviewScreen toolbar anchor not found.")
review_source = review_source.replace(
    totals_anchor,
    totals_anchor + "\n            _buildTotalsCheck(document),",
    1,
)

totals_method_anchor = "  Widget _buildToolbar(ExtractedDocument document) {"
totals_method = """  Widget _buildTotalsCheck(ExtractedDocument document) {
    final result = const InvoiceTotalsValidator().validate(document.rows);
    if (result == null) return const SizedBox.shrink();
    final verified = result.isVerified;
    final color = verified ? const Color(0xFF16834A) : const Color(0xFFE09A27);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: verified ? const Color(0xFFE8F5EC) : const Color(0xFFFFF3E0),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color),
        ),
        child: Row(
          children: [
            Icon(
              verified ? Icons.verified_outlined : Icons.warning_amber_rounded,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                result.message,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

"""
if totals_method_anchor not in review_source:
    raise SystemExit("ReviewScreen toolbar method anchor not found.")
review_source = review_source.replace(
    totals_method_anchor,
    totals_method + totals_method_anchor,
    1,
)

old_table = """                        child: DataTable(
                          horizontalMargin: 12,
                          columnSpacing: 18,
                          headingRowColor: WidgetStateProperty.all(const Color(0xFFE8F5EC)),
                          columns: List.generate(maxColumns, (index) => DataColumn(label: Text('عمود ' + (index + 1).toString()))),
                          rows: List.generate(document.rows.length, (rowIndex) {
                            return DataRow(
                              selected: _selectedRow == rowIndex,
                              cells: List.generate(maxColumns, (columnIndex) {
                                final value = columnIndex < document.rows[rowIndex].length ? document.rows[rowIndex][columnIndex] : '';
                                final selected = _selectedRow == rowIndex && _selectedColumn == columnIndex;
                                return DataCell(
                                  Container(
                                    constraints: const BoxConstraints(minWidth: 75, maxWidth: 230),
                                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                                    decoration: selected ? BoxDecoration(color: const Color(0xFFD5F0DF), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF16834A))) : null,
                                    child: Text(value, maxLines: 3, overflow: TextOverflow.ellipsis),
                                  ),
                                  onTap: () {
                                    setState(() {
                                      _selectedRow = rowIndex;
                                      _selectedColumn = columnIndex;
                                    });
                                    _editCell(document, rowIndex, columnIndex, value);
                                  },
                                );
                              }),
                            );
                          }),
                        ),"""
new_table = """                        child: DataTable(
                          showCheckboxColumn: false,
                          horizontalMargin: 10,
                          columnSpacing: 14,
                          headingRowHeight: 48,
                          dataRowMinHeight: 48,
                          dataRowMaxHeight: 72,
                          headingRowColor: WidgetStateProperty.all(const Color(0xFFE8F5EC)),
                          headingTextStyle: const TextStyle(
                            color: Color(0xFF173B2B),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          dataTextStyle: const TextStyle(fontSize: 12, height: 1.35),
                          border: TableBorder.all(
                            color: const Color(0xFFD7DEE7),
                            width: 0.6,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          columns: [
                            const DataColumn(label: SizedBox(width: 34, child: Text('صف'))),
                            ...List.generate(
                              maxColumns,
                              (index) => DataColumn(
                                label: ConstrainedBox(
                                  constraints: const BoxConstraints(minWidth: 78, maxWidth: 190),
                                  child: Text('عمود ' + (index + 1).toString(), overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                          ],
                          rows: List.generate(document.rows.length, (rowIndex) {
                            return DataRow(
                              selected: _selectedRow == rowIndex,
                              color: WidgetStateProperty.resolveWith((states) {
                                if (states.contains(WidgetState.selected)) {
                                  return const Color(0xFFD5F0DF);
                                }
                                return rowIndex.isEven
                                    ? Theme.of(context).colorScheme.surface
                                    : Theme.of(context).colorScheme.surfaceContainerLow;
                              }),
                              cells: [
                                DataCell(
                                  SizedBox(
                                    width: 34,
                                    child: Text(
                                      (rowIndex + 1).toString(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xFF64748B),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                ...List.generate(maxColumns, (columnIndex) {
                                  final value = columnIndex < document.rows[rowIndex].length
                                      ? document.rows[rowIndex][columnIndex]
                                      : '';
                                  final selected = _selectedRow == rowIndex && _selectedColumn == columnIndex;
                                  return DataCell(
                                    Container(
                                      constraints: const BoxConstraints(minWidth: 78, maxWidth: 230),
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
                                      decoration: selected
                                          ? BoxDecoration(
                                              color: const Color(0xFFD5F0DF),
                                              borderRadius: BorderRadius.circular(5),
                                              border: Border.all(color: const Color(0xFF16834A)),
                                            )
                                          : null,
                                      child: Text(value, maxLines: 3, overflow: TextOverflow.ellipsis),
                                    ),
                                    onTap: () {
                                      setState(() {
                                        _selectedRow = rowIndex;
                                        _selectedColumn = columnIndex;
                                      });
                                      _editCell(document, rowIndex, columnIndex, value);
                                    },
                                  );
                                }),
                              ],
                            );
                          }),
                        ),"""
if old_table not in review_source:
    raise SystemExit("ReviewScreen table anchor not found.")
review_source = review_source.replace(old_table, new_table, 1)
if review_source == review.read_text(encoding="utf-8"):
    raise SystemExit("Review screen update did not change the source.")
review.write_text(review_source, encoding="utf-8")


status = Path("PROJECT_STATUS.md")
if status.exists():
    with status.open("a", encoding="utf-8") as stream:
        stream.write("""
\n## Phase 1.2 – Theme and user-selected Excel export destination

- [x] Add Light, Dark, and System theme selection.
- [x] Persist the selected theme locally with SharedPreferences.
- [x] Export XLSX through the Android/system save-location picker.
- [x] Keep the reviewed project saved locally if the user cancels the export picker.
- [ ] Run Flutter analyze, all unit/widget tests, and Android release build.
- [ ] Verify save destination behavior on Android 16 and open the exported workbook in a spreadsheet app.
- [ ] Continue the full spreadsheet editor: formatting, row/column operations, search, and robust table layout.
""")
