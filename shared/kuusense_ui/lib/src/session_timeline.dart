import 'package:flutter/material.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'format.dart';
import 'generated/tokens.g.dart';
import 'theme.dart';
import 'session_outcome.dart';
import 'session_surfaces.dart';

// ------------------------------------------------------------------ timeline

/// Marked events: a bar with each event at its moment, then the sequence as
/// a vertical stepper with the minute of each event.
class KuuEventTimeline extends StatelessWidget {
  const KuuEventTimeline({super.key, required this.session});
  final RecordingSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final events = [...session.events]
      ..sort((a, b) => a.atMs.compareTo(b.atMs));
    final total = session.duration.inMilliseconds;
    if (events.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: KuuSpacing.lg),
        child: Column(
          children: [
            KuuIconTile(
              icon: Icons.spa_rounded,
              color: theme.extension<KuuStateColors>()!.stable,
              size: 56,
              round: true,
            ),
            const SizedBox(height: KuuSpacing.md),
            Text(
              'Sesión tranquila: no se marcaron eventos.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) ...[
          _TimelineBar(
            events: events,
            startMs: session.startedAtMs,
            totalMs: total,
          ),
          const SizedBox(height: KuuSpacing.lg),
        ],
        for (final (i, e) in events.indexed)
          _EventRow(
            event: e,
            offset: Duration(milliseconds: e.atMs - session.startedAtMs),
            last: i == events.length - 1,
          ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.offset,
    required this.last,
  });
  final SessionEvent event;
  final Duration offset;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = kuuEventColor(context, event.kind);
    final isNote = event.kind == BehaviorCatalog.noteId;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                formatOffset(offset),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 32,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(kuuEventIcon(event.kind), size: 14, color: color),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: theme.colorScheme.outline.withValues(alpha: 0.7),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: KuuSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: KuuSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isNote ? 'Nota' : event.label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (isNote && (event.note ?? '').isNotEmpty)
                    Text(
                      event.note!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineBar extends StatelessWidget {
  const _TimelineBar({
    required this.events,
    required this.startMs,
    required this.totalMs,
  });
  final List<SessionEvent> events;
  final int startMs, totalMs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: LayoutBuilder(
            builder: (context, c) {
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          theme.colorScheme.outline.withValues(alpha: 0.5),
                          theme.colorScheme.outline,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(KuuRadius.pill),
                    ),
                  ),
                  for (final e in events)
                    Positioned(
                      left:
                          ((e.atMs - startMs) / totalMs).clamp(0.0, 1.0) *
                          (c.maxWidth - 14),
                      child: Tooltip(
                        message:
                            '${formatOffset(Duration(milliseconds: e.atMs - startMs))} · ${e.label}',
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: kuuEventColor(context, e.kind),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.colorScheme.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Row(
          children: [
            Text('Inicio', style: theme.textTheme.bodySmall),
            const Spacer(),
            Text(
              formatOffset(Duration(milliseconds: totalMs)),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ],
    );
  }
}
