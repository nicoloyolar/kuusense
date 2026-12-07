import 'dart:io';

import 'package:emotibit/emotibit.dart';
import 'package:flutter/material.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import 'recording_controller.dart';
import 'session_context_sheet.dart';
import 'sparkline.dart';
import 'widgets/recording_clock.dart';
import 'widgets/session_hero_card.dart';
import 'widgets/session_markers_card.dart';
import 'widgets/session_metrics.dart';
import 'widgets/session_upload_status.dart';

class SessionScreen extends StatelessWidget {
  const SessionScreen({super.key, required this.controller});
  final RecordingController controller;

  /// EDA at or below this reads as "no skin contact" (the device reports
  /// about 0.03 µS when the electrodes touch nothing).
  static const _noContactEda = 0.05;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    String fmt(double? v, [int d = 1]) =>
        v == null ? '—' : v.toStringAsFixed(d);
    final eda = c.latest[TypeTag.eda];
    final battery = c.latest[TypeTag.batteryPercent];

    return Scaffold(
      appBar: AppBar(
        title: Text(c.isRecording ? 'Grabando' : 'En vivo'),
        actions: [
          // iPhone keeps the screen on while recording; a black screen
          // saves battery and avoids accidental taps.
          if (c.isRecording && Platform.isIOS)
            IconButton(
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  opaque: true,
                  pageBuilder: (_, _, _) => _DimmedScreen(controller: c),
                ),
              ),
              icon: const Icon(Icons.dark_mode_outlined),
              tooltip: 'Oscurecer pantalla',
            ),
          if (!c.isRecording)
            IconButton(
              onPressed: c.disconnect,
              icon: const Icon(Icons.link_off_rounded),
              tooltip: 'Desconectar',
            ),
        ],
      ),
      bottomNavigationBar: _BottomAction(controller: c),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          KuuSpacing.md,
          KuuSpacing.xs,
          KuuSpacing.md,
          KuuSpacing.lg,
        ),
        children: [
          if (c.isReconnecting) ...[
            _ReconnectingBanner(controller: c),
            const SizedBox(height: KuuSpacing.md),
          ],
          SessionHeroCard(controller: c),
          const SizedBox(height: KuuSpacing.md),
          if (eda != null && eda <= _noContactEda) ...[
            const SessionHint(
              icon: Icons.touch_app_outlined,
              color: KuuColor.stateAlert,
              text:
                  'La EDA casi no marca: puede que el sensor no esté tocando bien la piel. '
                  'Ajústalo en la yema de los dedos.',
            ),
            const SizedBox(height: KuuSpacing.md),
          ],
          Row(
            children: [
              Expanded(
                child: SessionMetric(
                  label: 'EDA',
                  value: fmt(eda, 2),
                  unit: 'µS',
                  icon: Icons.water_drop_rounded,
                  color: KuuColor.brandHighlight,
                ),
              ),
              const SizedBox(width: KuuSpacing.sm),
              Expanded(
                child: SessionMetric(
                  label: 'Temp.',
                  value: fmt(c.temperature),
                  unit: '°C',
                  icon: Icons.thermostat_rounded,
                  color: KuuColor.stateAlert,
                ),
              ),
              const SizedBox(width: KuuSpacing.sm),
              Expanded(
                child: SessionMetric(
                  label: 'Batería',
                  value: fmt(battery, 0),
                  unit: '%',
                  icon: _batteryIcon(battery),
                  color: battery != null && battery < 20
                      ? KuuColor.feedbackError
                      : KuuColor.brandSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: KuuSpacing.md),
          KuuSurface(
            child: Padding(
              padding: const EdgeInsets.all(KuuSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Señales en vivo',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: KuuSpacing.md),
                  SessionSignalLabel(
                    color: KuuColor.brandSecondary,
                    title: 'Pulso',
                    subtitle: 'PPG infrarrojo',
                  ),
                  const SizedBox(height: KuuSpacing.xs),
                  Sparkline(
                    values: c.traces[TypeTag.ppgInfrared]!,
                    color: KuuColor.brandSecondary,
                    height: 72,
                  ),
                  const SizedBox(height: KuuSpacing.md),
                  SessionSignalLabel(
                    color: KuuColor.brandPrimary,
                    title: 'Actividad electrodérmica',
                    subtitle: 'EDA',
                  ),
                  const SizedBox(height: KuuSpacing.xs),
                  Sparkline(
                    values: c.traces[TypeTag.eda]!,
                    color: KuuColor.brandPrimary,
                    height: 72,
                  ),
                ],
              ),
            ),
          ),
          if (c.isRecording) ...[
            const SizedBox(height: KuuSpacing.md),
            SessionMarkersCard(controller: c),
          ] else ...[
            const SizedBox(height: KuuSpacing.md),
            SessionUploadStatus(controller: c),
          ],
        ],
      ),
    );
  }
}

IconData _batteryIcon(double? pct) => switch (pct) {
  null => Icons.battery_unknown_rounded,
  < 20 => Icons.battery_alert_rounded,
  < 50 => Icons.battery_3_bar_rounded,
  < 80 => Icons.battery_5_bar_rounded,
  _ => Icons.battery_full_rounded,
};

/// Main action pinned at the bottom: start, or stop and upload.
class _BottomAction extends StatelessWidget {
  const _BottomAction({required this.controller});
  final RecordingController controller;

  Future<void> _start(BuildContext context) async {
    final ctx = await showSessionContextSheet(context);
    if (ctx != null) await controller.startRecording(context: ctx);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final recording = c.isRecording;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KuuSpacing.md,
            KuuSpacing.sm + KuuSpacing.xs,
            KuuSpacing.md,
            KuuSpacing.sm + KuuSpacing.xs,
          ),
          child: recording
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: KuuColor.statePreCrisis,
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: c.stopRecording,
                  icon: const Icon(Icons.stop_rounded),
                  label: Text('Detener y subir · ${recordingClock(c.elapsed)}'),
                )
              : FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed:
                      c.isConnected && c.uploadState != UploadState.uploading
                      ? () => _start(context)
                      : null,
                  icon: const Icon(Icons.fiber_manual_record_rounded),
                  label: const Text('Iniciar grabación'),
                ),
        ),
      ),
    );
  }
}

class _ReconnectingBanner extends StatelessWidget {
  const _ReconnectingBanner({required this.controller});
  final RecordingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.errorContainer,
      child: ListTile(
        leading: const SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text(
          'Reconectando con el EmotiBit…',
          style: TextStyle(color: theme.colorScheme.onErrorContainer),
        ),
        subtitle: Text(
          'La grabación sigue. Revisa que el EmotiBit esté encendido y cerca '
          'del WiFi. Se cerrará en ${recordingClock(controller.reconnectTimeLeft)} si no vuelve.',
          style: TextStyle(color: theme.colorScheme.onErrorContainer),
        ),
      ),
    );
  }
}

/// Black screen shown on iPhone during a recording; tap to go back.
class _DimmedScreen extends StatelessWidget {
  const _DimmedScreen({required this.controller});
  final RecordingController controller;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: Theme.of(context).colorScheme.scrim,
        child: Center(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              if (!controller.isRecording) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) Navigator.of(context).maybePop();
                });
              }
              return Text(
                controller.isReconnecting
                    ? 'Reconectando…  toca para volver'
                    : 'Grabando ${recordingClock(controller.elapsed)}  ·  toca para volver',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
