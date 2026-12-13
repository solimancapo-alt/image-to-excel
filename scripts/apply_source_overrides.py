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
ocr_replacement = """\g<indent>List<List<String>>? structuredRows;
\g<indent>try {
\g<indent>  structuredRows = await _ocrService.extractStructuredRows(
\g<indent>    ocrPath,
\g<indent>    onProgress: (completed, total) {
\g<indent>      if (!mounted) return;
\g<indent>      setState(() => _status = 'استخراج خلايا الجدول: $completed من $total...');
\g<indent>    },
\g<indent>  );
\g<indent>} catch (_) {
\g<indent>  structuredRows = null;
\g<indent>}
\g<indent>final rows = structuredRows ?? _ocrService.toRows(
\g<indent>  await _ocrService.extractText(ocrPath),
\g<indent>);"""
source, ocr_replacements = ocr_pattern.subn(ocr_replacement, source)
if ocr_replacements != 2:
    raise SystemExit(f"Expected 2 OCR extraction call sites, found {ocr_replacements}")

home.write_text(source, encoding="utf-8")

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
