import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import '../common/data_table.dart';
import '../common/feedback.dart';
import '../common/panel.dart';
import '../dashboard/session_cells.dart';
import 'browser_download.dart';
import 'dataset_export.dart';

enum _Period {
  all('Todo', null),
  week('Últimos 7 días', 7),
  month('Últimos 30 días', 30),
  quarter('Últimos 90 días', 90),
  year('Último año', 365);

  const _Period(this.label, this.days);
  final String label;
  final int? days;
}

/// Researchers and admins download the dataset (every uploaded session that
/// matches the filters) as one ZIP for the AI team. Only pseudonymous data:
/// NNA codes, never names. Each export is written to the audit log first.
class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.repo, required this.children});
  final KuusenseRepository repo;
  final List<Child> children;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late Future<List<RecordingSession>> _sessions = widget.repo.allSessions();

  /// Selected NNA ids; empty = all.
  final Set<String> _childIds = {};
  _Period _period = _Period.all;
  int _minMinutes = 0;
  double? _maxLoss;
  bool _includeIncomplete = true;
  bool _signals = true;
  bool _originals = true;
  bool _summary = true;
  bool _quality = true;

  KuusenseRepository get repo => widget.repo;
  ExportContent get _content => ExportContent(
    signals: _signals,
    originals: _originals,
    summary: _summary,
    quality: _quality,
  );

  List<RecordingSession> _select(List<RecordingSession> all) {
    final from = _period.days == null
        ? null
        : DateTime.now()
              .subtract(Duration(days: _period.days!))
              .millisecondsSinceEpoch;
    return all.where((s) {
      if (!isExportable(s)) return false;
      if (_childIds.isNotEmpty && !_childIds.contains(s.childId)) return false;
      if (from != null && s.startedAtMs < from) return false;
      if (s.duration.inSeconds < _minMinutes * 60) return false;
      if (_maxLoss != null && (s.stats?.lossPercent ?? 0) > _maxLoss!) {
        return false;
      }
      if (!_includeIncomplete && s.isIncomplete) return false;
      return true;
    }).toList();
  }

  String _filtersSummary(List<RecordingSession> rows, Duration total) {
    final codes = {for (final c in widget.children) c.id: c.code};
    final summary = [
      '${rows.length} sesiones (${formatDuration(total)})',
      'NNA: ${_childIds.isEmpty ? 'todos' : _childIds.map((id) => codes[id] ?? id).join(', ')}',
      'período: ${_period.label.toLowerCase()}',
      if (_minMinutes > 0) 'mín. $_minMinutes min',
      if (_maxLoss != null) 'pérdida ≤ ${_maxLoss!.toStringAsFixed(0)}%',
      if (!_includeIncomplete) 'sin incompletas',
    ].join(' · ');
    // The audit rule caps the summary; a long list of NNA must not block
    // the export.
    return summary.length <= AuditEntry.maxSummaryLength
        ? summary
        : '${summary.substring(0, AuditEntry.maxSummaryLength - 1)}…';
  }

  Future<void> _export(List<RecordingSession> rows, Duration total) async {
    if (rows.length > AuditEntry.maxSessions) {
      showMessage(
        context,
        'Son más de ${AuditEntry.maxSessions} sesiones. Usa filtros para exportar por partes.',
      );
      return;
    }
    final children = {for (final c in widget.children) c.id: c};
    final exporter = DatasetExporter(fetch: repo.fileBytes);
    final progress = ValueNotifier<(int, int)>((0, rows.length));
    final navigator = Navigator.of(context);
    var dialogOpen = true;
    unawaited(
      showKuuDialog<void>(
        context,
        dismissible: false,
        builder: (_) => _ProgressDialog(progress: progress),
      ).whenComplete(() => dialogOpen = false),
    );
    try {
      // Logged first: an export that cannot be recorded does not happen.
      await repo.logAudit(
        AuditAction.exportDataset,
        sessions: [for (final s in rows) AuditEntry.sessionKey(s)],
        files: _content.labels,
        summary: _filtersSummary(rows, total),
      );
      final bytes = await exporter.build(
        sessions: rows,
        children: children,
        content: _content,
        onProgress: (done, all) => progress.value = (done, all),
      );
      saveBytes(bytes, '${exporter.rootName()}.zip');
      if (dialogOpen) navigator.pop();
      if (mounted) {
        showMessage(
          context,
          'Dataset listo: ${rows.length} sesiones, ${_formatBytes(bytes.length)}.',
        );
      }
    } catch (e, st) {
      debugPrint('export failed: $e\n$st');
      if (dialogOpen) navigator.pop();
      if (mounted) showMessage(context, errorMessage(e));
    } finally {
      progress.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<RecordingSession>>(
      future: _sessions,
      builder: (context, snap) {
        if (snap.hasError) {
          return KuuPageBody(
            children: [
              _header(null),
              const SizedBox(height: KuuSpacing.lg),
              KuuPanel(
                child: Text(
                  'No se pudieron cargar las sesiones. Revisa tu conexión e inténtalo de nuevo.',
                ),
              ),
            ],
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!;
        final rows = _select(all);
        final pending = all.where((s) => !isExportable(s)).length;
        final total = rows.fold(Duration.zero, (d, s) => d + s.duration);
        final events = rows.fold(0, (n, s) => n + s.events.length);
        final bytes = total.inSeconds * _content.bytesPerSecond;
        final canExport =
            rows.isNotEmpty && (_signals || _originals || _summary || _quality);

        return KuuPageBody(
          children: [
            _header(
              FilledButton.icon(
                onPressed: canExport ? () => _export(rows, total) : null,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Descargar ZIP'),
              ),
            ),
            const SizedBox(height: KuuSpacing.lg),
            KuuGrid(
              children: [
                KuuStatCard(
                  label: 'Sesiones',
                  value: '${rows.length}',
                  icon: Icons.monitor_heart_rounded,
                  color: KuuColor.brandPrimary,
                  hint: pending == 0
                      ? 'Todas las disponibles'
                      : '$pending en curso o sin archivos, no se incluyen',
                ),
                KuuStatCard(
                  label: 'Horas grabadas',
                  value: formatDurationShort(total),
                  icon: Icons.schedule_rounded,
                  color: KuuColor.brandHighlight,
                ),
                KuuStatCard(
                  label: 'Conductas marcadas',
                  value: '$events',
                  icon: Icons.flag_rounded,
                  color: KuuColor.stateAlert,
                ),
                KuuStatCard(
                  label: 'Tamaño aprox.',
                  value: _formatBytes(bytes.round()),
                  icon: Icons.folder_zip_rounded,
                  color: KuuColor.brandSecondary,
                  hint: 'Archivo ZIP comprimido',
                ),
              ],
            ),
            const SizedBox(height: KuuSpacing.lg),
            LayoutBuilder(
              builder: (context, c) {
                final filters = _filtersPanel();
                final content = _contentPanel();
                if (c.maxWidth < 900) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      filters,
                      const SizedBox(height: KuuSpacing.md),
                      content,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: filters),
                    const SizedBox(width: KuuSpacing.md),
                    Expanded(flex: 2, child: content),
                  ],
                );
              },
            ),
            const SizedBox(height: KuuSpacing.lg),
            _table(rows),
          ],
        );
      },
    );
  }

  Widget _header(Widget? action) => KuuPageHeader(
    title: 'Exportar dataset',
    subtitle:
        'Descarga en un solo ZIP las sesiones para el equipo de IA. Solo datos '
        'seudónimos. Cada descarga queda registrada.',
    actions: [
      IconButton(
        tooltip: 'Actualizar',
        onPressed: () => setState(() => _sessions = repo.allSessions()),
        icon: const Icon(Icons.refresh_rounded),
      ),
      ?action,
    ],
  );

  Widget _filtersPanel() {
    final theme = Theme.of(context);
    final codes = [...widget.children]
      ..sort((a, b) => a.code.compareTo(b.code));
    return KuuPanel(
      title: 'Filtros',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('NNA', style: theme.textTheme.labelLarge),
          const SizedBox(height: KuuSpacing.sm),
          Wrap(
            spacing: KuuSpacing.sm,
            runSpacing: KuuSpacing.sm,
            children: [
              FilterChip(
                label: const Text('Todos'),
                selected: _childIds.isEmpty,
                onSelected: (_) => setState(_childIds.clear),
              ),
              for (final c in codes)
                FilterChip(
                  label: Text(c.code),
                  selected: _childIds.contains(c.id),
                  onSelected: (on) => setState(
                    () => on ? _childIds.add(c.id) : _childIds.remove(c.id),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KuuSpacing.lg),
          Wrap(
            spacing: KuuSpacing.sm,
            runSpacing: KuuSpacing.md,
            children: [
              KuuFilter<_Period>(
                label: 'Período',
                value: _period,
                options: [for (final p in _Period.values) (p, p.label)],
                onChanged: (v) => setState(() => _period = v),
                width: 190,
              ),
              KuuFilter<int>(
                label: 'Duración mínima',
                value: _minMinutes,
                options: const [
                  (0, 'Sin mínimo'),
                  (1, '1 min'),
                  (5, '5 min'),
                  (10, '10 min'),
                  (30, '30 min'),
                ],
                onChanged: (v) => setState(() => _minMinutes = v),
                width: 170,
              ),
              KuuFilter<double?>(
                label: 'Pérdida de datos máx.',
                value: _maxLoss,
                options: const [
                  (null, 'Sin límite'),
                  (1.0, 'Hasta 1%'),
                  (5.0, 'Hasta 5%'),
                  (10.0, 'Hasta 10%'),
                ],
                onChanged: (v) => setState(() => _maxLoss = v),
                width: 190,
              ),
            ],
          ),
          const SizedBox(height: KuuSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _includeIncomplete,
            onChanged: (v) => setState(() => _includeIncomplete = v),
            title: const Text('Incluir sesiones incompletas'),
            subtitle: const Text(
              'Las que se cerraron solas. Sus datos hasta el cierre son válidos.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _contentPanel() => KuuPanel(
    title: 'Contenido del ZIP',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _check(
          'Señales separadas',
          'Un archivo por señal (EDA, pulso, temperatura, movimiento…), '
              'en el formato del DataParser oficial. Recomendado para la IA.',
          _signals,
          (v) => setState(() => _signals = v),
        ),
        _check(
          'Originales del EmotiBit',
          'raw.csv y sync.csv tal como se grabaron.',
          _originals,
          (v) => setState(() => _originals = v),
        ),
        _check(
          'Resumen por segundo',
          'Frecuencia cardíaca, EDA, temperatura, movimiento y batería.',
          _summary,
          (v) => setState(() => _summary = v),
        ),
        _check(
          'Calidad de señal',
          'Cada 10 s, si la EDA y el pulso sirven y por qué (sin contacto, '
              'movimiento…). Permite entrenar solo con tramos buenos.',
          _quality,
          (v) => setState(() => _quality = v),
        ),
        const SizedBox(height: KuuSpacing.sm),
        const MutedText(
          'Siempre se incluyen: LEEME.txt (explica cada archivo), sesiones.csv, '
          'conductas.csv y cortes.csv.',
        ),
      ],
    ),
  );

  Widget _check(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: value,
    onChanged: (v) => onChanged(v ?? false),
    title: Text(title),
    subtitle: Text(subtitle),
  );

  Widget _table(List<RecordingSession> rows) {
    final codes = {for (final c in widget.children) c.id: c.code};
    return KuuPanel(
      title: 'Sesiones incluidas',
      padding: EdgeInsets.zero,
      child: KuuDataTable<RecordingSession>(
        embedded: true,
        rows: rows,
        rowKey: (s) => AuditEntry.sessionKey(s),
        initialSort: 1,
        initialAscending: false,
        minWidth: 820,
        emptyText: 'Ninguna sesión cumple los filtros.',
        columns: [
          KuuColumn(
            label: 'NNA',
            flex: 2,
            sortBy: (s) => codes[s.childId] ?? '',
            cell: (s) => Text(
              codes[s.childId] ?? '—',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          KuuColumn(
            label: 'Fecha',
            flex: 3,
            sortBy: (s) => s.startedAtMs,
            cell: (s) => SessionWhenCell(s),
          ),
          KuuColumn(
            label: 'Duración',
            flex: 2,
            sortBy: (s) => s.duration.inSeconds,
            cell: (s) => Text(formatDuration(s.duration)),
          ),
          KuuColumn(
            label: 'Conductas',
            flex: 1,
            alignEnd: true,
            sortBy: (s) => s.events.length,
            cell: (s) => Text('${s.events.length}'),
          ),
          KuuColumn(
            label: 'Pérdida',
            flex: 1,
            alignEnd: true,
            sortBy: (s) => s.stats?.lossPercent ?? 0,
            cell: (s) => s.stats == null
                ? const MutedText('—')
                : Text(
                    '${s.stats!.lossPercent.toStringAsFixed(1).replaceAll('.', ',')}%',
                  ),
          ),
          KuuColumn(
            label: 'Estado',
            flex: 2,
            sortBy: (s) => s.isIncomplete ? 1 : 0,
            cell: (s) => SessionStateBadge(s),
          ),
        ],
      ),
    );
  }
}

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog({required this.progress});
  final ValueNotifier<(int, int)> progress;

  @override
  Widget build(BuildContext context) => KuuDialog(
    icon: Icons.folder_zip_rounded,
    title: 'Preparando el dataset',
    content: ValueListenableBuilder<(int, int)>(
      valueListenable: progress,
      builder: (context, p, _) {
        final (done, total) = p;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: total == 0 ? null : done / total),
            const SizedBox(height: KuuSpacing.sm),
            MutedText(
              done < total
                  ? 'Sesión ${done + 1} de $total. No cierres esta pestaña.'
                  : 'Comprimiendo…',
            ),
          ],
        );
      },
    ),
    primaryLabel: 'Preparando…',
    onPrimary: null,
    busy: true,
  );
}

/// `850 KB`, `12,4 MB`, `1,25 GB` (decimal comma).
String _formatBytes(int b) {
  const mb = 1024 * 1024;
  final text = b < mb
      ? '${(b / 1024).ceil()} KB'
      : b < 1024 * mb
      ? '${(b / mb).toStringAsFixed(1)} MB'
      : '${(b / mb / 1024).toStringAsFixed(2)} GB';
  return text.replaceAll('.', ',');
}
