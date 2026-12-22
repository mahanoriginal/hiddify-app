import 'dart:convert';
import 'dart:io';

import 'package:hiddify/features/auto_optimize/model/auto_optimize_models.dart';
import 'package:hiddify/features/profile/data/profile_path_resolver.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';

/// Inspects a profile's sing-box config JSON on disk to identify protocols,
/// transports, Reality usage, and UDP-capable servers.
class ProfileAnalyzer {
  const ProfileAnalyzer(this._pathResolver);

  final ProfilePathResolver _pathResolver;

  static const _ignoredTypes = <String>{
    'direct',
    'block',
    'dns',
    'selector',
    'urltest',
    'loadbalance',
    'fallback',
  };

  Future<ProfileAnalysis> analyze(ProfileEntity profile) async {
    final isSubscription = profile is RemoteProfileEntity;
    final protocols = <String>{};
    final transports = <String>{};
    var hasReality = false;
    var hasPlainTlsTcp = false;
    var hasUdpCapable = false;
    var serverCount = 0;

    final file = _pathResolver.file(profile.id);
    if (await file.exists()) {
      try {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final outbounds = decoded['outbounds'];
          if (outbounds is List) {
            for (final entry in outbounds) {
              if (entry is! Map<String, dynamic>) continue;
              final type = (entry['type'] as String?)?.toLowerCase().trim() ?? '';
              if (type.isEmpty || _ignoredTypes.contains(type)) continue;

              serverCount++;
              protocols.add(type);

              if (udpPreferredProtocols.contains(type)) {
                hasUdpCapable = true;
              }

              final transport = entry['transport'];
              String transportType = 'tcp';
              if (transport is Map<String, dynamic>) {
                final t = (transport['type'] as String?)?.toLowerCase().trim();
                if (t != null && t.isNotEmpty) {
                  transportType = t;
                }
              }
              transports.add(transportType);

              final tls = entry['tls'];
              if (tls is Map<String, dynamic> && tls['enabled'] == true) {
                final reality = tls['reality'];
                final realityEnabled = reality is Map<String, dynamic> && reality['enabled'] == true;
                if (realityEnabled) {
                  hasReality = true;
                } else if (!udpPreferredProtocols.contains(type) &&
                    (transportType == 'tcp' ||
                        transportType == 'ws' ||
                        transportType == 'grpc' ||
                        transportType == 'httpupgrade')) {
                  hasPlainTlsTcp = true;
                }
              }
            }
          }
        }
      } on FileSystemException {
        // Non-fatal: fall back to safe generic analysis if file cannot be read.
      } on FormatException {
        // Profile may be URI-list or non-JSON format handled by hiddify-core directly.
      }
    }

    return ProfileAnalysis(
      profileId: profile.id,
      profileName: profile.name,
      isSubscription: isSubscription,
      serverCount: serverCount,
      protocols: protocols,
      transports: transports,
      hasReality: hasReality,
      hasPlainTlsTcp: hasPlainTlsTcp,
      hasUdpCapable: hasUdpCapable,
    );
  }
}
