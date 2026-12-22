import 'dart:async';

import 'package:fpdart/fpdart.dart' show unit;
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/model/optional_range.dart';
import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/auto_optimize/data/profile_analyzer.dart';
import 'package:hiddify/features/auto_optimize/model/auto_optimize_models.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/init_signal.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kSnapshotKey = 'hiddify_opt_snapshot_v1';
const _kStateKey = 'hiddify_opt_state_v1';

/// Delay bonus (ms) given to UDP-capable protocols (Hysteria2/TUIC/WireGuard)
/// when picking between comparable servers for better gaming, calls, and video.
const _kUdpBonusMs = 45;

/// Reuse fresh delay test results within this window to save CPU/battery on weak phones.
const _kDelayCacheTtl = Duration(minutes: 3);

/// Minimum cooldown between quiet background re-optimizations.
const _kQuietReoptCooldown = Duration(minutes: 5);

final autoOptimizeProvider = NotifierProvider<AutoOptimizeNotifier, AutoOptimizeState>(
  AutoOptimizeNotifier.new,
);

/// Lightweight watcher that quietly re-optimizes when the active subscription updates
/// or when the core restarts on a network transition, without polling or battery drain.
final autoOptimizeBackgroundWatcherProvider = Provider<void>((ref) {
  DateTime? lastProfileUpdate;
  DateTime? lastQuietRun;
  Timer? debounce;

  void scheduleQuietReopt() {
    final current = ref.read(autoOptimizeProvider);
    if (!current.isOptimized || current.isRunning) return;
    if (!ref.read(serviceRunningProvider)) return;
    final now = DateTime.now();
    if (lastQuietRun != null && now.difference(lastQuietRun!) < _kQuietReoptCooldown) return;

    debounce?.cancel();
    debounce = Timer(const Duration(seconds: 4), () {
      final latest = ref.read(autoOptimizeProvider);
      if (!latest.isOptimized || latest.isRunning || !ref.read(serviceRunningProvider)) return;
      lastQuietRun = DateTime.now();
      unawaited(ref.read(autoOptimizeProvider.notifier).run(silent: true));
    });
  }

  ref.listen<AsyncValue<ProfileEntity?>>(activeProfileProvider, (previous, next) {
    final profile = next.value;
    if (profile == null) return;
    final prevUpdate = lastProfileUpdate;
    lastProfileUpdate = profile.lastUpdate;
    if (prevUpdate != null && profile.lastUpdate.isAfter(prevUpdate)) {
      scheduleQuietReopt();
    }
  });

  ref.listen<int>(coreRestartSignalProvider, (previous, next) {
    if (previous != null && previous != next) {
      scheduleQuietReopt();
    }
  });

  ref.onDispose(() => debounce?.cancel());
});

class AutoOptimizeNotifier extends Notifier<AutoOptimizeState> with AppLogger {
  DateTime? _lastDelayTestAt;
  String? _lastDelayTestProfileId;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider).requireValue;

  @override
  AutoOptimizeState build() {
    final hasSnapshot = _prefs.getString(_kSnapshotKey) != null;
    return AutoOptimizeState.fromPersisted(_prefs.getString(_kStateKey), canUndo: hasSnapshot);
  }

  Future<void> run({bool silent = false}) async {
    if (state.isRunning) return;

    final profile = ref.read(activeProfileProvider).value;
    if (profile == null) {
      if (!silent) {
        state = state.copyWith(
          stage: AutoOptimizeStage.error,
          progress: 0,
          statusMessage: 'Add a subscription link first.',
          errorMessage: 'No active profile found.',
        );
      }
      return;
    }

    try {
      // Step 1: Analyze active profile
      if (!silent) {
        state = state.copyWith(
          stage: AutoOptimizeStage.analyzing,
          progress: 0.15,
          statusMessage: 'Analyzing servers & protocols…',
          clearError: true,
        );
      }

      await _ensureSnapshotSaved();
      final analyzer = ProfileAnalyzer(ref.read(profilePathResolverProvider));
      final analysis = await analyzer.analyze(profile);
      final notes = <String>[];

      // Step 2: Apply tuned Iran + commercial-VPN preset
      if (!silent) {
        state = state.copyWith(
          stage: AutoOptimizeStage.applying,
          progress: 0.42,
          statusMessage: 'Applying DNS, kill switch & Iran routing…',
        );
      }

      await _applyPreset(analysis, notes);

      // Ensure VPN is connected so we can delay-test through sing-box core
      final wasConnected = ref.read(serviceRunningProvider);
      if (!wasConnected && !silent) {
        state = state.copyWith(
          progress: 0.58,
          statusMessage: 'Connecting tunnel…',
        );
        await ref.read(connectionNotifierProvider.notifier).mayConnect();
        await _waitForServiceRunning(const Duration(seconds: 10));
      } else if (wasConnected) {
        // Give ConfigOptionNotifier a brief moment to settle any hot reload
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }

      // Step 3: Parallel server delay test (with caching + timeout) & best server selection
      String? pickedName;
      int? pickedDelay;

      if (ref.read(serviceRunningProvider)) {
        if (!silent) {
          state = state.copyWith(
            stage: AutoOptimizeStage.testing,
            progress: 0.72,
            statusMessage: 'Testing servers for fastest speed…',
          );
        }

        final pick = await _testAndPickFastestServer(
          profileId: profile.id,
          forceTest: !silent,
          notes: notes,
        );
        pickedName = pick?.name;
        pickedDelay = pick?.delayMs;
      } else {
        notes.add('Tap Connect to finish testing server speeds.');
      }

      // Step 4: Build plain-language summary & persist
      final serverPart = (pickedName != null && pickedDelay != null)
          ? 'Connected to $pickedName (${pickedDelay}ms).'
          : (pickedName != null)
              ? 'Connected to $pickedName.'
              : wasConnected
                  ? 'Kept your current server (delay test timed out).'
                  : 'Ready to connect (${analysis.describeProtocols()}).';

      final summary = '$serverPart DNS protected. Iran sites direct, ads blocked. Kill switch on.';
      final nextState = AutoOptimizeState(
        stage: AutoOptimizeStage.done,
        progress: 1.0,
        statusMessage: 'Optimized',
        summary: summary,
        notes: notes,
        selectedServer: pickedName,
        selectedDelayMs: pickedDelay,
        isOptimized: true,
        canUndo: _prefs.getString(_kSnapshotKey) != null,
        lastOptimizedAt: DateTime.now(),
      );

      state = nextState;
      await _persistState(nextState);
    } catch (e, st) {
      loggy.warning('Auto Optimize failed', e, st);
      if (!silent) {
        state = state.copyWith(
          stage: AutoOptimizeStage.error,
          progress: 0,
          statusMessage: 'Optimization could not finish',
          errorMessage: 'Your existing connection was kept untouched.',
        );
      }
    }
  }

  Future<void> undo() async {
    if (state.isRunning) return;
    final snap = AutoOptimizeSnapshot.tryDecode(_prefs.getString(_kSnapshotKey));
    if (snap == null) return;

    state = state.copyWith(
      stage: AutoOptimizeStage.applying,
      progress: 0.5,
      statusMessage: 'Restoring previous settings…',
      clearError: true,
    );

    try {
      await ref.read(ConfigOptions.serviceMode.notifier).update(snap.parsedServiceMode);
      await ref.read(ConfigOptions.defaultProxy.notifier).update(snap.parsedDefaultProxy);
      await ref.read(ConfigOptions.region.notifier).update(snap.parsedRegion);
      await ref.read(ConfigOptions.remoteDnsAddress.notifier).update(snap.remoteDnsAddress);
      await ref.read(ConfigOptions.directDnsAddress.notifier).update(snap.directDnsAddress);
      await ref.read(ConfigOptions.ipv6Mode.notifier).update(snap.parsedIpv6Mode);
      await ref.read(ConfigOptions.resolveDestination.notifier).update(snap.resolveDestination);
      await ref.read(ConfigOptions.mtu.notifier).update(snap.mtu);
      await ref.read(ConfigOptions.strictRoute.notifier).update(snap.strictRoute);
      await ref.read(ConfigOptions.killSwitch.notifier).update(snap.killSwitch);
      await ref.read(ConfigOptions.killSwitchCustomRouting.notifier).update(snap.killSwitchCustomRouting);
      await ref.read(ConfigOptions.killSwitchHold.notifier).update(snap.killSwitchHold);
      await ref.read(ConfigOptions.enableTlsFragment.notifier).update(snap.enableTlsFragment);
      await ref.read(ConfigOptions.tlsFragmentSize.notifier).update(snap.parsedFragmentSize);
      await ref.read(ConfigOptions.tlsFragmentSleep.notifier).update(snap.parsedFragmentSleep);
      await ref.read(Preferences.perAppProxyEnabled.notifier).update(snap.perAppProxyEnabled);

      final rulesNotifier = ref.read(rulesNotifierProvider.notifier);
      await rulesNotifier.setBuiltinEnabled(BuiltinRule.blockAds, snap.blockAdsEnabled);
      await rulesNotifier.setBuiltinEnabled(BuiltinRule.bypassRegion, snap.bypassRegionEnabled);

      if (ref.read(serviceRunningProvider) &&
          snap.selectedGroupTag != null &&
          snap.selectedOutboundTag != null &&
          snap.selectedGroupTag!.isNotEmpty &&
          snap.selectedOutboundTag!.isNotEmpty) {
        await ref
            .read(proxyRepositoryProvider)
            .selectProxy(snap.selectedGroupTag!, snap.selectedOutboundTag!)
            .getOrElse((_) => unit)
            .run();
      }

      await _prefs.remove(_kSnapshotKey);
      await _prefs.remove(_kStateKey);
      _lastDelayTestAt = null;

      state = const AutoOptimizeState(
        stage: AutoOptimizeStage.idle,
        progress: 0,
        statusMessage: 'Previous settings restored.',
        summary: '',
        isOptimized: false,
        canUndo: false,
      );
    } catch (e, st) {
      loggy.warning('Auto Optimize undo failed', e, st);
      state = state.copyWith(
        stage: AutoOptimizeStage.error,
        progress: 0,
        statusMessage: 'Could not restore all settings',
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> _ensureSnapshotSaved() async {
    // Keep the original pre-optimization snapshot until the user taps Undo.
    if (_prefs.getString(_kSnapshotKey) != null) return;

    final mainGroup = ref.read(proxiesOverviewNotifierProvider.notifier).mainGroup;
    final rulesNotifier = ref.read(rulesNotifierProvider.notifier);
    final snapshot = AutoOptimizeSnapshot(
      serviceMode: ref.read(ConfigOptions.serviceMode).key,
      defaultProxy: ref.read(ConfigOptions.defaultProxy).key,
      region: ref.read(ConfigOptions.region).name,
      remoteDnsAddress: ref.read(ConfigOptions.remoteDnsAddress),
      directDnsAddress: ref.read(ConfigOptions.directDnsAddress),
      ipv6Mode: ref.read(ConfigOptions.ipv6Mode).key,
      resolveDestination: ref.read(ConfigOptions.resolveDestination),
      mtu: ref.read(ConfigOptions.mtu),
      strictRoute: ref.read(ConfigOptions.strictRoute),
      killSwitch: ref.read(ConfigOptions.killSwitch),
      killSwitchCustomRouting: ref.read(ConfigOptions.killSwitchCustomRouting),
      killSwitchHold: ref.read(ConfigOptions.killSwitchHold),
      enableTlsFragment: ref.read(ConfigOptions.enableTlsFragment),
      tlsFragmentSize: ref.read(ConfigOptions.tlsFragmentSize).format(),
      tlsFragmentSleep: ref.read(ConfigOptions.tlsFragmentSleep).format(),
      perAppProxyEnabled: ref.read(Preferences.perAppProxyEnabled),
      blockAdsEnabled: rulesNotifier.isBuiltinEnabled(BuiltinRule.blockAds),
      bypassRegionEnabled: rulesNotifier.isBuiltinEnabled(BuiltinRule.bypassRegion),
      selectedGroupTag: mainGroup?.tag,
      selectedOutboundTag: mainGroup?.selected,
    );
    await _prefs.setString(_kSnapshotKey, snapshot.encode());
  }

  Future<void> _applyPreset(ProfileAnalysis analysis, List<String> notes) async {
    // Full VPN tunnel for all apps
    await ref.read(ConfigOptions.serviceMode.notifier).update(ServiceMode.tun);
    await ref.read(Preferences.perAppProxyEnabled.notifier).update(false);

    // Encrypted DNS resolved inside tunnel + leak-proof IPv6 + sniffing
    await ref.read(ConfigOptions.remoteDnsAddress.notifier).update('https://1.1.1.1/dns-query');
    await ref.read(ConfigOptions.directDnsAddress.notifier).update('1.1.1.1');
    await ref.read(ConfigOptions.ipv6Mode.notifier).update(IPv6Mode.ipv4Only);
    await ref.read(ConfigOptions.resolveDestination.notifier).update(true);

    // Sane mobile MTU + strict routing + Kill Switch with Iran direct routing preserved
    await ref.read(ConfigOptions.mtu.notifier).update(1400);
    await ref.read(ConfigOptions.strictRoute.notifier).update(true);
    await ref.read(ConfigOptions.killSwitch.notifier).update(true);
    await ref.read(ConfigOptions.killSwitchCustomRouting.notifier).update(true);
    await ref.read(ConfigOptions.killSwitchHold.notifier).update(false);

    // Iran routing preset: Iranian domains/IPs direct, ads/trackers blocked
    await ref.read(ConfigOptions.region.notifier).update(Region.ir);
    final rulesNotifier = ref.read(rulesNotifierProvider.notifier);
    await rulesNotifier.setBuiltinEnabled(BuiltinRule.bypassRegion, true);
    await rulesNotifier.setBuiltinEnabled(BuiltinRule.blockAds, true);

    // Automatic fastest-server selection (urltest) for multi-server subscriptions
    if (analysis.serverCount != 1) {
      await ref.read(ConfigOptions.defaultProxy.notifier).update(DefaultProxy.lowest);
    } else {
      notes.add('Single-server config: auto-switching skipped.');
    }

    // Protocol-aware TLS fragment (only where it actually helps)
    if (analysis.shouldEnableTlsFragment) {
      await ref.read(ConfigOptions.enableTlsFragment.notifier).update(true);
      await ref.read(ConfigOptions.tlsFragmentSize.notifier).update(const OptionalRange(min: 10, max: 30));
      await ref.read(ConfigOptions.tlsFragmentSleep.notifier).update(const OptionalRange(min: 2, max: 8));
      notes.add('TLS fragment enabled for plain TLS servers.');
    } else {
      await ref.read(ConfigOptions.enableTlsFragment.notifier).update(false);
      if (analysis.hasReality || analysis.hasUdpCapable) {
        notes.add('TLS fragment skipped (not needed for Reality/UDP protocols).');
      }
    }

    if (analysis.hasUdpCapable) {
      notes.add('UDP-capable servers detected (preferred when pings are close).');
    }
  }

  Future<({String name, int? delayMs})?> _testAndPickFastestServer({
    required String profileId,
    required bool forceTest,
    required List<String> notes,
  }) async {
    final proxyRepo = ref.read(proxyRepositoryProvider);
    final overviewNotifier = ref.read(proxiesOverviewNotifierProvider.notifier);
    var group = overviewNotifier.mainGroup;

    // Wait briefly if the proxies stream is still warming up right after connect
    if (group == null) {
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        group = overviewNotifier.mainGroup;
        if (group != null) break;
      }
    }
    if (group == null || group.tag.isEmpty) return null;

    final cacheFresh = !forceTest &&
        _lastDelayTestAt != null &&
        _lastDelayTestProfileId == profileId &&
        DateTime.now().difference(_lastDelayTestAt!) < _kDelayCacheTtl;

    if (!cacheFresh) {
      try {
        await proxyRepo.urlTest(group.tag).getOrElse((_) => unit).run().timeout(const Duration(seconds: 10));
        _lastDelayTestAt = DateTime.now();
        _lastDelayTestProfileId = profileId;
        // Let updated delays stream in from the core
        await Future<void>.delayed(const Duration(milliseconds: 600));
      } on TimeoutException {
        notes.add('Some servers timed out during speed test.');
      }
    }

    final refreshed = overviewNotifier.mainGroup ?? group;
    final candidates = refreshed.items.where((item) {
      if (item.isGroup) return false;
      if (item.tag.contains('§hide§')) return false;
      return ConnectionConst.isValidDelay(item.urlTestDelay);
    }).toList();

    if (candidates.isEmpty) {
      // Never break a working connection: keep whatever is currently active.
      final active = ref.read(activeProxyNotifierProvider).value;
      notes.add('All server delay tests timed out; kept your current server.');
      if (active != null && active.tag.isNotEmpty) {
        return (
          name: _cleanTag(active.tag),
          delayMs: ConnectionConst.isValidDelay(active.urlTestDelay) ? active.urlTestDelay : null,
        );
      }
      return null;
    }

    // Score servers: lower is better. Give UDP-capable protocols a 45ms advantage
    // when delays are comparable (better for gaming, calls, and video).
    int effectiveScore(OutboundInfo item) {
      final type = item.type.toLowerCase();
      final isUdp = udpPreferredProtocols.any((p) => type.contains(p));
      return isUdp ? (item.urlTestDelay - _kUdpBonusMs).clamp(1, 65000) : item.urlTestDelay;
    }

    candidates.sort((a, b) => effectiveScore(a).compareTo(effectiveScore(b)));
    final best = candidates.first;

    // Prefer core's automatic urltest ("lowest") group if available and the fastest
    // server is not a UDP protocol that deserves explicit selection over a slightly faster TCP server.
    final hasLowestGroup = refreshed.items.any((e) => e.tag == lowestGroupTag);
    final rawFastest = candidates.reduce((a, b) => a.urlTestDelay <= b.urlTestDelay ? a : b);
    final bestIsUdpOverride = best.tag != rawFastest.tag;

    if (hasLowestGroup && !bestIsUdpOverride && candidates.length > 1) {
      await ref.read(mainOutboundsNotifierProvider.notifier).chooseAutoMode(DefaultProxy.lowest);
      await proxyRepo.selectProxy(refreshed.tag, lowestGroupTag).getOrElse((_) => unit).run();
    } else {
      await proxyRepo.selectProxy(refreshed.tag, best.tag).getOrElse((_) => unit).run();
    }

    if (bestIsUdpOverride) {
      notes.add('Picked UDP server ${_cleanTag(best.tag)} (${best.urlTestDelay}ms) for better calls & games.');
    }

    return (name: _cleanTag(best.tag), delayMs: best.urlTestDelay);
  }

  Future<void> _waitForServiceRunning(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (ref.read(serviceRunningProvider)) return;
      final status = ref.read(connectionNotifierProvider).value;
      if (status is Disconnected && status.connectionFailure != null) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> _persistState(AutoOptimizeState value) async {
    await _prefs.setString(_kStateKey, _encodeState(value));
  }

  String _encodeState(AutoOptimizeState value) {
    final map = value.toPersistedJson();
    return '{"summary":${_jsonStr(map['summary'] as String?)},'
        '"notes":[${(map['notes'] as List<String>).map(_jsonStr).join(',')}],'
        '"selectedServer":${_jsonStr(map['selectedServer'] as String?)},'
        '"selectedDelayMs":${map['selectedDelayMs'] ?? 'null'},'
        '"isOptimized":${map['isOptimized']},'
        '"lastOptimizedAt":${_jsonStr(map['lastOptimizedAt'] as String?)}}';
  }

  String _jsonStr(String? s) {
    if (s == null) return 'null';
    final escaped = s.replaceAll(r'', r'\').replaceAll('"', r'"').replaceAll('
', r'
');
    return '"$escaped"';
  }

  String _cleanTag(String tag) => tag.replaceFirst(RegExp(r'§[^]*'), '').trim();
}
