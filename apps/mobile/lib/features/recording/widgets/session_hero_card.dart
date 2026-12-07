import 'package:emotibit/emotibit.dart';
import 'package:flutter/material.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import '../recording_controller.dart';
import 'recording_clock.dart';

/// Brand gradient card: who and which device, live state, heart rate and,
/// while recording, the session clock.
class SessionHeroCard extends StatelessWidget {
  const SessionHeroCard({super.key, required this.controller});
  final RecordingController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final hr = c.latest[TypeTag.heartRate];
    const onBrand = KuuColor.lightSurface;
    final soft = onBrand.withValues(alpha: 0.75);
    return Container(
      padding: const EdgeInsets.all(KuuSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(KuuRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [KuuColor.brandHighlight, KuuColor.brandPrimary],
        ),
        boxShadow: [
          BoxShadow(
            color: KuuColor.brandPrimary.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LiveDot(
                color: c.isRecording
                    ? KuuColor.statePreCrisis
                    : KuuColor.brandSecondary,
              ),
              const SizedBox(width: KuuSpacing.sm),
              Text(
                c.isReconnecting
                    ? 'Reconectando…'
                    : c.isRecording
                    ? 'Grabando'
                    : 'Conectado',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: onBrand,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  c.connection?.device.deviceId ?? 'EmotiBit',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: soft),
                ),
              ),
            ],
          ),
          if (c.childLabel != null) ...[
            const SizedBox(height: KuuSpacing.xs),
            Text(
              c.childLabel!,
              style: theme.textTheme.titleLarge?.copyWith(
                color: onBrand,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          const SizedBox(height: KuuSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.favorite_rounded, color: soft, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          'Frecuencia cardíaca',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: soft,
                          ),
                        ),
                      ],
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: hr == null ? '—' : hr.toStringAsFixed(0),
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: onBrand,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: '  bpm',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (c.isRecording)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KuuSpacing.md,
                    vertical: KuuSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: onBrand.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(KuuRadius.pill),
                  ),
                  child: Text(
                    recordingClock(c.elapsed),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: onBrand,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Small pulsing dot (live indicator).
class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color});
  final Color color;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 14,
    child: AnimatedBuilder(
      animation: _anim,
      builder: (_, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 6 + 8 * _anim.value,
            height: 6 + 8 * _anim.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.5 * (1 - _anim.value)),
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              border: Border.all(color: KuuColor.lightSurface, width: 1.5),
            ),
          ),
        ],
      ),
    ),
  );
}
