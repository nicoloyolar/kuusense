part of 'models.dart';

/// One row of `signals.csv`, the per-second summary of a session.
class SignalPoint {
  const SignalPoint({
    required this.atMs,
    this.heartRate,
    this.eda,
    this.temperature,
    this.motion,
    this.battery,
  });

  final int atMs;
  final double? heartRate, eda, temperature, motion, battery;
}

/// Parses `signals.csv` (header
/// `host_epoch_ms,heart_rate,eda,temperature,motion,battery`, empty = no data).
List<SignalPoint> parseSignalsCsv(String csv) {
  final out = <SignalPoint>[];
  for (final line in csv.split('\n').skip(1)) {
    final p = line.trim().split(',');
    if (p.length < 6) continue;
    final at = int.tryParse(p[0]);
    if (at == null) continue;
    double? d(String s) => s.isEmpty ? null : double.tryParse(s);
    out.add(SignalPoint(
      atMs: at,
      heartRate: d(p[1]),
      eda: d(p[2]),
      temperature: d(p[3]),
      motion: d(p[4]),
      battery: d(p[5]),
    ));
  }
  return out;
}

/// Quality of one signal in a window of `quality.csv`.
enum SignalQualityLevel { good, doubtful, unusable }

/// One row of `quality.csv` (packages/emotibit `SignalQualityMonitor`): the
/// columns the dashboards need. The AI team reads the full file.
class QualityPoint {
  const QualityPoint({
    required this.startMs,
    required this.eda,
    required this.heartRate,
    this.edaReasons = const [],
    this.heartRateReasons = const [],
    this.noData = false,
    this.strongMotion = false,
  });

  final int startMs;
  final SignalQualityLevel eda, heartRate;
  final List<String> edaReasons, heartRateReasons;
  final bool noData;
  final bool strongMotion;
}

/// Parses `quality.csv` (header starting
/// `window_start_ms,eda_level,eda_reasons,hr_level,hr_reasons,data_level,data_reasons,worn,motion`).
List<QualityPoint> parseQualityCsv(String csv) {
  final out = <QualityPoint>[];
  final levels = SignalQualityLevel.values.asNameMap();
  List<String> reasons(String s) => s.isEmpty ? const [] : s.split('|');
  for (final line in csv.split('\n').skip(1)) {
    final p = line.trim().split(',');
    if (p.length < 9) continue;
    final at = int.tryParse(p[0]);
    final eda = levels[p[1]];
    final hr = levels[p[3]];
    if (at == null || eda == null || hr == null) continue;
    out.add(QualityPoint(
      startMs: at,
      eda: eda,
      edaReasons: reasons(p[2]),
      heartRate: hr,
      heartRateReasons: reasons(p[4]),
      noData: reasons(p[6]).contains('noData'),
      strongMotion: p[8] == 'strong',
    ));
  }
  return out;
}
