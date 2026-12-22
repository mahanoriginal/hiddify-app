# Hiddify Opt — Overlay Changes (on Hiddify 6.1.1)

**Package ID:** `com.mahanoriginal.hiddifyopt`  
**App Label:** `Hiddify Opt`  
**Version:** `6.1.2+60102` (bumped above stock `6.1.1+60101`)  
**License & Attribution:** Original Hiddify GPL-3.0 license (`LICENSE.md`) and attribution preserved intact.

---

## 1. Files Changed / Added & Why

### Android Coexistence, R8 Optimization & Launcher Identity
| Path | Reason |
| :--- | :--- |
| `android/app/build.gradle` | Changed `applicationId` to `com.mahanoriginal.hiddifyopt`, enabled R8 `minifyEnabled true` + `shrinkResources true` with `proguard-rules.pro`, focused ABI splits on `arm64-v8a` with `universalApk true` fallback. |
| `android/app/proguard-rules.pro` *(new)* | R8 keep rules preserving `sing-ffi` (`com.hiddify.core.**`), Wire/gRPC, Protobuf, Gson, and Flutter bindings. |
| `android/app/src/main/AndroidManifest.xml` | Changed app/activity/widget label to `Hiddify Opt` and replaced stock deep-link schemes with distinct `hiddifyopt://` so nothing collides with stock Hiddify. |
| `android/app/src/main/res/xml/shortcuts.xml` | Pointed static launcher shortcuts to `com.mahanoriginal.hiddifyopt` and `com.mahanoriginal.hiddifyopt.CONNECT/DISCONNECT`. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/ShortcutActivity.kt` | Updated shortcut intent action constants to `com.mahanoriginal.hiddifyopt.*`. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/constant/Action.kt` | Updated service intent actions to `com.mahanoriginal.hiddifyopt.SERVICE` / `SERVICE_CLOSE`. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/bg/BoxService.kt` | Updated `EXTRA_START_CORE` to `com.mahanoriginal.hiddifyopt.START_CORE` and prefixed core notification channels with `hiddify_opt_` / `Hiddify Opt:`. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/bg/ServiceNotification.kt` | Distinct persistent notification channel `hiddify_opt_service` (`"Hiddify Opt Service"`). |
| `android/app/src/main/kotlin/com/hiddify/hiddify/bg/VPNService.kt` | Distinct VPN session name `"Hiddify Opt"`. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/bg/KillSwitch.kt` | Distinct kill-switch session `"Hiddify Opt Kill Switch"` and `hiddifyopt://widget/killswitch` deep link. |
| `android/app/src/main/kotlin/com/hiddify/hiddify/widget/HomeWidget.kt` | Distinct widget action/extra prefixes (`com.mahanoriginal.hiddifyopt.widget.*`). |
| `android/app/src/main/res/values/strings.xml` | Updated user-facing `"Open Hiddify"` strings to `"Open Hiddify Opt"`. |
| `android/app/src/main/res/values/ic_launcher_background.xml` | Distinct dark-emerald icon background `#0A1F1C`. |
| `android/app/src/main/res/drawable/ic_launcher_background.xml` | Distinct dark-emerald vector background `#FF0A1F1C`. |
| `android/app/src/main/res/drawable/ic_launcher_foreground.xml` | Emerald `#10B981` foreground with mint `#34D399` lightning-bolt accent for instant visual distinction from stock blue Hiddify. |

### Telemetry Removal, Startup & Low-End Performance (POCO C65)
| Path | Reason |
| :--- | :--- |
| `pubspec.yaml` | Bumped version to `6.1.2+60102`; removed `sentry`, `sentry_dart_plugin`, `upgrader`, and `advanced_in_app_review`. |
| `lib/core/model/environment.dart` | Hardcoded `sentryDSN = ""` so no DSN can ever be active. |
| `lib/core/model/constants.dart` | Changed `Constants.appName` to `"Hiddify Opt"`. |
| `lib/core/analytics/analytics_controller.dart` | No-oped analytics controller (always `false`, zero Sentry calls). |
| `lib/core/analytics/analytics_filter.dart` | Removed Sentry imports/hooks; always returns `false`. |
| `lib/core/logger/sinks/sentry_sink.dart` | No-oped Sentry log sink (`sentryEnabled => false`). |
| `lib/utils/sentry_utils.dart` | Removed Sentry imports; always returns `false`. |
| `lib/utils/sentry_riverpod_observer.dart` | No-oped `ProviderObserver` with zero Sentry imports. |
| `lib/features/crash_report/data/diagnostics_sender.dart` | Disabled remote crash/diagnostics upload (`available => false`, `send()` returns `false`). |
| `lib/features/connection/notifier/connection_notifier.dart` | Removed `advanced_in_app_review` traffic-watching listener (`statsNotifierProvider`) and Sentry panic reporting. |
| `lib/features/app_update/notifier/app_update_notifier.dart` | Removed `upgrader` store prompt provider. |
| `lib/bootstrap.dart` | Removed startup analytics init, deferred `FlutterDisplayMode.setHighRefreshRate()` off the cold-start critical path, and capped release Android log ring buffer to `250` entries. |
| `lib/features/profile/notifier/profiles_update_notifier.dart` | Raised background subscription check interval from `15 minutes` to `6 hours` to prevent unnecessary wakeups. |
| `lib/features/settings/data/config_option_repository.dart` | Set commercial-VPN + Iran defaults out of the box: `region = ir`, `remoteDnsAddress = https://1.1.1.1/dns-query`, `ipv6Mode = ipv4Only`, `mtu = 1400`, `killSwitch = true`, `killSwitchCustomRouting = true`, `killSwitchHold = false`, `logLevel = error`. |
| `lib/features/route_rules/notifier/rules_notifier.dart` | Enabled `BuiltinRule.blockAds` by default; added `isBuiltinEnabled` / `setBuiltinEnabled` helpers for Auto Optimize & Undo. |
| `lib/features/app/widget/app.dart` | Removed `UpgradeAlert`, startup crash-report prompt, 20s auto-update timer, and 2-minute Telegram promo dialog; disabled continuous decorative `ambientMotion` on Android for jank-free rendering; wired `autoOptimizeBackgroundWatcherProvider`. |

### Auto Optimize & Commercial-VPN Home Screen
| Path | Reason |
| :--- | :--- |
| `lib/features/auto_optimize/model/auto_optimize_models.dart` *(new)* | Data models for `ProfileAnalysis`, JSON-persisted `AutoOptimizeSnapshot`, and `AutoOptimizeState`. |
| `lib/features/auto_optimize/data/profile_analyzer.dart` *(new)* | Inspects active profile JSON (`ProfilePathResolver.file(id)`) for protocols, transports, Reality/TLS flags, and UDP-capable servers. |
| `lib/features/auto_optimize/notifier/auto_optimize_notifier.dart` *(new)* | End-to-end Auto Optimize engine, Undo snapshot restoration, 3-minute delay-test cache, UDP preference scoring, and quiet background re-optimization watcher. |
| `lib/features/auto_optimize/widget/auto_optimize_panel.dart` *(new)* | Prominent emerald Auto Optimize button, live progress bar, plain-language summary card, and Undo button (English & Persian). |
| `lib/features/home/widget/home_page.dart` | Added clear commercial-VPN status pill (`Disconnected` / `Connecting` / `Connected • Server • ms`), integrated `AutoOptimizePanel`, removed heavy background world-map bitmap, and wired friendly empty state. |
| `lib/features/home/widget/empty_profiles_home_body.dart` | Replaced bare placeholder with a friendly 2-step subscription onboarding card (English & Persian). |

### CI / Build
| Path | Reason |
| :--- | :--- |
| `.github/workflows/build-opt.yml` *(new)* | GitHub Actions workflow using Flutter `3.50.3` and JDK 21 (required by AGP 9.3 lint while compiling Java 17 bytecode), builds `arm64-v8a` release APK with universal fallback, runs `dart analyze`, publishes `HiddifyOpt.apk` to rolling `latest` release, and emits `::error::` annotations + build log on failure. |

---

## 2. Dependencies Removed / Added
* **Removed:** `sentry`, `sentry_dart_plugin`, `upgrader`, `advanced_in_app_review`.
* **Added:** None (zero new pubspec dependencies — everything uses packages already in Hiddify 6.1.1).

---

## 3. What Was Stripped / Disabled
* All Sentry crash reporting, breadcrumbs, log forwarding, and remote diagnostics upload.
* Google Play in-app review polling (`advanced_in_app_review` listener on `statsNotifierProvider`).
* Store `upgrader` prompts, automatic 20-second startup GitHub update checks, and the 2-minute Telegram channel promo dialog.
* Continuous decorative ambient animations (`ambientMotion`) and the home screen world-map background bitmap on Android.
* Excessive 15-minute subscription polling (changed to 6 hours) and oversized release log ring buffer (capped to 250 lines, default `LogLevel.error`).

---

## 4. How Auto Optimize Works
1. **Snapshot:** On first run, saves all current settings (VPN mode, DNS, IPv6, MTU, kill switch, TLS fragment, per-app proxy, ad-block & Iran-bypass rules, and selected server) into `SharedPreferences` (`hiddify_opt_snapshot_v1`).
2. **Analyze:** Reads the active profile's sing-box config JSON from disk to detect protocols (`vless`, `vmess`, `trojan`, `hysteria2`, `tuic`, `wireguard`, etc.), transports, Reality, and UDP-capable servers.
3. **Tune:** Applies full-tunnel VPN (`ServiceMode.tun`, all apps), DoH remote DNS inside the tunnel (`https://1.1.1.1/dns-query`), leak-proof `IPv6Mode.ipv4Only`, destination resolution/sniffing, `MTU = 1400`, `strictRoute = true`, `killSwitch = true` + `killSwitchCustomRouting = true` + `killSwitchHold = false`, `Region.ir` with `bypassRegion` + `blockAds` enabled, and enables TLS Fragment **only** for plain TLS TCP/WS/gRPC profiles (skipping Reality/UDP).
4. **Delay Test & Select:** Runs parallel delay tests via `proxyRepositoryProvider.urlTest(mainGroup.tag)` with a 10-second timeout and 3-minute result cache. Scores healthy servers with a 45ms preference bonus for UDP-capable protocols (`hysteria2`/`tuic`/`wireguard`), enables `DefaultProxy.lowest` (`urltest`) for multi-server subscriptions when appropriate, and **never breaks a working connection** if all tests time out.
5. **Persist & Quiet Re-Optimize:** Persists summary/state across restarts. `autoOptimizeBackgroundWatcherProvider` quietly re-optimizes (debounced, 5-minute cooldown) when the active subscription's `lastUpdate` advances or `coreRestartSignalProvider` fires on network transitions.
6. **Undo:** Restores every snapshotted setting and rule in one tap.

---

## 5. Known Limitations & Honest Codebase Gaps
* **JDK 21 in CI:** Although `compileOptions` and Kotlin target Java 17, `android/app/build.gradle` in Hiddify 6.1.1 (AGP 9.3) explicitly throws a `GradleException` on JDK 17 during release lint. `build-opt.yml` therefore uses JDK 21 to run Gradle while still compiling Java 17 bytecode.
* **Mux Option Disabled in Hiddify 6.1.1 Core Wiring:** In `lib/features/settings/data/config_option_repository.dart` (lines 933–938), `SingboxMuxOption` is commented out in upstream 6.1.1, so Auto Optimize does not claim Mux is active.
* **Per-Profile URI Formats:** If a profile is stored in a non-JSON format prior to core parsing, `ProfileAnalyzer` falls back safely to generic analysis without failing.
* **Android Network Reconnect:** Wi-Fi ↔ mobile data interface switching is handled natively by Hiddify's `DefaultNetworkMonitor.kt` (`pushDefaultInterface`); Auto Optimize pairs with `coreRestartSignalProvider` to refresh server selection quietly without polling.

---

## 6. Manual Test Checklist (POCO C65)
- [ ] **Coexistence:** Install `HiddifyOpt.apk` alongside stock Hiddify (`app.hiddify.com`); verify both icons appear (emerald lightning icon labeled **Hiddify Opt** vs stock blue **Hiddify**) and both launch independently.
- [ ] **Empty State:** Launch fresh with no profiles; confirm the 2-step onboarding screen appears and **Add Subscription** opens the add-profile sheet.
- [ ] **Auto Optimize:** Add a multi-server subscription (VLESS/Reality/Hysteria2), tap **Auto Optimize**, verify progress bar advances, fastest healthy server is selected, and plain-language summary appears.
- [ ] **Undo:** Tap **Undo** on the summary card; confirm previous settings are restored and the summary clears.
- [ ] **Iran Routing & Leak Check:** While connected, open an `.ir` site (loads fast/direct), open an ad-heavy page (ads blocked), and run the built-in Leak Test (no ISP DNS or IPv6 leaks).
- [ ] **Kill Switch & Network Switch:** Toggle Wi-Fi off to mobile data and back; confirm tunnel stays protected and recovers automatically without hanging.
- [ ] **Restart Persistence:** Force-close and reopen **Hiddify Opt**; confirm cold start is fast, no update/Telegram/crash popups appear, and the optimized state + Undo option persist.

Build note: retry after transient Gradle plugin resolution failure (AGP 9.3.1 not found, likely Maven rate limiting).
