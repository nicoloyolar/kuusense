import 'package:flutter/material.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'session_outcome.dart';

// ------------------------------------------------------------------ activity

/// One bar per day (last [days] days): height = sessions that day, color =
/// the worst outcome of the day.
class KuuActivityBars extends StatelessWidget {
  const KuuActivityBars({
    super.key,
    required this.sessions,
    this.days = 14,
    this.height = 44,
  });
  final List<RecordingSession> sessions;
  final int days;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final counts = List.filled(days, 0);
    final worst = List<SessionOutcome?>.filled(days, null);
    for (final s in sessions) {
      final d = DateUtils.dateOnly(
        DateTime.fromMillisecondsSinceEpoch(s.startedAtMs),
      );
      final i = days - 1 - today.difference(d).inDays;
      if (i < 0 || i >= days) continue;
      counts[i]++;
      final o = SessionOutcome.of(s);
      if (worst[i] == null || o.index > worst[i]!.index) worst[i] = o;
    }
    final maxCount = counts.fold<int>(1, (a, b) => b > a ? b : a);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Tooltip(
                message: counts[i] == 0
                    ? 'Sin sesiones'
                    : '${counts[i]} ${counts[i] == 1 ? 'sesión' : 'sesiones'} · ${worst[i]!.label}',
                child: Container(
                  height: counts[i] == 0
                      ? 6
                      : 10 + (height - 10) * counts[i] / maxCount,
                  decoration: BoxDecoration(
                    color:
                        worst[i]?.color(context) ??
                        theme.colorScheme.outline.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
