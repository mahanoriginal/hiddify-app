import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/features/auto_optimize/model/auto_optimize_models.dart';
import 'package:hiddify/features/auto_optimize/notifier/auto_optimize_notifier.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _optEmerald = Color(0xFF10B981);

/// Prominent one-tap Auto Optimize button + live progress + plain-language summary with Undo.
class AutoOptimizePanel extends ConsumerWidget {
  const AutoOptimizePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasProfile = ref.watch(activeProfileProvider).value != null;
    if (!hasProfile) return const SizedBox.shrink();

    final opt = ref.watch(autoOptimizeProvider);
    final isFa = ref.watch(localePreferencesProvider).languageCode == 'fa';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final buttonLabel = opt.isRunning
        ? (isFa ? 'در حال بهینه‌سازی…' : 'Optimizing…')
        : opt.isOptimized
            ? (isFa ? 'بهینه‌سازی مجدد' : 'Re-Optimize')
            : (isFa ? 'بهینه‌سازی خودکار' : 'Auto Optimize');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: opt.isOptimized
                    ? (isDark ? const Color(0xFF065F46) : const Color(0xFF059669))
                    : _optEmerald,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: opt.isRunning ? null : () => ref.read(autoOptimizeProvider.notifier).run(),
              icon: opt.isRunning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : Icon(opt.isOptimized ? Icons.verified_rounded : Icons.bolt_rounded, size: 20),
              label: Text(
                buttonLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (opt.isRunning) ...[
            const Gap(8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: opt.progress > 0 ? opt.progress : null,
                minHeight: 5,
                color: _optEmerald,
              ),
            ),
            const Gap(4),
            Text(
              opt.statusMessage,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ] else if (opt.summary.isNotEmpty || opt.errorMessage != null) ...[
            const Gap(10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: opt.errorMessage != null
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.45)
                    : (isDark
                        ? const Color(0xFF064E3B).withValues(alpha: 0.35)
                        : const Color(0xFFECFDF5)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: opt.errorMessage != null
                      ? theme.colorScheme.error.withValues(alpha: 0.4)
                      : _optEmerald.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        opt.errorMessage != null ? Icons.info_outline_rounded : Icons.shield_rounded,
                        size: 18,
                        color: opt.errorMessage != null ? theme.colorScheme.error : _optEmerald,
                      ),
                      const Gap(8),
                      Expanded(
                        child: Text(
                          opt.errorMessage ?? opt.summary,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (opt.canUndo) ...[
                        const Gap(6),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => ref.read(autoOptimizeProvider.notifier).undo(),
                          child: Text(
                            isFa ? 'بازگشت' : 'Undo',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: _optEmerald,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (opt.notes.isNotEmpty && opt.errorMessage == null) ...[
                    const Gap(4),
                    Text(
                      opt.notes.join(' • '),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
