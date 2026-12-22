import 'dart:collection';
import 'dart:math';

import 'packet.dart';
import 'preview.dart';
import 'split.dart';
import 'type_tags.dart';

/// How usable a signal is in one window.
enum QualityLevel { good, doubtful, unusable }

/// Why a signal is not [QualityLevel.good]. Ids are stable: they are written
/// to `quality.csv` and read by the AI team; never rename one.
enum QualityReason {
  /// No samples of this signal in the window.
  noData,

  /// EDA at the floor: the electrodes are not touching skin.
  noContact,

  /// EDA ADC saturated (EL near its maximum).
  saturated,

  /// Values outside what the body can produce (EDA > 60 µS, HR < 40 or > 180).
  outOfRange,

  /// EDA so low it is barely above the floor (weak contact or a poor site).
  lowSignal,

  /// First minutes after putting the sensor on.
  settling,

  /// EDA changing too fast between windows (electrode shifting).
  drift,

  /// Strong movement in the window; values may be artifacts.
  motion,

  /// Heart rate jumping between consecutive readings.
  jump,

  /// Heart rate spread too wide within the window.
  unstable,

  /// Skin temperature too low: the sensor is loose or not worn.
  notWorn,

  /// Too many packets lost in the window.
  packetLoss,
}

enum MotionLevel { still, moderate, strong }

/// Every threshold of the quality rules, in one place.
///
/// Defaults come from the 2026-12-14 analysis of the first test sessions
/// and from Kleckner et al. 2018 (ambulatory EDA quality: valid range
/// 0.05–60 µS, skin temperature 30–40 °C). They are provisional: recalibrate
/// with real sessions and placement tests.
class QualityThresholds {
  const QualityThresholds({
    this.windowMs = 10000,
    this.settlingMs = 60000,
    this.edaFloor = 0.05,
    this.edaLow = 0.2,
    this.edaMax = 60,
    this.edlSaturation = 26000,
    this.edaDriftPerMin = 5,
    this.hrMin = 40,
    this.hrMax = 180,
    this.hrJump = 25,
    this.hrSpread = 40,
    this.skinTempMin = 30,
    this.accelModerate = 0.03,
    this.accelStrong = 0.1,
    this.gyroModerate = 50,
    this.gyroStrong = 150,
    this.lossPercent = 5,
  });

  /// Window length.
  final int windowMs;

  /// EDA is [QualityReason.settling] this long after the first packet.
  final int settlingMs;

  /// EDA below this (µS) anywhere in the window: no skin contact.
  final double edaFloor;

  /// EDA mean below this (µS): [QualityReason.lowSignal].
  final double edaLow;

  /// EDA mean above this (µS): [QualityReason.outOfRange].
  final double edaMax;

  /// EL at or above this: ADC saturated. Seen as 26482 without contact on
  /// one device (MD-V7-0000829); not verified on other devices.
  final double edlSaturation;

  /// EDA mean change between consecutive windows, in µS per minute.
  final double edaDriftPerMin;

  /// Heart rate valid range (bpm).
  final double hrMin, hrMax;

  /// Change between consecutive HR readings (bpm) counted as a jump.
  final double hrJump;

  /// HR max − min within a window (bpm) above which it is unstable.
  final double hrSpread;

  /// Skin temperature (°C) below which the sensor is not worn.
  final double skinTempMin;

  /// Standard deviation of the acceleration magnitude (g).
  final double accelModerate, accelStrong;

  /// 95th percentile of the angular speed magnitude (°/s).
  final double gyroModerate, gyroStrong;

  /// Packet loss (%) in a window above which data is doubtful.
  final double lossPercent;
}

class SignalQuality {
  const SignalQuality(this.level, [this.reasons = const []]);

  final QualityLevel level;
  final List<QualityReason> reasons;

  bool get isGood => level == QualityLevel.good;

  static SignalQuality from(
      List<QualityReason> unusable, List<QualityReason> doubtful) {
    if (unusable.isNotEmpty) {
      return SignalQuality(QualityLevel.unusable, [...unusable, ...doubtful]);
    }
    if (doubtful.isNotEmpty) {
      return SignalQuality(QualityLevel.doubtful, doubtful);
    }
    return const SignalQuality(QualityLevel.good);
  }
}

/// The quality verdict for one window, with the figures behind it.
class QualityWindow {
  const QualityWindow({
    required this.startMs,
    required this.eda,
    required this.heartRate,
    required this.data,
    this.worn,
    this.motion,
    this.edaMean,
    this.edaMin,
    this.edaDriftPerMin,
    this.accelSd,
    this.gyroP95,
    this.hrMin,
    this.hrMax,
    this.hrJumps = 0,
    this.skinTemp,
    this.lossPercent = 0,
  });

  /// Wall-clock start of the window (epoch ms).
  final int startMs;
  final SignalQuality eda;
  final SignalQuality heartRate;
  final SignalQuality data;

  /// Null without temperature data.
  final bool? worn;

  /// Null without accelerometer data.
  final MotionLevel? motion;

  final double? edaMean, edaMin, edaDriftPerMin;
  final double? accelSd, gyroP95;
  final double? hrMin, hrMax;
  final int hrJumps;
  final double? skinTemp;
  final double lossPercent;
}

/// Whole-session share of windows by level.
class QualitySummary {
  const QualitySummary({
    required this.windows,
    required this.edaGood,
    required this.edaDoubtful,
    required this.heartRateGood,
    required this.heartRateDoubtful,
    required this.noData,
    required this.strongMotion,
  });

  final int windows;
  final int edaGood, edaDoubtful;
  final int heartRateGood, heartRateDoubtful;
  final int noData;
  final int strongMotion;

  double percent(int n) => windows == 0 ? 0 : 100 * n / windows;

  Map<String, Object> toJson() => {
        'windows': windows,
        'edaGoodPercent': _r(percent(edaGood)),
        'edaDoubtfulPercent': _r(percent(edaDoubtful)),
        'heartRateGoodPercent': _r(percent(heartRateGood)),
        'heartRateDoubtfulPercent': _r(percent(heartRateDoubtful)),
        'noDataPercent': _r(percent(noData)),
        'strongMotionPercent': _r(percent(strongMotion)),
      };

  static double _r(double v) => double.parse(v.toStringAsFixed(1));
}

/// The session figures of [preview] plus the quality summary under
/// `quality` (keys match `SessionStats` and `SessionQuality` in
/// kuusense_models).
Map<String, Object?> sessionStatsJson(
        SignalPreviewBuilder preview, SignalQualityMonitor quality) =>
    {...preview.statsJson(), 'quality': quality.summary().toJson()};

/// Rates signal quality in fixed windows (10 s by default) from the packets
/// of a session, live or from a recording.
///
/// Per window it says whether EDA and heart rate are good, doubtful or
/// unusable and why, whether the sensor is worn, how much the wearer moved,
/// and whether data was lost. Movement is reported, never discarded: in
/// children with autism it can itself be a sign of dysregulation.
///
/// Windows are aligned to the first packet. Windows without any packet in
/// between (connection drops) are reported as [QualityReason.noData].
class SignalQualityMonitor {
  SignalQualityMonitor({this.thresholds = const QualityThresholds()});

  final QualityThresholds thresholds;

  /// Name of the per-session file, next to `raw.csv`.
  static const fileName = 'quality.csv';

  static const csvHeader = 'window_start_ms,eda_level,eda_reasons,'
      'hr_level,hr_reasons,data_level,data_reasons,worn,motion,'
      'eda_mean,eda_min,eda_drift_per_min,accel_sd,gyro_p95,'
      'hr_min,hr_max,hr_jumps,skin_temp,loss_percent';

  static const _syncTags = {
    TypeTag.requestData,
    TypeTag.timestampLocal,
    TypeTag.timestampUtc,
    TypeTag.ack,
  };

  /// Windows still receiving packets, by index. Older ones are rated once
  /// and kept only as [QualityWindow]s, so memory stays small on long live
  /// sessions. One window of lag absorbs packets of different streams that
  /// arrive up to ~1 s out of order.
  final SplayTreeMap<int, _Window> _open = SplayTreeMap();
  final List<QualityWindow> _done = [];
  int _next = 0;
  double? _doneEdaMean;
  int? _startMs;
  int? _lastPacketNumber;
  double? _lastHr;

  /// Adds a packet received (or, offline, mapped) at [hostMs] wall-clock time.
  void add(EmotiBitPacket p, int hostMs) {
    final start = _startMs ??= hostMs;
    if (hostMs < start) return;
    final index = (hostMs - start) ~/ thresholds.windowMs;
    if (index < _next) return; // its window was already rated
    _closeBefore(index - 1);
    final w = _open.putIfAbsent(index, _Window.new);

    // Time-sync packets use their own counter on the device (as in
    // EmotiBitStats); every other packet shares one counter.
    if (!_syncTags.contains(p.typeTag)) {
      w.packets++;
      final last = _lastPacketNumber;
      if (last != null) {
        final gap = (p.packetNumber - last - 1) & 0xFFFF;
        // Large "gaps" are reorders or counter resets, not loss.
        if (gap > 0 && gap < 1000) w.lost += gap;
      }
      _lastPacketNumber = p.packetNumber;
    }

    final values = p.values;
    if (values.isEmpty) return;
    switch (p.typeTag) {
      case TypeTag.eda:
        w.eda.addAll(values);
      case TypeTag.edl:
        for (final v in values) {
          if (v > w.edlMax) w.edlMax = v;
        }
      case TypeTag.heartRate:
        for (final v in values) {
          final prev = _lastHr;
          if (prev != null && (v - prev).abs() > thresholds.hrJump) {
            w.hrJumps++;
          }
          _lastHr = v;
          w.hr.add(v);
        }
      case TypeTag.temperature0:
        w.t0.addAll(values);
      case TypeTag.thermopile:
        w.th.addAll(values);
      case TypeTag.accelX:
        w.ax.addAll(values);
      case TypeTag.accelY:
        w.ay.addAll(values);
      case TypeTag.accelZ:
        w.az.addAll(values);
      case TypeTag.gyroX:
        w.gx.addAll(values);
      case TypeTag.gyroY:
        w.gy.addAll(values);
      case TypeTag.gyroZ:
        w.gz.addAll(values);
    }
  }

  /// Rates a recording on disk: `raw.csv` mapped to wall-clock time with the
  /// same clock as [splitRawByTag].
  static SignalQualityMonitor fromRecording(String rawCsv, String syncCsv,
      {QualityThresholds thresholds = const QualityThresholds()}) {
    final clock = DeviceClock.forRecording(rawCsv, syncCsv);
    final m = SignalQualityMonitor(thresholds: thresholds);
    for (final line in rawCsv.split('\n')) {
      final p = EmotiBitPacket.tryParse(line);
      if (p == null) continue;
      final host = clock.hostMs(p.timestamp);
      if (host != null) m.add(p, host);
    }
    return m;
  }

  /// Rates and drops every open window before [index], filling missing ones
  /// (no packet at all) as windows without data.
  void _closeBefore(int index) {
    final start = _startMs!;
    while (_next < index) {
      final q = _rate(_open.remove(_next) ?? _Window(),
          start + _next * thresholds.windowMs, _next, _doneEdaMean);
      _doneEdaMean = q.edaMean;
      _done.add(q);
      _next++;
    }
  }

  /// Every window from the first packet to the last, in order. While
  /// recording live, the last one is still filling.
  List<QualityWindow> get windows {
    final start = _startMs;
    if (start == null) return const [];
    final out = [..._done];
    if (_open.isEmpty) return out;
    var prev = _doneEdaMean;
    for (var i = _next; i <= _open.lastKey()!; i++) {
      final q = _rate(
          _open[i] ?? _Window(), start + i * thresholds.windowMs, i, prev);
      prev = q.edaMean;
      out.add(q);
    }
    return out;
  }

  /// The window being filled right now (live use), rated with what it has
  /// so far, or null before the first packet.
  QualityWindow? get current {
    final start = _startMs;
    if (start == null || _open.isEmpty) return null;
    final i = _open.lastKey()!;
    final prevWindow = _open[i - 1];
    final prev = prevWindow != null
        ? _mean(prevWindow.eda)
        : (i - 1 == _next - 1 ? _doneEdaMean : null);
    return _rate(_open[i]!, start + i * thresholds.windowMs, i, prev);
  }

  QualitySummary summary() {
    final ws = windows;
    int count(bool Function(QualityWindow) f) => ws.where(f).length;
    return QualitySummary(
      windows: ws.length,
      edaGood: count((w) => w.eda.level == QualityLevel.good),
      edaDoubtful: count((w) => w.eda.level == QualityLevel.doubtful),
      heartRateGood: count((w) => w.heartRate.level == QualityLevel.good),
      heartRateDoubtful:
          count((w) => w.heartRate.level == QualityLevel.doubtful),
      noData: count((w) => w.data.reasons.contains(QualityReason.noData)),
      strongMotion: count((w) => w.motion == MotionLevel.strong),
    );
  }

  /// One row per window; see [csvHeader]. Reasons are joined with `|`.
  String toCsv() {
    final b = StringBuffer()..writeln(csvHeader);
    String f(double? v, int digits) =>
        v == null ? '' : v.toStringAsFixed(digits);
    String r(SignalQuality q) => q.reasons.map((e) => e.name).join('|');
    for (final w in windows) {
      b.writeln([
        w.startMs,
        w.eda.level.name,
        r(w.eda),
        w.heartRate.level.name,
        r(w.heartRate),
        w.data.level.name,
        r(w.data),
        w.worn == null ? '' : (w.worn! ? 1 : 0),
        w.motion?.name ?? '',
        f(w.edaMean, 4),
        f(w.edaMin, 4),
        f(w.edaDriftPerMin, 2),
        f(w.accelSd, 4),
        f(w.gyroP95, 1),
        f(w.hrMin, 1),
        f(w.hrMax, 1),
        w.hrJumps,
        f(w.skinTemp, 2),
        w.lossPercent.toStringAsFixed(1),
      ].join(','));
    }
    return b.toString();
  }

  QualityWindow _rate(_Window w, int startMs, int index, double? prevEdaMean) {
    final t = thresholds;

    // Data.
    final numbered = w.packets + w.lost;
    final loss = numbered == 0 ? 0.0 : 100 * w.lost / numbered;
    final data = w.packets == 0
        ? const SignalQuality(QualityLevel.unusable, [QualityReason.noData])
        : SignalQuality.from(
            const [], [if (loss > t.lossPercent) QualityReason.packetLoss]);

    // Wear, from skin temperature (T0 if the device sends it, as in preview).
    final temp = w.t0.isNotEmpty ? _mean(w.t0) : _mean(w.th);
    final worn = temp == null ? null : temp >= t.skinTempMin;

    // Motion.
    final accelSd = _sd(_magnitudes(w.ax, w.ay, w.az));
    final gyroP95 = _p95(_magnitudes(w.gx, w.gy, w.gz));
    MotionLevel? motion;
    if (accelSd != null || gyroP95 != null) {
      final a = accelSd ?? 0, g = gyroP95 ?? 0;
      motion = (a > t.accelStrong || g > t.gyroStrong)
          ? MotionLevel.strong
          : (a > t.accelModerate || g > t.gyroModerate)
              ? MotionLevel.moderate
              : MotionLevel.still;
    }
    final strongMotion = motion == MotionLevel.strong;

    // EDA.
    final edaMean = _mean(w.eda);
    final edaMin = w.eda.isEmpty ? null : w.eda.reduce(min);
    final drift = (edaMean != null && prevEdaMean != null)
        ? (edaMean - prevEdaMean) * 60000 / t.windowMs
        : null;
    final SignalQuality eda;
    if (edaMean == null) {
      eda = const SignalQuality(QualityLevel.unusable, [QualityReason.noData]);
    } else {
      eda = SignalQuality.from([
        if (edaMin! < t.edaFloor) QualityReason.noContact,
        if (w.edlMax >= t.edlSaturation) QualityReason.saturated,
        if (edaMean > t.edaMax) QualityReason.outOfRange,
        if (worn == false) QualityReason.notWorn,
      ], [
        if (edaMin >= t.edaFloor && edaMean < t.edaLow) QualityReason.lowSignal,
        if ((index + 1) * t.windowMs <= t.settlingMs) QualityReason.settling,
        if (drift != null && drift.abs() > t.edaDriftPerMin)
          QualityReason.drift,
        if (strongMotion) QualityReason.motion,
      ]);
    }

    // Heart rate (computed on the device from PPG).
    final hrMin = w.hr.isEmpty ? null : w.hr.reduce(min);
    final hrMax = w.hr.isEmpty ? null : w.hr.reduce(max);
    final SignalQuality hr;
    if (hrMin == null) {
      hr = const SignalQuality(QualityLevel.unusable, [QualityReason.noData]);
    } else {
      hr = SignalQuality.from([
        if (hrMin < t.hrMin || hrMax! > t.hrMax) QualityReason.outOfRange,
        if (worn == false) QualityReason.notWorn,
      ], [
        if (w.hrJumps > 0) QualityReason.jump,
        if (hrMax! - hrMin > t.hrSpread) QualityReason.unstable,
        if (strongMotion) QualityReason.motion,
      ]);
    }

    return QualityWindow(
      startMs: startMs,
      eda: eda,
      heartRate: hr,
      data: data,
      worn: worn,
      motion: motion,
      edaMean: edaMean,
      edaMin: edaMin,
      edaDriftPerMin: drift,
      accelSd: accelSd,
      gyroP95: gyroP95,
      hrMin: hrMin,
      hrMax: hrMax,
      hrJumps: w.hrJumps,
      skinTemp: temp,
      lossPercent: loss,
    );
  }

  static double? _mean(List<double> v) =>
      v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

  static double? _sd(List<double> v) {
    if (v.length < 2) return null;
    final m = _mean(v)!;
    return sqrt(v.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) /
        v.length);
  }

  static double? _p95(List<double> v) {
    if (v.isEmpty) return null;
    final s = [...v]..sort();
    return s[(0.95 * (s.length - 1)).floor()];
  }

  /// Vector magnitudes, pairing the three axes sample by sample (the device
  /// sends the axes in packets of equal length).
  static List<double> _magnitudes(
      List<double> x, List<double> y, List<double> z) {
    final n = min(x.length, min(y.length, z.length));
    return [
      for (var i = 0; i < n; i++) sqrt(x[i] * x[i] + y[i] * y[i] + z[i] * z[i])
    ];
  }
}

class _Window {
  int packets = 0;
  int lost = 0;
  final eda = <double>[];
  double edlMax = double.negativeInfinity;
  final hr = <double>[];
  int hrJumps = 0;
  final t0 = <double>[];
  final th = <double>[];
  final ax = <double>[], ay = <double>[], az = <double>[];
  final gx = <double>[], gy = <double>[], gz = <double>[];
}
