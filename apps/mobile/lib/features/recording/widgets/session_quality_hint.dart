import 'package:emotibit/emotibit.dart';
import 'package:flutter/material.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import 'session_metrics.dart';

/// Plain-language advice about how the sensor is placed, from the live
/// signal quality. Nothing technical: tutors only learn whether to adjust
/// the sensor or wait. Movement is never flagged here (it is part of what
/// is being measured).
class SessionQualityHint extends StatelessWidget {
  const SessionQualityHint({
    super.key,
    required this.quality,
    required this.recording,
  });

  final QualityWindow? quality;
  final bool recording;

  /// The message for [q], or null when there is nothing to say yet.
  static SessionHint? hintFor(QualityWindow? q, {required bool recording}) {
    if (q == null || q.eda.reasons.contains(QualityReason.noData)) return null;
    final eda = q.eda.reasons;
    if (q.worn == false) {
      return const SessionHint(
        icon: Icons.back_hand_outlined,
        color: KuuColor.feedbackError,
        text:
            'El sensor parece suelto o no está puesto. Revisa que quede firme '
            'contra la piel.',
      );
    }
    if (eda.contains(QualityReason.noContact) ||
        eda.contains(QualityReason.saturated)) {
      return const SessionHint(
        icon: Icons.touch_app_outlined,
        color: KuuColor.stateAlert,
        text:
            'El sensor no está tocando bien la piel y no mide la sudoración. '
            'Ajústalo; funciona mejor en la yema de los dedos.',
      );
    }
    if (eda.contains(QualityReason.lowSignal)) {
      return const SessionHint(
        icon: Icons.touch_app_outlined,
        color: KuuColor.feedbackInfo,
        text:
            'La señal de sudoración es muy débil. Funciona mejor en la yema '
            'de los dedos.',
      );
    }
    if (eda.contains(QualityReason.settling)) {
      return SessionHint(
        icon: Icons.hourglass_top_rounded,
        color: KuuColor.feedbackInfo,
        text: recording
            ? 'El sensor se está estabilizando (primer minuto).'
            : 'El sensor se está estabilizando. Conviene esperar un minuto, '
                  'tranquilos, antes de iniciar la grabación.',
      );
    }
    return const SessionHint(
      icon: Icons.check_circle_outline_rounded,
      color: KuuColor.feedbackSuccess,
      text: 'El sensor está bien puesto.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final hint = hintFor(quality, recording: recording);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: hint == null
          ? const SizedBox.shrink()
          : Padding(
              key: ValueKey(hint.text),
              padding: const EdgeInsets.only(bottom: KuuSpacing.md),
              child: hint,
            ),
    );
  }
}
