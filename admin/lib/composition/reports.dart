import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/data/excel_report.dart';
import 'package:motoya_admin/domain/shared/excel_report.dart';

final reportWriterFactoryProvider = Provider<ReportWriterFactory>(
  (ref) => ExcelReportFactory(),
);
