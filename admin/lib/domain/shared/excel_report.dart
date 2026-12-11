typedef ReportRow = List<Object?>;

abstract interface class ReportWriter {
  void sheet(
    String name,
    List<String> headers,
    List<ReportRow> rows, {
    List<double>? widths,
    ReportRow? totals,
  });
  void download(String fileName);
}

abstract interface class ReportWriterFactory {
  ReportWriter create({required String title, required String period});
}
