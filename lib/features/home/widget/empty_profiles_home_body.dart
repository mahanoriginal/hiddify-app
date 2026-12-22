import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _optEmerald = Color(0xFF10B981);

class EmptyProfilesHomeBody extends HookConsumerWidget {
  const EmptyProfilesHomeBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final isFa = ref.watch(localePreferencesProvider).languageCode == 'fa';
    final theme = Theme.of(context);

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: _optEmerald.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.shield_outlined, size: 38, color: _optEmerald),
            ),
            const Gap(16),
            Text(
              isFa ? 'در ۲ مرحله ساده وصل شوید' : 'Get Connected in 2 Steps',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const Gap(8),
            Text(
              isFa
                  ? 'نیازی به تنظیمات پیچیده نیست — لینک اشتراک را اضافه کنید و بهینه‌سازی خودکار را بزنید.'
                  : 'No technical setup needed — add your subscription link, then tap Auto Optimize.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const Gap(20),
            _StepCard(
              stepNumber: '1',
              title: isFa ? 'لینک اشتراک VPN را کپی کنید' : 'Copy your VPN subscription link',
              subtitle: isFa
                  ? 'لینک vless / subscription خود را از تلگرام یا سرویس‌دهنده کپی کنید.'
                  : 'Copy your subscription or config link from Telegram or your provider.',
            ),
            const Gap(10),
            _StepCard(
              stepNumber: '2',
              title: isFa ? 'دکمه زیر را بزنید و وصل شوید' : 'Tap Add Subscription & Connect',
              subtitle: isFa
                  ? 'گزینه «افزودن از کلیپ‌بورد» را بزنید تا سریع‌ترین سرور خودکار انتخاب شود.'
                  : 'Choose "Add from clipboard" — then tap Auto Optimize for maximum speed.',
            ),
            const Gap(22),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _optEmerald,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                icon: const Icon(Icons.add_link_rounded),
                label: Text(
                  isFa ? 'افزودن لینک اشتراک' : t.pages.profiles.add,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.stepNumber,
    required this.title,
    required this.subtitle,
  });

  final String stepNumber;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: _optEmerald, shape: BoxShape.circle),
            child: Text(
              stepNumber,
              style: theme.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const Gap(2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
