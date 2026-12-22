import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:emotibit/format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_web/features/export/dataset_export.dart';

void main() {
  final start = DateTime(2026, 11, 26, 15, 30).millisecondsSinceEpoch;
  final child = Child.fromMap('c1', {
    'code': 'N-WFAM',
    'birthYear': 2018,
    'dunnQuadrant': 'seeking',
    'ownerUid': 'alice',
    'tutorUids': ['alice'],
    'consentConfirmedAtMs': 1,
    'createdAtMs': 1,
  });
  RecordingSession session({String id = 'abcdef123', bool withFiles = true}) =>
      RecordingSession.fromMap(id, {
        'childId': 'c1',
        'deviceId': 'MD-V7-0000829',
        'createdByUid': 'alice',
        'startedAtMs': start,
        'endedAtMs': start + 60000,
        'status': 'uploaded',
        'endReason': 'stopped',
        'files': withFiles
            ? {
                'raw.csv': 'p/raw.csv',
                'sync.csv': 'p/sync.csv',
                'signals.csv': 'p/signals.csv',
              }
            : {},
        'context': {
          'place': 'home',
          'activity': 'rest',
          'present': ['family'],
          'comment': 'Sensor en el dedo, "tranquilo"',
        },
        'events': [
          {'atMs': start + 2000, 'kind': 'crying'},
          {'atMs': start + 1000, 'kind': 'note', 'note': 'ruido, afuera'},
        ],
        'gaps': [
          {'fromMs': start + 10000, 'toMs': start + 15000},
        ],
        'stats': {'lossPercent': 0.5},
      });

  final files = {
    'p/raw.csv': '1000,1,2,EA,1,100,0.5,0.6\n1000,2,1,HR,1,100,70\n',
    'p/sync.csv': 'host_epoch_ms,device_ms\n$start,1000\n',
    'p/signals.csv':
        'host_epoch_ms,heart_rate,eda,temperature,motion,battery\n',
  };
  final fetched = <String>[];
  Future<Uint8List?> fetch(String path) async {
    fetched.add(path);
    final f = files[path];
    return f == null ? null : utf8.encode(f);
  }

  Map<String, String> unzip(Uint8List bytes) => {
    for (final f in ZipDecoder().decodeBytes(bytes))
      if (f.isFile) f.name: utf8.decode(f.content),
  };

  test(
    'builds the dataset ZIP with index files and one folder per session',
    () async {
      final exporter = DatasetExporter(
        fetch: fetch,
        clock: () => DateTime(2026, 11, 30, 10, 5),
      );
      final zip = unzip(
        await exporter.build(
          sessions: [session()],
          children: {'c1': child},
          content: const ExportContent(),
        ),
      );
      const root = 'kuusense_dataset_2026-11-30_10-05';
      const dir = '$root/N-WFAM/2026-11-26_15-30_abcdef';
      expect(
        zip.keys,
        containsAll([
          '$root/LEEME.txt',
          '$root/sesiones.csv',
          '$root/conductas.csv',
          '$root/cortes.csv',
          '$dir/eventos.csv',
          '$dir/raw.csv',
          '$dir/sync.csv',
          '$dir/resumen_por_segundo.csv',
          '$dir/senales/EA.csv',
          '$dir/senales/HR.csv',
        ]),
      );
      // Originals are byte-identical.
      expect(zip['$dir/raw.csv'], files['p/raw.csv']);
      expect(zip['$dir/senales/EA.csv']!.trim().split('\n'), hasLength(3));

      final sessions = zip['$root/sesiones.csv']!.trim().split('\n');
      expect(sessions, hasLength(2));
      expect(sessions[1], startsWith('N-WFAM,2018,seeking,abcdef123,'));
      expect(sessions[1], contains(',home,rest,family,'));
      // Free text (legacy session documents) is never exported.
      expect(zip.values.join(), isNot(contains('tranquilo')));
      expect(zip.values.join(), isNot(contains('afuera')));

      // Events sorted by time; notes appear without their text.
      final events = zip['$root/conductas.csv']!.trim().split('\n');
      expect(events[1], endsWith(',1.0,note,Nota'));
      expect(events[2], endsWith(',2.0,crying,Llanto'));
      expect(
        zip['$root/cortes.csv']!.trim().split('\n')[1],
        'N-WFAM,abcdef123,${start + 10000},${start + 15000},5',
      );
    },
  );

  test('downloads only the files the chosen content needs', () async {
    fetched.clear();
    final zip = unzip(
      await DatasetExporter(fetch: fetch).build(
        sessions: [session()],
        children: {'c1': child},
        content: const ExportContent(
          signals: false,
          originals: false,
          quality: false,
        ),
      ),
    );
    expect(fetched, ['p/signals.csv']);
    expect(zip.keys.where((k) => k.endsWith('raw.csv')), isEmpty);
  });

  test('quality: stored file when there is one, else computed from raw', () async {
    final computed = unzip(
      await DatasetExporter(fetch: fetch, clock: () => DateTime(2026, 12, 1))
          .build(
            sessions: [session()],
            children: {'c1': child},
            content: const ExportContent(signals: false, originals: false),
          ),
    );
    const root = 'kuusense_dataset_2026-12-01_00-00';
    const dir = '$root/N-WFAM/2026-11-26_15-30_abcdef';
    final rows = computed['$dir/calidad.csv']!.trim().split('\n');
    expect(rows.first, SignalQualityMonitor.csvHeader);
    // EDA 0.5–0.6 µS in the first window: settling (and low signal is not
    // flagged: mean above 0.2 µS).
    expect(rows[1], contains(',doubtful,settling,'));
    final index = computed['$root/sesiones.csv']!.trim().split('\n');
    final header = index.first.split(',');
    final values = index[1].split(',');
    expect(values[header.indexOf('eda_dudosa_pct')], '100.0');
    expect(values[header.indexOf('pulso_bueno_pct')], '100.0');
    expect(computed['$root/LEEME.txt'], contains('CALIDAD DE SEÑAL'));

    files['p/quality.csv'] = 'stored';
    final s = RecordingSession.fromMap('stored1', {
      ...session().toMap(),
      'files': {...session().files, 'quality.csv': 'p/quality.csv'},
      'stats': {
        'lossPercent': 0.5,
        'quality': {'windows': 6, 'edaGoodPercent': 50.0},
      },
    });
    fetched.clear();
    final stored = unzip(
      await DatasetExporter(fetch: fetch).build(
        sessions: [s],
        children: {'c1': child},
        content: const ExportContent(signals: false, originals: false),
      ),
    );
    expect(fetched, isNot(contains('p/raw.csv')));
    expect(stored.entries.where((e) => e.key.endsWith('calidad.csv')).single.value, 'stored');
    final idx = stored.entries.firstWhere((e) => e.key.endsWith('sesiones.csv')).value.trim().split('\n');
    expect(idx[1].split(',')[idx.first.split(',').indexOf('eda_buena_pct')], '50.0');
    files.remove('p/quality.csv');
  });

  test('never writes tutor or child names', () async {
    final zip = unzip(
      await DatasetExporter(fetch: fetch).build(
        sessions: [session()],
        children: {'c1': child},
        content: const ExportContent(),
      ),
    );
    for (final text in zip.values) {
      expect(text, isNot(contains('alice')));
    }
  });

  test('only uploaded sessions with raw data are exportable', () {
    expect(isExportable(session()), isTrue);
    expect(isExportable(session(withFiles: false)), isFalse);
  });
}
