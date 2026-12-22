import 'package:emotibit/emotibit.dart';
import 'package:test/test.dart';

const _t0 = 1_700_000_000_000;

/// Feeds [seconds] of synthetic data, one burst of packets per second, the
/// way the device sends them: EDA 15 Hz, IMU 25 Hz, HR and temperature 1 Hz.
class _Feed {
  final m = SignalQualityMonitor();
  int _pn = 0;
  int _sec = 0;

  void add(String tag, List<num> values) {
    final ms = _sec * 1000;
    m.add(
      EmotiBitPacket(
        timestamp: ms,
        packetNumber: _pn++ & 0xFFFF,
        typeTag: tag,
        payload: [for (final v in values) '$v'],
      ),
      _t0 + ms,
    );
  }

  void seconds(
    int seconds, {
    double eda = 3.0,
    double edl = -19400,
    double? hr = 60,
    double temp = 33,
    bool shake = false,
    int skipPackets = 0,
  }) {
    for (var s = 0; s < seconds; s++) {
      _pn += skipPackets;
      add(TypeTag.eda, List.filled(15, eda));
      add(TypeTag.edl, [edl]);
      if (hr != null) add(TypeTag.heartRate, [hr]);
      add(TypeTag.thermopile, [temp]);
      // Still: gravity on Z. Shaking: the magnitude swings 0–2 g.
      final az = [for (var i = 0; i < 25; i++) shake ? (i.isEven ? 0.0 : 2.0) : 1.0];
      add(TypeTag.accelX, List.filled(25, 0));
      add(TypeTag.accelY, List.filled(25, 0));
      add(TypeTag.accelZ, az);
      final g = shake ? 300 : 2;
      add(TypeTag.gyroX, List.filled(25, g));
      add(TypeTag.gyroY, List.filled(25, 0));
      add(TypeTag.gyroZ, List.filled(25, 0));
      _sec++;
    }
  }

  /// Advances time without data (connection drop).
  void silence(int seconds) => _sec += seconds;
}

void main() {
  test('a still, well-placed sensor is good after settling', () {
    final f = _Feed()..seconds(80);
    final ws = f.m.windows;
    expect(ws, hasLength(8));
    expect(ws.first.startMs, _t0);
    expect(ws[1].startMs, _t0 + 10000);

    // First minute: EDA settling, heart rate fine.
    for (final w in ws.take(6)) {
      expect(w.eda.level, QualityLevel.doubtful);
      expect(w.eda.reasons, [QualityReason.settling]);
      expect(w.heartRate.isGood, isTrue);
    }
    final w = ws[6];
    expect(w.eda.isGood, isTrue);
    expect(w.heartRate.isGood, isTrue);
    expect(w.data.isGood, isTrue);
    expect(w.worn, isTrue);
    expect(w.motion, MotionLevel.still);
    expect(w.edaMean, closeTo(3.0, 1e-9));
    expect(w.edaDriftPerMin, closeTo(0, 1e-9));
    expect(w.lossPercent, 0);
  });

  test('EDA at the floor means no skin contact', () {
    final f = _Feed()..seconds(70, eda: 0.034, edl: 21000);
    final w = f.m.windows.last;
    expect(w.eda.level, QualityLevel.unusable);
    expect(w.eda.reasons, contains(QualityReason.noContact));
    // Heart rate is judged on its own.
    expect(w.heartRate.isGood, isTrue);
  });

  test('saturated EL makes EDA unusable', () {
    final f = _Feed()..seconds(70, eda: 0.5, edl: 26482);
    expect(f.m.windows.last.eda.reasons, [QualityReason.saturated]);
  });

  test('very low EDA is doubtful', () {
    final f = _Feed()..seconds(70, eda: 0.1);
    final w = f.m.windows.last;
    expect(w.eda.level, QualityLevel.doubtful);
    expect(w.eda.reasons, [QualityReason.lowSignal]);
  });

  test('EDA changing fast between windows is drift', () {
    final f = _Feed()
      ..seconds(70, eda: 3)
      ..seconds(10, eda: 5); // +2 µS in 10 s = 12 µS/min
    final w = f.m.windows.last;
    expect(w.edaDriftPerMin, closeTo(12, 1e-9));
    expect(w.eda.reasons, [QualityReason.drift]);
  });

  test('strong movement is reported and makes EDA and HR doubtful', () {
    final f = _Feed()
      ..seconds(70)
      ..seconds(10, shake: true);
    final w = f.m.windows.last;
    expect(w.motion, MotionLevel.strong);
    expect(w.accelSd, closeTo(1.0, 0.01)); // 13 zeros and 12 twos per second
    expect(w.gyroP95, 300);
    expect(w.eda.reasons, [QualityReason.motion]);
    expect(w.heartRate.reasons, [QualityReason.motion]);
  });

  test('impossible heart rate is unusable; jumps and spread are doubtful', () {
    final f = _Feed()
      ..seconds(10, hr: 60)
      ..seconds(1, hr: 211)
      ..seconds(9, hr: 60)
      ..seconds(5, hr: 60)
      ..seconds(5, hr: 100)
      ..seconds(10, hr: 60);
    final ws = f.m.windows;
    expect(ws[1].heartRate.level, QualityLevel.unusable);
    expect(ws[1].heartRate.reasons, contains(QualityReason.outOfRange));
    expect(ws[2].heartRate.level, QualityLevel.doubtful);
    expect(ws[2].heartRate.reasons, [QualityReason.jump]);
    expect(ws[2].hrJumps, 1);
    // 100 → 60 at the start of window 3: one jump there.
    expect(ws[3].heartRate.reasons, [QualityReason.jump]);
  });

  test('heart rate spread over 40 bpm in a window is unstable', () {
    final f = _Feed();
    for (var i = 0; i < 10; i++) {
      f.seconds(1, hr: 60.0 + i * 5); // 60…105, steps of 5 (no jumps)
    }
    expect(f.m.windows.single.heartRate.reasons, [QualityReason.unstable]);
  });

  test('a connection drop leaves windows without data', () {
    final f = _Feed()
      ..seconds(10)
      ..silence(20)
      ..seconds(10);
    final ws = f.m.windows;
    expect(ws, hasLength(4));
    for (final w in [ws[1], ws[2]]) {
      expect(w.data.reasons, [QualityReason.noData]);
      expect(w.eda.reasons, [QualityReason.noData]);
      expect(w.heartRate.reasons, [QualityReason.noData]);
      expect(w.motion, isNull);
      expect(w.worn, isNull);
    }
    expect(f.m.summary().noData, 2);
  });

  test('packet loss over 5 % is doubtful data', () {
    // 11 packets per second; skipping 1 per second loses ~8 %.
    final f = _Feed()..seconds(10, skipPackets: 1);
    final w = f.m.windows.single;
    expect(w.lossPercent, greaterThan(5));
    expect(w.data.reasons, [QualityReason.packetLoss]);
  });

  test('cold skin means the sensor is not worn', () {
    final f = _Feed()..seconds(70, temp: 25);
    final w = f.m.windows.last;
    expect(w.worn, isFalse);
    expect(w.eda.reasons, contains(QualityReason.notWorn));
    expect(w.heartRate.reasons, contains(QualityReason.notWorn));
  });

  test('summary counts windows by level', () {
    final f = _Feed()
      ..seconds(70)
      ..seconds(10, shake: true);
    final s = f.m.summary();
    expect(s.windows, 8);
    expect(s.edaGood, 1); // window 6; 0–5 settling, 7 motion
    expect(s.edaDoubtful, 7);
    expect(s.heartRateGood, 7);
    expect(s.strongMotion, 1);
    expect(s.toJson()['edaGoodPercent'], 12.5);
  });

  test('CSV has one row per window with stable ids', () {
    final f = _Feed()
      ..seconds(10, eda: 0.03)
      ..silence(10);
    f.seconds(1);
    final rows = f.m.toCsv().trim().split('\n');
    expect(rows.first, SignalQualityMonitor.csvHeader);
    expect(rows, hasLength(4));
    final first = rows[1].split(',');
    expect(first[0], '$_t0');
    expect(first[1], 'unusable');
    expect(first[2], 'noContact|settling');
    expect(first[3], 'good');
    expect(first[7], '1');
    expect(first[8], 'still');
    expect(rows[2].split(',').sublist(1, 7),
        ['unusable', 'noData', 'unusable', 'noData', 'unusable', 'noData']);
  });

  test('rates a recording, mapping device time with sync.csv', () {
    const raw = '1000,1,1,EA,1,100,5.0\n'
        '12000,2,1,EA,1,100,7.0\n'
        '12000,3,1,HR,1,100,70\n';
    const sync = 'host_epoch_ms,device_ms\n10000,1000\n21000,12000\n';
    final ws = SignalQualityMonitor.fromRecording(raw, sync).windows;
    expect(ws, hasLength(2));
    expect(ws[0].startMs, 10000);
    expect(ws[0].edaMean, 5.0);
    expect(ws[1].edaMean, 7.0);
    expect(ws[1].hrMin, 70);
    expect(ws[0].heartRate.reasons, [QualityReason.noData]);
  });

  test('long live sessions keep only the open windows in memory', () {
    final f = _Feed()..seconds(600);
    expect(f.m.windows, hasLength(60));
    // Rated windows match a one-shot rating of the same data.
    expect(f.m.windows[6].eda.isGood, isTrue);
    expect(f.m.windows.last.startMs, _t0 + 590000);
  });

  test('current rates the window being filled', () {
    final f = _Feed();
    expect(f.m.current, isNull);
    f.seconds(63, eda: 0.03);
    final c = f.m.current!;
    expect(c.startMs, _t0 + 60000);
    expect(c.eda.reasons, [QualityReason.noContact]);
    f.seconds(10, eda: 3);
    expect(f.m.current!.eda.level, isNot(QualityLevel.unusable));
  });

  test('a packet for an already rated window is ignored', () {
    final f = _Feed()..seconds(30);
    final before = f.m.windows.first.edaMean;
    f.m.add(
      const EmotiBitPacket(
          timestamp: 0, packetNumber: 1, typeTag: TypeTag.eda, payload: ['100']),
      _t0 + 500,
    );
    expect(f.m.windows.first.edaMean, before);
  });
}
