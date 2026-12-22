import 'package:dartx/dartx.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/core/router/go_router/helper/active_breakpoint_notifier.dart';
import 'package:hiddify/features/auto_optimize/widget/auto_optimize_panel.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/empty_profiles_home_body.dart';
import 'package:hiddify/features/home/widget/local_proxy_hint.dart';
import 'package:hiddify/features/home/widget/switch_profile_hint.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/widget/profile_tile.dart';
import 'package:hiddify/features/proxy/active/active_proxy_card.dart';
import 'package:hiddify/features/proxy/active/active_proxy_delay_indicator.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/gen/assets.gen.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sliver_tools/sliver_tools.dart';

class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    final activeProfile = ref.watch(activeProfileProvider);
    final hasAnyProfile = ref.watch(hasAnyProfileProvider).value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const HomeTitle(),
        actions: [
          if (ref.watch(serviceRunningProvider) && (ref.watch(isMobileBreakpointProvider) ?? true))
            IconButton(
              tooltip: t.pages.connections.title,
              icon: const Icon(Icons.swap_vert_rounded),
              onPressed: () => context.goNamed('connections'),
            ),
          IconButton(
            tooltip: t.pages.leakTest.title,
            icon: const Icon(Icons.water_drop_outlined),
            onPressed: () => context.goNamed('leakTest'),
          ),
          Semantics(
            key: const ValueKey("profile_add_button"),
            label: t.pages.profiles.add,
            child: IconButton(
              icon: Icon(Icons.add_rounded, color: theme.colorScheme.primary),
              onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
            ),
          ),
          const Gap(8),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: theme.brightness == Brightness.dark
                    ? RadialGradient(
                        center: const Alignment(0, -.15),
                        radius: .85,
                        colors: [
                          Colors.white.withValues(alpha: .04),
                          Colors.white.withValues(alpha: .012),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0, .45, 1],
                      )
                    : RadialGradient(
                        center: const Alignment(0, -.15),
                        radius: 1.1,
                        colors: [
                          Colors.white.withValues(alpha: .35),
                          Colors.white.withValues(alpha: .1),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0, .45, 1],
                      ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
                      child: CustomScrollView(
                        physics: const ClampingScrollPhysics(),
                        slivers: [
                          if (!hasAnyProfile && activeProfile.value == null)
                            const EmptyProfilesHomeBody()
                          else
                            MultiSliver(
                              children: [
                                switch (activeProfile) {
                                  AsyncData(value: final profile?) => ProfileTile(
                                    profile: profile,
                                    isMain: true,
                                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  ),
                                  _ => const SizedBox.shrink(),
                                },
                                const SliverToBoxAdapter(child: SwitchProfileHint()),
                                const SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            _VpnStatusBadge(),
                                            Gap(12),
                                            ConnectionButton(),
                                            ActiveProxyDelayIndicator(),
                                            Gap(14),
                                            AutoOptimizePanel(),
                                          ],
                                        ),
                                      ),
                                      ActiveProxyFooter(),
                                      Gap(36),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (hasAnyProfile)
                  Positioned(
                    right: 0,
                    left: 0,
                    bottom: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Flexible(child: LocalProxyHint()),
                        Material(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(16),
                          ),
                          child: InkWell(
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(16),
                              topRight: Radius.circular(16),
                            ),
                            onTap: () => ref.read(bottomSheetsNotifierProvider.notifier).showQuickSettings(),
                            child: Container(
                              height: 32,
                              padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(t.pages.home.quickSettings),
                                  const Gap(4),
                                  const Icon(Icons.arrow_drop_up_rounded, size: 16),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Clear, commercial-VPN-style status pill: Disconnected / Connecting / Connected + server + delay.
class _VpnStatusBadge extends ConsumerWidget {
  const _VpnStatusBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionNotifierProvider).value ?? const Disconnected();
    final activeProxy = ref.watch(activeProxyNotifierProvider).value;
    final isFa = ref.watch(localePreferencesProvider).languageCode == 'fa';
    final theme = Theme.of(context);

    final (Color dotColor, String label) = switch (status) {
      Connected() => () {
          final rawTag = activeProxy?.tag ?? '';
          final name = rawTag.replaceFirst(RegExp(r'§[^]*'), '').trim();
          final delay = activeProxy?.urlTestDelay ?? 0;
          final delayText = ConnectionConst.isValidDelay(delay) ? ' • ${delay}ms' : '';
          final base = isFa ? 'متصل' : 'Connected';
          return (const Color(0xFF10B981), name.isNotEmpty ? '$base • $name$delayText' : base);
        }(),
      Connecting() || HotReloading() || Waiting() => (
          const Color(0xFFF59E0B),
          isFa ? 'در حال اتصال…' : 'Connecting…',
        ),
      Disconnecting() => (
          const Color(0xFFF59E0B),
          isFa ? 'در حال قطع اتصال…' : 'Disconnecting…',
        ),
      NoAvailableProxies() => (
          theme.colorScheme.error,
          isFa ? 'سروری پاسخ نداد' : 'No Working Server',
        ),
      Disconnected() => (
          theme.colorScheme.outline,
          isFa ? 'قطع' : 'Disconnected',
        ),
    };

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: dotColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: dotColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const Gap(8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The logo, the app's name and its version, at the top of the home page.
class HomeTitle extends ConsumerWidget {
  const HomeTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Assets.images.logo.svg(width: 24, height: 24),
        const Gap(8),
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(text: Constants.appName),
              TextSpan(text: " "),
              WidgetSpan(child: AppVersionLabel(), alignment: PlaceholderAlignment.middle),
            ],
          ),
        ),
      ],
    );
  }
}

class AppVersionLabel extends HookConsumerWidget {
  const AppVersionLabel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);

    final version = ref.watch(appInfoProvider).requireValue.presentVersion;
    if (version.isBlank) return const SizedBox();

    return Semantics(
      label: t.common.version,
      button: false,
      child: Container(
        decoration: BoxDecoration(color: theme.colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Text(
          version,
          textDirection: TextDirection.ltr,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSecondaryContainer),
        ),
      ),
    );
  }
}
