import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/model/app_info_entity.dart';
import 'package:hiddify/features/crash_report/data/diagnostics_exporter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final diagnosticsSenderProvider = Provider<DiagnosticsSender>(
  (ref) => DiagnosticsSender(appInfo: () => ref.read(appInfoProvider).value),
);

/// Remote crash/diagnostics upload is disabled in Hiddify Opt.
class DiagnosticsSender {
  DiagnosticsSender({required AppInfoEntity? Function() appInfo}) : _appInfo = appInfo;

  // ignore: unused_field
  final AppInfoEntity? Function() _appInfo;

  static bool get available => false;

  static const maxSize = 20 * 1024 * 1024;

  Future<bool> send(
    DiagnosticsReport report, {
    String? crashName,
    String? description,
    String? crashText,
  }) async {
    return false;
  }
}
