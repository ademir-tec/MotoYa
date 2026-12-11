import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:motoya_admin/domain/shared/excel_report.dart';

class ExcelReport implements ReportWriter {
  ExcelReport({required this.title, required this.period}) {
    _book.rename('Sheet1', 'Resumen');
  }

  final String title;

  final String period;

  final _book = Excel.createExcel();

  static final _money = NumFormat.custom(
    formatCode: '"S/" #,##0.00;[Red]-"S/" #,##0.00',
  );

  static final _date = NumFormat.custom(formatCode: 'dd/mm/yyyy hh:mm');

  static final _orange = ExcelColor.fromHexString('#D9480F');

  static final _soft = ExcelColor.fromHexString('#F3F5F7');

  CellStyle get _titleStyle => CellStyle(bold: true, fontSize: 16);

  CellStyle get _mutedStyle =>
      CellStyle(fontColorHex: ExcelColor.fromHexString('#6B7280'));

  CellStyle get _headerStyle => CellStyle(
    bold: true,

    fontColorHex: ExcelColor.white,

    backgroundColorHex: _orange,

    horizontalAlign: HorizontalAlign.Center,
  );

  /// A sheet with [headers] and [rows]. Columns whose header ends in

  /// "(S/)" get the soles format; DateTime values get date and time.

  @override
  void sheet(
    String name,

    List<String> headers,

    List<ReportRow> rows, {

    List<double>? widths,

    ReportRow? totals,
  }) {
    final s = _book[name];

    _heading(s, headers.length);

    final top = 4;

    for (var c = 0; c < headers.length; c++) {
      s.updateCell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: top),

        TextCellValue(headers[c]),

        cellStyle: _headerStyle,
      );

      s.setColumnWidth(c, widths != null && c < widths.length ? widths[c] : 18);
    }

    for (var r = 0; r < rows.length; r++) {
      _row(s, top + 1 + r, rows[r], headers, shaded: r.isOdd);
    }

    if (totals != null) {
      _row(s, top + 1 + rows.length, totals, headers, bold: true);
    }
  }

  void _heading(Sheet s, int columns) {
    s.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),

      TextCellValue(title),

      cellStyle: _titleStyle,
    );

    s.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),

      TextCellValue('Periodo: $period'),

      cellStyle: _mutedStyle,
    );

    s.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),

      TextCellValue(
        'Generado el ${DateFormat("d 'de' MMMM yyyy, HH:mm", 'es').format(DateTime.now())}',
      ),

      cellStyle: _mutedStyle,
    );
  }

  void _row(
    Sheet s,

    int rowIndex,

    ReportRow row,

    List<String> headers, {

    bool shaded = false,

    bool bold = false,
  }) {
    for (var c = 0; c < row.length; c++) {
      final value = row[c];

      final money = headers[c].endsWith('(S/)');

      final style = CellStyle(
        bold: bold,

        backgroundColorHex: shaded ? _soft : ExcelColor.none,

        numberFormat: value is DateTime
            ? _date
            : money
            ? _money
            : NumFormat.standard_0,

        horizontalAlign: value is num
            ? HorizontalAlign.Right
            : HorizontalAlign.Left,
      );

      s.updateCell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex),

        switch (value) {
          null => TextCellValue(''),

          DateTime d => DateTimeCellValue.fromDateTime(d),

          int i => money ? DoubleCellValue(i.toDouble()) : IntCellValue(i),

          // Rounded to the cent: sums of decimals leave noise behind.
          num n => DoubleCellValue(
            money ? (n * 100).roundToDouble() / 100 : n.toDouble(),
          ),

          _ => TextCellValue('$value'),
        },

        cellStyle: style,
      );
    }
  }

  /// Downloads the file in the browser.

  @override
  void download(String fileName) => _book.save(fileName: fileName);
}

class ExcelReportFactory implements ReportWriterFactory {
  @override
  ReportWriter create({required String title, required String period}) =>
      ExcelReport(title: title, period: period);
}
