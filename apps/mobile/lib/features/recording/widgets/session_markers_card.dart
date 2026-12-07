import 'package:flutter/material.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import '../recording_controller.dart';
import 'recording_clock.dart';

/// While recording: one-tap behavior markers, a free note and the latest
/// marks with undo.
class SessionMarkersCard extends StatelessWidget {
  const SessionMarkersCard({super.key, required this.controller});
  final RecordingController controller;

  Future<void> _askNote(BuildContext context) async {
    final text = TextEditingController();
    final note = await showKuuDialog<String>(
      context,
      builder: (ctx) => KuuDialog(
        icon: Icons.edit_note_rounded,
        title: 'Agregar nota',
        message: 'Lo que observaste, sin nombres ni datos que identifiquen.',
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: SessionEvent.maxNoteLength,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Ej.: se calmó con música suave',
          ),
        ),
        primaryLabel: 'Agregar',
        onPrimary: () => Navigator.pop(ctx, text.text),
        secondaryLabel: 'Cancelar',
        onSecondary: () => Navigator.pop(ctx),
      ),
    );
    if (note != null && note.trim().isNotEmpty) {
      controller.addEvent(BehaviorCatalog.noteId, note: note);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final startedAt = c.session?.startedAtMs ?? 0;
    return KuuSurface(
      child: Padding(
        padding: const EdgeInsets.all(KuuSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '¿Qué observas?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Toca para marcar el momento en la grabación.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: KuuSpacing.md),
            LayoutBuilder(
              builder: (context, box) {
                final w = (box.maxWidth - KuuSpacing.sm) / 2;
                return Wrap(
                  spacing: KuuSpacing.sm,
                  runSpacing: KuuSpacing.sm,
                  children: [
                    for (final m in BehaviorCatalog.markers)
                      SizedBox(
                        width: w,
                        child: _MarkerButton(
                          label: m.label,
                          onTap: () => c.addEvent(m.id),
                        ),
                      ),
                    SizedBox(
                      width: w,
                      child: _MarkerButton(
                        label: 'Nota',
                        icon: Icons.edit_note_rounded,
                        outlined: true,
                        onTap: () => _askNote(context),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (c.events.isNotEmpty) ...[
              const SizedBox(height: KuuSpacing.md),
              Divider(color: scheme.outlineVariant, height: 1),
              const SizedBox(height: KuuSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Marcado (${c.events.length})',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: c.undoLastEvent,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('Deshacer último'),
                  ),
                ],
              ),
              for (final e in c.events.reversed.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: KuuSpacing.xs),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KuuSpacing.sm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(KuuRadius.pill),
                        ),
                        child: Text(
                          recordingClock(
                            Duration(milliseconds: e.atMs - startedAt),
                          ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: KuuSpacing.sm),
                      Expanded(
                        child: Text(
                          e.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MarkerButton extends StatelessWidget {
  const _MarkerButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.outlined = false,
  });
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: outlined
          ? Colors.transparent
          : scheme.primary.withValues(alpha: 0.07),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KuuRadius.md),
        side: BorderSide(
          color: outlined
              ? scheme.outline
              : scheme.primary.withValues(alpha: 0.18),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KuuSpacing.sm,
              vertical: KuuSpacing.sm,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
