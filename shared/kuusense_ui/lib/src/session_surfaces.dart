import 'package:flutter/material.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'format.dart';
import 'generated/tokens.g.dart';
import 'theme.dart';
import 'session_outcome.dart';

// ------------------------------------------------------------------ surfaces

/// White rounded surface with a soft brand-tinted shadow; lifts on hover
/// (web) when tappable.
class KuuSurface extends StatefulWidget {
  const KuuSurface({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<KuuSurface> createState() => _KuuSurfaceState();
}

class _KuuSurfaceState extends State<KuuSurface> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lifted = _hover && widget.onTap != null;
    final radius = BorderRadius.circular(KuuRadius.lg);
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, lifted ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: radius,
          border: Border.all(
            color: theme.colorScheme.outline.withValues(
              alpha: lifted ? 0 : 0.7,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: KuuColor.brandPrimary.withValues(
                alpha: lifted ? 0.16 : 0.06,
              ),
              blurRadius: lifted ? 28 : 16,
              offset: Offset(0, lifted ? 12 : 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onTap,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Icon on a soft tinted square (or circle).
class KuuIconTile extends StatelessWidget {
  const KuuIconTile({
    super.key,
    required this.icon,
    required this.color,
    required this.size,
    this.round = false,
  });
  final IconData icon;
  final Color color;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0.08)],
      ),
      borderRadius: BorderRadius.circular(round ? size : KuuRadius.md),
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// Small tinted pill with an icon and text.
/// Warns that a session has missing data: connection drops and/or it ended
/// by itself. Empty when the session is complete.
class KuuDataGapsNote extends StatelessWidget {
  const KuuDataGapsNote({super.key, required this.session});
  final RecordingSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    if (!s.isIncomplete && s.gaps.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final lines = [
      if (s.isIncomplete) sessionEndReasonLabel(s.endReason),
      if (s.gaps.isNotEmpty) sessionGapsSummary(s.gaps),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: KuuSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: KuuSpacing.xs),
          Expanded(
            child: Text(
              lines.join('\n'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marks a session that ended by itself (device lost or app closed).
class KuuIncompletePill extends StatelessWidget {
  const KuuIncompletePill({super.key, required this.session});
  final RecordingSession session;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: sessionEndReasonLabel(session.endReason),
    child: KuuPill(
      icon: Icons.warning_amber_rounded,
      text: 'Incompleta',
      color: Theme.of(context).colorScheme.error,
    ),
  );
}

class KuuPill extends StatelessWidget {
  const KuuPill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: KuuSpacing.md, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(KuuRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: KuuSpacing.xs),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Colored tag with the outcome of a session.
class KuuOutcomeBadge extends StatelessWidget {
  const KuuOutcomeBadge({super.key, required this.outcome});
  final SessionOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final color = outcome.color(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KuuSpacing.md,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(KuuRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: KuuSpacing.xs),
          Text(
            outcome.label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// "Última sesión: …" strip with the outcome color.
class KuuLastOutcome extends StatelessWidget {
  const KuuLastOutcome({super.key, required this.outcome});
  final SessionOutcome? outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = outcome?.color(context) ?? theme.colorScheme.outline;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KuuSpacing.md,
        vertical: KuuSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(KuuRadius.md),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: KuuSpacing.sm),
          Expanded(
            child: Text(
              outcome == null
                  ? 'Aún sin sesiones'
                  : 'Última sesión: ${outcome!.label.toLowerCase()}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A big number with a label under it.
class KuuFigure extends StatelessWidget {
  const KuuFigure({
    super.key,
    required this.value,
    required this.label,
    this.highlight = false,
  });
  final String value, label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = theme.extension<KuuStateColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: highlight ? state.preCrisis : null,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Legend of the traffic-light outcome colors.
class KuuOutcomeLegend extends StatelessWidget {
  const KuuOutcomeLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: KuuSpacing.md,
      children: [
        for (final o in SessionOutcome.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: o.color(context),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: KuuSpacing.xs),
              Text(o.label, style: theme.textTheme.bodySmall),
            ],
          ),
      ],
    );
  }
}
