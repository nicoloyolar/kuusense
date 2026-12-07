import 'package:flutter/material.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import '../recording_controller.dart';
import 'session_metrics.dart';

/// Upload result after a recording (nothing while idle).
class SessionUploadStatus extends StatelessWidget {
  const SessionUploadStatus({super.key, required this.controller});
  final RecordingController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    return switch (c.uploadState) {
      UploadState.idle => const SizedBox.shrink(),
      UploadState.uploading => const SessionHint(
        icon: Icons.cloud_upload_outlined,
        color: KuuColor.feedbackInfo,
        text: 'Subiendo la sesión…',
      ),
      UploadState.done => const SessionHint(
        icon: Icons.cloud_done_rounded,
        color: KuuColor.feedbackSuccess,
        text:
            'Sesión subida. Ya se puede ver en el historial y en la plataforma.',
      ),
      UploadState.failed => Container(
        padding: const EdgeInsets.all(KuuSpacing.md),
        decoration: BoxDecoration(
          color: KuuColor.feedbackError.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(KuuRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: KuuColor.feedbackError,
                ),
                const SizedBox(width: KuuSpacing.sm),
                Expanded(
                  child: Text(
                    'No se pudo subir. Los datos siguen en el teléfono y se '
                    'reintentará solo.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if ((c.uploadError ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 32, top: KuuSpacing.xs),
                child: Text(
                  c.uploadError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: c.retryUpload,
                child: const Text('Reintentar'),
              ),
            ),
          ],
        ),
      ),
    };
  }
}
