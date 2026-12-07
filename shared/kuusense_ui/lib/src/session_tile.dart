import 'package:flutter/material.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'format.dart';
import 'generated/tokens.g.dart';
import 'session_outcome.dart';
import 'session_surfaces.dart';

// ------------------------------------------------------------------ session list item

/// A session in a list: outcome stripe, time and duration, place, context,
/// events and outcome. [title] is the child's code (web) or nickname.
class KuuSessionTile extends StatelessWidget {
  const KuuSessionTile({
    super.key,
    required this.session,
    required this.onTap,
    this.title,
    this.compact = false,
    this.trailingStatus,
  });

  final RecordingSession session;
  final VoidCallback onTap;

  /// Shown above the context line; null shows only the context.
  final String? title;

  /// Phone layout: badges go under the text instead of on the right.
  final bool compact;

  /// Optional extra widget (e.g. upload state icon).
  final Widget? trailingStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = session;
    final outcome = SessionOutcome.of(s);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final badges = Wrap(
      spacing: KuuSpacing.sm,
      runSpacing: KuuSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (s.events.isNotEmpty)
          KuuPill(
            icon: Icons.flag_rounded,
            text: '${s.events.length} eventos',
            color: theme.colorScheme.primary,
          ),
        KuuOutcomeBadge(outcome: outcome),
        if (s.isIncomplete) KuuIncompletePill(session: s),
        ?trailingStatus,
      ],
    );

    return KuuSurface(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(KuuSpacing.md),
        child: Row(
          children: [
            Container(
              width: 5,
              height: compact ? 72 : 56,
              decoration: BoxDecoration(
                color: outcome.color(context),
                borderRadius: BorderRadius.circular(KuuRadius.pill),
              ),
            ),
            const SizedBox(width: KuuSpacing.md),
            SizedBox(
              width: compact ? 60 : 72,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatTime(s.startedAtMs),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  // Short and scaled down so it never wraps to two lines.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatDurationShort(s.duration),
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: KuuSpacing.md),
              KuuIconTile(
                icon: kuuPlaceIcon(s.context.place),
                color: KuuColor.brandHighlight,
                size: 44,
              ),
            ],
            const SizedBox(width: KuuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title!,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (title != null) const SizedBox(height: 2),
                  Text(
                    contextSummary(s.context),
                    style: title == null ? theme.textTheme.bodyMedium : muted,
                  ),
                  if (compact) ...[
                    const SizedBox(height: KuuSpacing.sm),
                    badges,
                  ],
                ],
              ),
            ),
            if (!compact) ...[const SizedBox(width: KuuSpacing.md), badges],
            const SizedBox(width: KuuSpacing.sm),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
