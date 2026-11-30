import 'package:flutter/material.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

import '../common/data_table.dart';
import '../common/panel.dart';
import '../dashboard/session_cells.dart';

enum _PeriodFilter {
  all('Todo', null),
  today('Hoy', 1),
  week('Últimos 7 días', 7),
  month('Últimos 30 días', 30);

  const _PeriodFilter(this.label, this.days);
  final String label;
  final int? days;
}

/// Admin-only log of who downloaded research data, when and what. Entries
/// are append-only (see firebase/firestore.rules).
class AuditPage extends StatefulWidget {
  const AuditPage({super.key, required this.repo, required this.children});
  final KuusenseRepository repo;
  final List<Child> children;

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  late final Stream<List<AuditEntry>> _log = widget.repo.watchAuditLog();
  late final Stream<List<StaffMember>> _staff = widget.repo.watchStaff();
  String? _actor;
  AuditAction? _action;
  _PeriodFilter _period = _PeriodFilter.all;

  String _name(StaffMember? m, String uid) {
    if (m == null) return 'Cuenta eliminada';
    return m.displayName.isNotEmpty ? m.displayName : m.email;
  }

  void _details(AuditEntry e, StaffMember? who) {
    final codes = {for (final c in widget.children) c.id: c.code};
    final counts = <String, int>{};
    for (final key in e.sessions) {
      final childId = key.split('/').first;
      final code = codes[childId] ?? childId;
      counts[code] = (counts[code] ?? 0) + 1;
    }
    final byChild = counts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    showKuuDialog<void>(
      context,
      builder: (ctx) => KuuDialog(
        icon: Icons.manage_search_rounded,
        tone: KuuDialogTone.info,
        title: e.action.label,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _line(
              ctx,
              'Persona',
              '${_name(who, e.actorUid)}'
                  '${who == null ? '' : ' (${who.role.label})'}',
            ),
            _line(ctx, 'Fecha', formatDateTime(e.atMs)),
            if (e.files.isNotEmpty) _line(ctx, 'Contenido', e.files.join(', ')),
            if (e.summary.isNotEmpty) _line(ctx, 'Detalle', e.summary),
            _line(
              ctx,
              'Sesiones por NNA',
              byChild.map((x) => '${x.key}: ${x.value}').join(' · '),
            ),
          ],
        ),
        primaryLabel: 'Cerrar',
        onPrimary: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KuuSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 2),
          Text(value),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<StaffMember>>(
      stream: _staff,
      builder: (context, staffSnap) => StreamBuilder<List<AuditEntry>>(
        stream: _log,
        builder: (context, logSnap) {
          final header = const KuuPageHeader(
            title: 'Auditoría',
            subtitle:
                'Registro de descargas de datos de investigación: quién, cuándo y qué. '
                'Nadie puede editarlo ni borrarlo.',
          );
          if (logSnap.hasError || staffSnap.hasError) {
            return KuuPageBody(
              children: [
                header,
                const SizedBox(height: KuuSpacing.lg),
                KuuPanel(
                  child: Text(
                    'No se pudo cargar el registro.\n${logSnap.error ?? staffSnap.error}',
                  ),
                ),
              ],
            );
          }
          if (!logSnap.hasData || !staffSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final staff = {for (final m in staffSnap.data!) m.uid: m};
          final all = logSnap.data!;
          final from = _period.days == null
              ? null
              : DateTime.now()
                    .subtract(Duration(days: _period.days!))
                    .millisecondsSinceEpoch;
          final rows = all.where((e) {
            if (_actor != null && e.actorUid != _actor) return false;
            if (_action != null && e.action != _action) return false;
            if (from != null && e.atMs < from) return false;
            return true;
          }).toList();
          final actors = {for (final e in all) e.actorUid}.toList()
            ..sort(
              (a, b) => _name(
                staff[a],
                a,
              ).toLowerCase().compareTo(_name(staff[b], b).toLowerCase()),
            );

          return KuuPageBody(
            children: [
              header,
              const SizedBox(height: KuuSpacing.lg),
              KuuDataTable<AuditEntry>(
                rows: rows,
                rowKey: (e) => e.id,
                onRowTap: (e) => _details(e, staff[e.actorUid]),
                initialSort: 0,
                initialAscending: false,
                minWidth: 960,
                emptyText: all.isEmpty
                    ? 'Aún no hay descargas registradas.'
                    : 'No hay registros con estos filtros.',
                toolbar: KuuToolbar(
                  children: [
                    KuuFilter<String?>(
                      label: 'Persona',
                      value: _actor,
                      options: [
                        (null, 'Todas'),
                        for (final uid in actors) (uid, _name(staff[uid], uid)),
                      ],
                      onChanged: (v) => setState(() => _actor = v),
                      width: 220,
                    ),
                    KuuFilter<AuditAction?>(
                      label: 'Acción',
                      value: _action,
                      options: [
                        (null, 'Todas'),
                        for (final a in AuditAction.values) (a, a.label),
                      ],
                      onChanged: (v) => setState(() => _action = v),
                      width: 220,
                    ),
                    KuuFilter<_PeriodFilter>(
                      label: 'Período',
                      value: _period,
                      options: [
                        for (final p in _PeriodFilter.values) (p, p.label),
                      ],
                      onChanged: (v) => setState(() => _period = v),
                      width: 180,
                    ),
                  ],
                ),
                columns: [
                  KuuColumn(
                    label: 'Fecha',
                    flex: 2,
                    sortBy: (e) => e.atMs,
                    cell: (e) => Text(formatDateTime(e.atMs)),
                  ),
                  KuuColumn(
                    label: 'Persona',
                    flex: 3,
                    sortBy: (e) =>
                        _name(staff[e.actorUid], e.actorUid).toLowerCase(),
                    cell: (e) {
                      final m = staff[e.actorUid];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _name(m, e.actorUid),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (m != null) MutedText(m.role.label),
                        ],
                      );
                    },
                  ),
                  KuuColumn(
                    label: 'Acción',
                    flex: 2,
                    sortBy: (e) => e.action.index,
                    cell: (e) => KuuStatusBadge(
                      e.action.label,
                      color: e.action == AuditAction.exportDataset
                          ? KuuColor.brandPrimary
                          : KuuColor.feedbackInfo,
                    ),
                  ),
                  KuuColumn(
                    label: 'Sesiones',
                    flex: 1,
                    alignEnd: true,
                    sortBy: (e) => e.sessions.length,
                    cell: (e) => Text('${e.sessions.length}'),
                  ),
                  KuuColumn(
                    label: 'Detalle',
                    flex: 5,
                    cell: (e) => MutedText(
                      [
                        if (e.files.isNotEmpty) e.files.join(', '),
                        if (e.summary.isNotEmpty) e.summary,
                      ].join(' · '),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
