import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:emotibit/format.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';

/// What goes into a dataset export besides the index files, which are always
/// included (`LEEME.txt`, `sesiones.csv`, `conductas.csv`, `cortes.csv`).
class ExportContent {
  const ExportContent({
    this.signals = true,
    this.originals = true,
    this.summary = true,
    this.quality = true,
  });

  /// `senales/<TAG>.csv`: one file per signal, DataParser layout.
  final bool signals;

  /// `raw.csv` and `sync.csv` as recorded (for the official DataParser).
  final bool originals;

  /// `resumen_por_segundo.csv` (the dashboard's `signals.csv`).
  final bool summary;

  /// `calidad.csv`: signal quality per 10 s window (the session's
  /// `quality.csv`, or computed here from `raw.csv` for older sessions).
  final bool quality;

  bool get needsRaw => signals || originals;

  /// Labels stored in the audit log.
  List<String> get labels => [
    if (signals) 'señales separadas',
    if (originals) 'originales EmotiBit',
    if (summary) 'resumen por segundo',
    if (quality) 'calidad de señal',
  ];

  /// Approximate ZIP bytes per recorded second, measured on the first real
  /// session (compressed): raw.csv ≈ 1.6 KB/s, split signals ≈ 3.5 KB/s.
  double get bytesPerSecond =>
      1000 +
      (originals ? 1600 : 0) +
      (signals ? 3500 : 0) +
      (summary ? 50 : 0) +
      (quality ? 20 : 0);
}

/// Sessions that can be exported: uploaded, with their files in Storage.
bool isExportable(RecordingSession s) =>
    s.status == SessionStatus.uploaded && s.files.containsKey('raw.csv');

/// Builds the dataset ZIP for [sessions], reading files with [fetch]
/// (Storage path → bytes). Children are pseudonymous: only their code, birth
/// year and Dunn quadrant are written.
class DatasetExporter {
  DatasetExporter({required this.fetch, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Future<Uint8List?> Function(String storagePath) fetch;
  final DateTime Function() _clock;

  /// Root folder inside the ZIP (and the ZIP's base name).
  String rootName() => 'kuusense_dataset_${_stamp(_clock())}';

  Future<Uint8List> build({
    required List<RecordingSession> sessions,
    required Map<String, Child> children,
    required ExportContent content,
    void Function(int done, int total)? onProgress,
  }) async {
    final root = rootName();
    final out = OutputMemoryStream();
    final zip = ZipEncoder()..startEncode(out);
    void add(String path, String text) =>
        zip.add(ArchiveFile.bytes('$root/$path', utf8.encode(text)));
    // Quality computed here, for sessions without a stored summary.
    final quality = <String, SessionQuality>{};

    add('LEEME.txt', readme(content, generatedAt: _clock()));
    add('conductas.csv', eventsCsv(sessions, children));
    add('cortes.csv', gapsCsv(sessions, children));

    for (var i = 0; i < sessions.length; i++) {
      onProgress?.call(i, sessions.length);
      // Let the UI repaint the progress between sessions.
      await Future<void>.delayed(Duration.zero);
      final s = sessions[i];
      final dir = sessionFolder(s, children[s.childId]);
      add('$dir/eventos.csv', eventsCsv([s], children));

      String? raw, sync;
      if (content.needsRaw) {
        raw = await _text(s, 'raw.csv');
        sync = await _text(s, 'sync.csv');
        if (raw != null) {
          if (content.originals) {
            add('$dir/raw.csv', raw);
            if (sync != null) add('$dir/sync.csv', sync);
          }
          if (content.signals) {
            final split = splitRawByTag(raw, sync ?? '');
            for (final e in split.entries) {
              add('$dir/senales/${e.key}.csv', e.value);
            }
          }
        }
      }
      if (content.summary) {
        final summary = await _text(s, StoragePaths.signalsFile);
        if (summary != null) add('$dir/resumen_por_segundo.csv', summary);
      }
      if (content.quality) {
        final stored = await _text(s, StoragePaths.qualityFile);
        if (stored != null) {
          add('$dir/calidad.csv', stored);
        } else {
          // Sessions recorded before the phone wrote quality.csv.
          raw ??= await _text(s, 'raw.csv');
          sync ??= await _text(s, 'sync.csv');
          if (raw != null) {
            final m = SignalQualityMonitor.fromRecording(raw, sync ?? '');
            add('$dir/calidad.csv', m.toCsv());
            quality[s.id] = SessionQuality.fromMap(m.summary().toJson())!;
          }
        }
      }
    }
    add('sesiones.csv', sessionsCsv(sessions, children, quality: quality));
    onProgress?.call(sessions.length, sessions.length);
    zip.endEncode();
    return out.getBytes();
  }

  Future<String?> _text(RecordingSession s, String name) async {
    final path = s.files[name];
    if (path == null) return null;
    final bytes = await fetch(path);
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }
}

// ------------------------------------------------------------ index files

/// `N-WFAM/2026-11-26_15-30_ab12cd` (local time; the id suffix keeps two
/// sessions started in the same minute apart).
String sessionFolder(RecordingSession s, Child? child) {
  final id = s.id.length > 6 ? s.id.substring(0, 6) : s.id;
  return '${child?.code ?? s.childId}/'
      '${_stamp(DateTime.fromMillisecondsSinceEpoch(s.startedAtMs))}_$id';
}

/// [quality] overrides the stored summary (computed during the export).
String sessionsCsv(
  List<RecordingSession> sessions,
  Map<String, Child> children, {
  Map<String, SessionQuality> quality = const {},
}) {
  final b = StringBuffer()
    ..writeln(
      [
        'nna',
        'anio_nacimiento',
        'cuadrante_dunn',
        'sesion_id',
        'carpeta',
        'inicio_utc',
        'inicio_epoch_ms',
        'fin_epoch_ms',
        'duracion_s',
        'cierre',
        'cortes',
        'segundos_sin_datos',
        'perdida_paquetes_pct',
        'lugar',
        'actividad',
        'presentes',
        'n_eventos',
        'fc_media_bpm',
        'eda_media_us',
        'temperatura_media_c',
        'bateria_inicio_pct',
        'bateria_fin_pct',
        'eda_buena_pct',
        'eda_dudosa_pct',
        'pulso_bueno_pct',
        'pulso_dudoso_pct',
        'sin_datos_pct',
        'movimiento_fuerte_pct',
        'senales',
        'dispositivo',
        'version_app',
      ].join(','),
    );
  for (final s in sessions) {
    final c = children[s.childId];
    final st = s.stats;
    final gapMs = s.gaps.fold<int>(0, (a, g) => a + (g.toMs - g.fromMs));
    final q = quality[s.id] ?? st?.quality;
    b.writeln(
      [
        c?.code ?? s.childId,
        c?.birthYear ?? '',
        c?.dunnQuadrant?.name ?? '',
        s.id,
        sessionFolder(s, c),
        _utc(s.startedAtMs),
        s.startedAtMs,
        s.endedAtMs ?? '',
        s.endedAtMs == null
            ? ''
            : ((s.endedAtMs! - s.startedAtMs) / 1000).round(),
        s.endReason?.name ?? '',
        s.gaps.length,
        (gapMs / 1000).round(),
        st?.lossPercent ?? '',
        s.context.place?.name ?? '',
        s.context.activity?.name ?? '',
        s.context.present.map((t) => t.name).join(';'),
        s.events.length,
        _num(st?.heartRate?.mean),
        _num(st?.eda?.mean),
        _num(st?.temperature?.mean),
        _num(st?.batteryStart),
        _num(st?.batteryEnd),
        _num(q?.edaGoodPercent),
        _num(q?.edaDoubtfulPercent),
        _num(q?.heartRateGoodPercent),
        _num(q?.heartRateDoubtfulPercent),
        _num(q?.noDataPercent),
        _num(q?.strongMotionPercent),
        s.streams.join(';'),
        _csv(s.deviceId),
        _csv(s.appVersion),
      ].join(','),
    );
  }
  return b.toString();
}

String eventsCsv(List<RecordingSession> sessions, Map<String, Child> children) {
  final b = StringBuffer()
    ..writeln(
      'nna,sesion_id,epoch_ms,hora_utc,segundos_desde_inicio,tipo,etiqueta',
    );
  for (final s in sessions) {
    final code = children[s.childId]?.code ?? s.childId;
    final events = [...s.events]..sort((a, b) => a.atMs.compareTo(b.atMs));
    for (final e in events) {
      b.writeln(
        [
          code,
          s.id,
          e.atMs,
          _utc(e.atMs),
          ((e.atMs - s.startedAtMs) / 1000).toStringAsFixed(1),
          e.kind,
          _csv(BehaviorCatalog.labelOf(e.kind)),
        ].join(','),
      );
    }
  }
  return b.toString();
}

String gapsCsv(List<RecordingSession> sessions, Map<String, Child> children) {
  final b = StringBuffer()
    ..writeln('nna,sesion_id,desde_epoch_ms,hasta_epoch_ms,segundos');
  for (final s in sessions) {
    final code = children[s.childId]?.code ?? s.childId;
    for (final g in s.gaps) {
      b.writeln(
        '$code,${s.id},${g.fromMs},${g.toMs},${((g.toMs - g.fromMs) / 1000).round()}',
      );
    }
  }
  return b.toString();
}

String readme(ExportContent content, {required DateTime generatedAt}) {
  final markers = [
    for (final m in BehaviorCatalog.markers)
      '  ${m.id.padRight(20)} ${m.label}',
    '  ${BehaviorCatalog.noteId.padRight(20)} Nota del tutor (el texto no se exporta: puede identificar al NNA)',
  ].join('\n');
  final places = [
    for (final p in SessionPlace.values) '${p.name} = ${p.label}',
  ].join(', ');
  final activities = [
    for (final a in SessionActivity.values) '${a.name} = ${a.label}',
  ].join(', ');
  final present = [
    for (final t in TutorType.values) '${t.name} = ${t.label}',
  ].join(', ');
  final dunn = [
    for (final d in DunnQuadrant.values) '${d.name} = ${d.label}',
  ].join(', ');

  return '''
KúuSense: dataset de sesiones EmotiBit
Generado: ${_utc(generatedAt.millisecondsSinceEpoch)} (UTC)

DATOS SENSIBLES DE SALUD DE MENORES. Uso exclusivo del equipo de
investigación autorizado. No compartir ni copiar fuera del proyecto. Esta
descarga quedó registrada.

Los NNA aparecen solo con su código seudónimo (por ejemplo N-WFAM), su año de
nacimiento y su cuadrante de Dunn. No hay nombres ni datos de contacto.

------------------------------------------------------------------------------
ESTRUCTURA
------------------------------------------------------------------------------
sesiones.csv     Una fila por sesión (índice del dataset).
conductas.csv    Todas las conductas y notas marcadas por los tutores.
cortes.csv       Tramos sin datos del EmotiBit (conexión perdida y recuperada).
<NNA>/<fecha_hora>_<id>/      Una carpeta por sesión (hora local de Chile):
  eventos.csv                 Conductas de esta sesión.
${content.signals ? '  senales/<TAG>.csv           Una señal por archivo (ver SEÑALES).\n' : ''}${content.originals ? '  raw.csv                     Archivo original del EmotiBit, mismo formato que su\n                              tarjeta SD. Se abre con el DataParser oficial.\n  sync.csv                    Pares hora del teléfono / reloj del EmotiBit.\n' : ''}${content.summary ? '  resumen_por_segundo.csv     Resumen por segundo: frecuencia cardíaca, EDA,\n                              temperatura, movimiento y batería.\n' : ''}${content.quality ? '  calidad.csv                 Calidad de señal cada 10 s (ver CALIDAD DE SEÑAL).\n' : ''}
------------------------------------------------------------------------------
TIEMPOS
------------------------------------------------------------------------------
Todas las horas "epoch" son milisegundos Unix (UTC). En senales/ la columna
LocalTimestamp está en segundos Unix (UTC), igual que en el DataParser, así
que una conducta con epoch_ms = X ocurre en LocalTimestamp = X / 1000.

La hora del EmotiBit se convierte a hora real con los mensajes de
sincronización registrados en raw.csv, igual que el DataParser oficial. En una
sesión real, la diferencia con el DataParser fue de 5 ms como máximo.

------------------------------------------------------------------------------
SEÑALES (senales/<TAG>.csv)
------------------------------------------------------------------------------
Mismo formato que la salida del DataParser oficial de EmotiBit:
  LocalTimestamp, EmotiBitTimestamp, PacketNumber, DataLength, TypeTag,
  ProtocolVersion, DataReliability, <valor>
Una fila por muestra. EmotiBitTimestamp es el reloj del dispositivo (ms desde
que se encendió; vuelve a cero si se reinicia).

  EA  Actividad electrodérmica, EDA (µS), ~15 Hz
  EL  EDA sin procesar (nivel), ~15 Hz
  PG  Fotopletismografía (PPG) verde, ~25 Hz
  PI  PPG infrarrojo, ~25 Hz
  PR  PPG rojo, ~25 Hz
  T1  Temperatura del sensor (°C), ~7,5 Hz
  TH  Temperatura de la piel por termopila (°C), ~7,5 Hz
  AX AY AZ  Acelerómetro (g), ~25 Hz
  GX GY GZ  Giroscopio (°/s), ~25 Hz
  MX MY MZ  Magnetómetro, ~25 Hz
  HR  Frecuencia cardíaca (lpm), calculada por el EmotiBit, ~1 por latido
  BI  Intervalo entre latidos (ms), calculado por el EmotiBit
  SA  Amplitud de respuesta electrodérmica (SCR)
  SF  Frecuencia de SCR
  SR  Tiempo de subida de SCR
  B%  Batería (%)
  BV  Batería (V)
  EM  Estado del dispositivo (texto)

Notas de calidad:
- EDA constante cerca de 0,03 µS indica que los electrodos no tocan la piel.
- Los paquetes perdidos se reportan en sesiones.csv (perdida_paquetes_pct).
- Durante los tramos de cortes.csv no hay datos.
- El detalle por tramo está en calidad.csv (ver CALIDAD DE SEÑAL).

------------------------------------------------------------------------------
CALIDAD DE SEÑAL (calidad.csv)
------------------------------------------------------------------------------
Una fila por tramo de 10 s, desde el primer dato de la sesión. Para EDA (eda_*)
y pulso (hr_*) dice si el tramo es good (bueno), doubtful (dudoso) o unusable
(inservible), y las razones separadas por |. Reglas provisorias, a calibrar
con más sesiones (código: packages/emotibit/lib/src/quality.dart).

Razones:
  noData      Sin datos en el tramo.
  noContact   EDA bajo 0,05 µS: los electrodos no tocan la piel.
  saturated   EDA saturada (EL muy alto).
  outOfRange  Valor imposible: EDA sobre 60 µS, pulso bajo 40 o sobre 180 lpm.
  notWorn     Temperatura de la piel bajo 30 °C: sensor suelto o no puesto.
  lowSignal   EDA promedio bajo 0,2 µS: contacto débil o lugar poco adecuado.
  settling    Primer minuto de la sesión: el sensor se está estabilizando.
  drift       La EDA cambia más de 5 µS/min entre tramos (electrodo moviéndose).
  motion      Movimiento fuerte: los valores pueden ser artefactos.
  jump        El pulso salta más de 25 lpm entre lecturas seguidas.
  unstable    El pulso varía más de 40 lpm dentro del tramo.
  packetLoss  Más de 5 % de paquetes perdidos (columna data_*).
"Inservible" corresponde a noData, noContact, saturated, outOfRange y notWorn;
las demás razones dejan el tramo como dudoso.

Otras columnas: worn (1 = sensor puesto, 0 = no), motion (still = quieto,
moderate = moderado, strong = fuerte; el movimiento no invalida el tramo: en
TEA puede ser parte de la desregulación), y los valores que llevaron a la
decisión (eda_mean, eda_min, eda_drift_per_min en µS/min, accel_sd en g,
gyro_p95 en °/s, hr_min, hr_max, hr_jumps, skin_temp en °C, loss_percent).
window_start_ms está en milisegundos Unix (UTC).

------------------------------------------------------------------------------
COLUMNAS DE sesiones.csv
------------------------------------------------------------------------------
nna, anio_nacimiento, cuadrante_dunn   Datos seudónimos del NNA.
cuadrante_dunn: $dunn
cierre: stopped = detenida por el tutor; deviceLost = el EmotiBit no volvió a
  conectarse; appClosed = la app se cerró durante la grabación.
cortes, segundos_sin_datos: tramos sin datos (detalle en cortes.csv).
lugar: $places
actividad: $activities
presentes (tutores presentes, separados por ;): $present
fc_media_bpm, eda_media_us, temperatura_media_c, bateria_*: resumen de la
  sesión calculado en el teléfono.
eda_buena_pct, eda_dudosa_pct, pulso_bueno_pct, pulso_dudoso_pct,
  sin_datos_pct, movimiento_fuerte_pct: porcentaje de tramos de 10 s en cada
  estado (detalle en calidad.csv de cada sesión).
senales: tipos de señal recibidos (separados por ;).

------------------------------------------------------------------------------
CONDUCTAS (columna "tipo" de conductas.csv y eventos.csv)
------------------------------------------------------------------------------
Lista provisoria, hasta que el equipo clínico defina la oficial:
$markers
''';
}

// ------------------------------------------------------------ helpers

String _two(int n) => n.toString().padLeft(2, '0');

/// `2026-11-26_15-30` (local time).
String _stamp(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}_${_two(d.hour)}-${_two(d.minute)}';

String _utc(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

String _num(double? v) => v == null ? '' : '$v';

/// Quotes a CSV field when needed.
String _csv(String v) {
  if (!v.contains(RegExp(r'[,"\n\r]'))) return v;
  return '"${v.replaceAll('"', '""')}"';
}
