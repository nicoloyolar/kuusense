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
