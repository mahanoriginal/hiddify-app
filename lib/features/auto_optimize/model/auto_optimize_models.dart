import 'dart:convert';

import 'package:hiddify/core/model/optional_range.dart';
import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';

/// Protocols that natively carry UDP with low latency (ideal for games, calls, and video).
const udpPreferredProtocols = <String>{
  'hysteria',
  'hysteria2',
  'hy2',
  'tuic',
  'wireguard',
  'wg',
};

/// Result of inspecting the active profile's sing-box configuration file.
class ProfileAnalysis {
  const ProfileAnalysis({
    required this.profileId,
    required this.profileName,
    required this.isSubscription,
    required this.serverCount,
    required this.protocols,
    required this.transports,
    required this.hasReality,
    required this.hasPlainTlsTcp,
    required this.hasUdpCapable,
  });

  final String profileId;
  final String profileName;
  final bool isSubscription;
  final int serverCount;
  final Set<String> protocols;
  final Set<String> transports;
  final bool hasReality;
  final bool hasPlainTlsTcp;
  final bool hasUdpCapable;

  /// TLS fragment only helps plain TLS over TCP/WS/gRPC; it hurts or does nothing on
  /// Reality, QUIC/Hysteria2, TUIC, or WireGuard.
  bool get shouldEnableTlsFragment => hasPlainTlsTcp && !hasReality && !hasUdpCapable;

  String describeProtocols() {
    if (protocols.isEmpty) return 'standard proxy';
    final list = protocols.take(3).map((e) => e.toUpperCase()).join(', ');
    return protocols.length > 3 ? '$list +${protocols.length - 3}' : list;
  }
}

/// Snapshot of user settings before Auto Optimize ran, persisted so Undo works across restarts.
class AutoOptimizeSnapshot {
  const AutoOptimizeSnapshot({
    required this.serviceMode,
    required this.defaultProxy,
    required this.region,
    required this.remoteDnsAddress,
    required this.directDnsAddress,
    required this.ipv6Mode,
    required this.resolveDestination,
    required this.mtu,
    required this.strictRoute,
    required this.killSwitch,
    required this.killSwitchCustomRouting,
    required this.killSwitchHold,
    required this.enableTlsFragment,
    required this.tlsFragmentSize,
    required this.tlsFragmentSleep,
    required this.perAppProxyEnabled,
    required this.blockAdsEnabled,
    required this.bypassRegionEnabled,
    this.selectedGroupTag,
    this.selectedOutboundTag,
  });

  final String serviceMode;
  final String defaultProxy;
  final String region;
  final String remoteDnsAddress;
  final String directDnsAddress;
  final String ipv6Mode;
  final bool resolveDestination;
  final int mtu;
  final bool strictRoute;
  final bool killSwitch;
  final bool killSwitchCustomRouting;
  final bool killSwitchHold;
  final bool enableTlsFragment;
  final String tlsFragmentSize;
  final String tlsFragmentSleep;
  final bool perAppProxyEnabled;
  final bool blockAdsEnabled;
  final bool bypassRegionEnabled;
  final String? selectedGroupTag;
  final String? selectedOutboundTag;

  ServiceMode get parsedServiceMode =>
      ServiceMode.choices.firstWhere((e) => e.key == serviceMode, orElse: () => ServiceMode.tun);

  DefaultProxy get parsedDefaultProxy => DefaultProxy.fromKey(defaultProxy);

  Region get parsedRegion => Region.values.asNameMap()[region] ?? Region.ir;

  IPv6Mode get parsedIpv6Mode => IPv6Mode.fromKey(ipv6Mode);

  OptionalRange get parsedFragmentSize => OptionalRange.parse(tlsFragmentSize);

  OptionalRange get parsedFragmentSleep => OptionalRange.parse(tlsFragmentSleep);

  Map<String, dynamic> toJson() => {
        'serviceMode': serviceMode,
        'defaultProxy': defaultProxy,
        'region': region,
        'remoteDnsAddress': remoteDnsAddress,
        'directDnsAddress': directDnsAddress,
        'ipv6Mode': ipv6Mode,
        'resolveDestination': resolveDestination,
        'mtu': mtu,
        'strictRoute': strictRoute,
        'killSwitch': killSwitch,
        'killSwitchCustomRouting': killSwitchCustomRouting,
        'killSwitchHold': killSwitchHold,
        'enableTlsFragment': enableTlsFragment,
        'tlsFragmentSize': tlsFragmentSize,
        'tlsFragmentSleep': tlsFragmentSleep,
        'perAppProxyEnabled': perAppProxyEnabled,
        'blockAdsEnabled': blockAdsEnabled,
        'bypassRegionEnabled': bypassRegionEnabled,
        'selectedGroupTag': selectedGroupTag,
        'selectedOutboundTag': selectedOutboundTag,
      };

  factory AutoOptimizeSnapshot.fromJson(Map<String, dynamic> json) => AutoOptimizeSnapshot(
        serviceMode: (json['serviceMode'] as String?) ?? ServiceMode.tun.key,
        defaultProxy: (json['defaultProxy'] as String?) ?? DefaultProxy.lowest.key,
        region: (json['region'] as String?) ?? Region.ir.name,
        remoteDnsAddress: (json['remoteDnsAddress'] as String?) ?? 'https://1.1.1.1/dns-query',
        directDnsAddress: (json['directDnsAddress'] as String?) ?? '1.1.1.1',
        ipv6Mode: (json['ipv6Mode'] as String?) ?? IPv6Mode.ipv4Only.key,
        resolveDestination: (json['resolveDestination'] as bool?) ?? true,
        mtu: (json['mtu'] as int?) ?? 1400,
        strictRoute: (json['strictRoute'] as bool?) ?? true,
        killSwitch: (json['killSwitch'] as bool?) ?? true,
        killSwitchCustomRouting: (json['killSwitchCustomRouting'] as bool?) ?? true,
        killSwitchHold: (json['killSwitchHold'] as bool?) ?? false,
        enableTlsFragment: (json['enableTlsFragment'] as bool?) ?? false,
        tlsFragmentSize: (json['tlsFragmentSize'] as String?) ?? '10-30',
        tlsFragmentSleep: (json['tlsFragmentSleep'] as String?) ?? '2-8',
        perAppProxyEnabled: (json['perAppProxyEnabled'] as bool?) ?? false,
        blockAdsEnabled: (json['blockAdsEnabled'] as bool?) ?? true,
        bypassRegionEnabled: (json['bypassRegionEnabled'] as bool?) ?? true,
        selectedGroupTag: json['selectedGroupTag'] as String?,
        selectedOutboundTag: json['selectedOutboundTag'] as String?,
      );

  String encode() => jsonEncode(toJson());

  static AutoOptimizeSnapshot? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return AutoOptimizeSnapshot.fromJson(map);
    } catch (_) {}
    return null;
  }
}

enum AutoOptimizeStage {
  idle,
  analyzing,
  applying,
  testing,
  done,
  error,
}

class AutoOptimizeState {
  const AutoOptimizeState({
    this.stage = AutoOptimizeStage.idle,
    this.progress = 0,
    this.statusMessage = '',
    this.summary = '',
    this.notes = const [],
    this.selectedServer,
    this.selectedDelayMs,
    this.isOptimized = false,
    this.canUndo = false,
    this.lastOptimizedAt,
    this.errorMessage,
  });

  final AutoOptimizeStage stage;
  final double progress;
  final String statusMessage;
  final String summary;
  final List<String> notes;
  final String? selectedServer;
  final int? selectedDelayMs;
  final bool isOptimized;
  final bool canUndo;
  final DateTime? lastOptimizedAt;
  final String? errorMessage;

  bool get isRunning =>
      stage == AutoOptimizeStage.analyzing ||
      stage == AutoOptimizeStage.applying ||
      stage == AutoOptimizeStage.testing;

  AutoOptimizeState copyWith({
    AutoOptimizeStage? stage,
    double? progress,
    String? statusMessage,
    String? summary,
    List<String>? notes,
    String? selectedServer,
    int? selectedDelayMs,
    bool clearSelectedServer = false,
    bool? isOptimized,
    bool? canUndo,
    DateTime? lastOptimizedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AutoOptimizeState(
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      statusMessage: statusMessage ?? this.statusMessage,
      summary: summary ?? this.summary,
      notes: notes ?? this.notes,
      selectedServer: clearSelectedServer ? null : (selectedServer ?? this.selectedServer),
      selectedDelayMs: clearSelectedServer ? null : (selectedDelayMs ?? this.selectedDelayMs),
      isOptimized: isOptimized ?? this.isOptimized,
      canUndo: canUndo ?? this.canUndo,
      lastOptimizedAt: lastOptimizedAt ?? this.lastOptimizedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Map<String, dynamic> toPersistedJson() => {
        'summary': summary,
        'notes': notes,
        'selectedServer': selectedServer,
        'selectedDelayMs': selectedDelayMs,
        'isOptimized': isOptimized,
        'lastOptimizedAt': lastOptimizedAt?.toIso8601String(),
      };

  static AutoOptimizeState fromPersisted(String? raw, {required bool canUndo}) {
    if (raw == null || raw.isEmpty) {
      return AutoOptimizeState(canUndo: canUndo);
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return AutoOptimizeState(canUndo: canUndo);
      final optimized = (map['isOptimized'] as bool?) ?? false;
      return AutoOptimizeState(
        stage: optimized ? AutoOptimizeStage.done : AutoOptimizeStage.idle,
        progress: optimized ? 1 : 0,
        summary: (map['summary'] as String?) ?? '',
        notes: (map['notes'] as List<dynamic>?)?.whereType<String>().toList() ?? const [],
        selectedServer: map['selectedServer'] as String?,
        selectedDelayMs: map['selectedDelayMs'] as int?,
        isOptimized: optimized,
        canUndo: canUndo,
        lastOptimizedAt: DateTime.tryParse((map['lastOptimizedAt'] as String?) ?? ''),
      );
    } catch (_) {
      return AutoOptimizeState(canUndo: canUndo);
    }
  }
}
