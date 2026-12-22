import 'package:hooks_riverpod/hooks_riverpod.dart';

final class SentryRiverpodObserver extends ProviderObserver {
  void addBreadcrumb(String message, {Map<String, dynamic>? data}) {}
}
