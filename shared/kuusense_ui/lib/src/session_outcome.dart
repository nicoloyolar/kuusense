import 'package:flutter/material.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'theme.dart';

// ------------------------------------------------------------------ outcome

/// How a session went, from the events marked in it (traffic-light colors).
/// Until the AI model exists this is derived only from the tutor's marks.
enum SessionOutcome {
  calm('Tranquila'),
  mild('Episodio leve'),
  crisis('Crisis');

  const SessionOutcome(this.label);
  final String label;

  static const _mildKinds = {
    'restless',
    'coversEars',
    'repetitiveMovement',
    'crying',
  };

  static SessionOutcome of(RecordingSession s) {
    final kinds = s.events.map((e) => e.kind).toSet();
    if (kinds.contains('crisisStart')) return crisis;
    if (kinds.any(_mildKinds.contains)) return mild;
    return calm;
  }

  Color color(BuildContext context) {
    final state = Theme.of(context).extension<KuuStateColors>()!;
    return switch (this) {
      calm => state.stable,
      mild => state.alert,
      crisis => state.preCrisis,
    };
  }
}

IconData kuuPlaceIcon(SessionPlace? p) => switch (p) {
  SessionPlace.home => Icons.home_rounded,
  SessionPlace.school => Icons.school_rounded,
  SessionPlace.therapy => Icons.psychology_rounded,
  SessionPlace.other || null => Icons.place_rounded,
};

IconData kuuEventIcon(String kind) => switch (kind) {
  'crisisStart' => Icons.bolt_rounded,
  'crisisEnd' || 'calmed' => Icons.spa_rounded,
  'strategyApplied' => Icons.lightbulb_rounded,
  'crying' => Icons.water_drop_rounded,
  'coversEars' => Icons.hearing_disabled_rounded,
  BehaviorCatalog.noteId => Icons.edit_note_rounded,
  _ => Icons.flag_rounded,
};

Color kuuEventColor(BuildContext context, String kind) {
  final scheme = Theme.of(context).colorScheme;
  final state = Theme.of(context).extension<KuuStateColors>()!;
  return switch (kind) {
    'crisisStart' || 'crying' => state.preCrisis,
    'crisisEnd' || 'calmed' => state.stable,
    'strategyApplied' => scheme.secondary,
    BehaviorCatalog.noteId => scheme.onSurfaceVariant,
    _ => state.alert,
  };
}
