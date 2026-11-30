import 'package:emotibit/format.dart';
import 'package:test/test.dart';

const _header = '$splitHeaderPrefix,';

void main() {
  group('splitRawByTag', () {
    test('spreads samples since the previous packet, like DataParser', () {
      const raw = '1000,1,3,PG,1,100,10,11,12\n'
          '1120,2,3,PG,1,100,13,14,15\n';
      const sync = 'host_epoch_ms,device_ms\n'
          '10000,0\n20000,10000\n'; // offset 10 s, slope 1
      final pg = splitRawByTag(raw, sync)['PG']!.trim().split('\n');
      expect(pg.first, '${_header}PG');
      expect(pg.skip(1), [
        // First packet: no previous one, all samples at its timestamp.
        '11.000,1000.000,1,3,PG,1,100,10',
        '11.000,1000.000,1,3,PG,1,100,11',
        '11.000,1000.000,1,3,PG,1,100,12',
        // 120 ms / 3 samples = 40 ms apart, the last at the packet time.
        '11.040,1040.000,2,3,PG,1,100,13',
        '11.080,1080.000,2,3,PG,1,100,14',
        '11.120,1120.000,2,3,PG,1,100,15',
      ]);
    });

    test('after a gap reuses the last regular sample step', () {
      const raw = '1000,1,1,EA,1,100,1\n'
          '1100,2,2,EA,1,100,2,3\n' // step 50
          '9100,3,2,EA,1,100,4,5\n'; // 8 s gap
      const sync = 'host_epoch_ms,device_ms\n0,0\n';
      final ea = splitRawByTag(raw, sync)['EA']!.trim().split('\n');
      expect(ea.last, startsWith('9.100,9100.000,'));
      expect(ea[ea.length - 2], startsWith('9.050,9050.000,'));
    });

    test('keeps non-signal payloads whole and drops sync handshakes', () {
      const raw = '500,1,4,EM,1,100,RS,RE,PS,MN\n'
          '510,2,2,RD,1,100,TL,TU\n'
          '520,3,1,TL,1,100,2026-11-25_15-43-29-275851\n'
          '521,4,2,AK,1,100,2,RD\n';
      final out = splitRawByTag(raw, 'host_epoch_ms,device_ms\n1000,500\n');
      expect(out.keys, ['EM']);
      expect(out['EM']!.trim().split('\n').last,
          '1.000,500,1,4,EM,1,100,RS,RE,PS,MN');
    });

    test('leaves malformed lines out', () {
      final out = splitRawByTag('garbage\n1000,1,1,HR,1,100,70\n1000,2,',
          'host_epoch_ms,device_ms\n0,0\n');
      expect(out['HR']!.trim().split('\n'), hasLength(2));
    });
  });

  group('DeviceClock', () {
    test('prefers RD/TU handshakes, at the midpoint of the round trip', () {
      // RD sent at 1000, TU (phone UTC time) received at 1040: the phone's
      // time matches device 1020.
      const raw = '1000,1,2,RD,1,100,TL,TU\n'
          '1040,2,1,TU,1,100,2026-01-01_00-00-00-000000\n'
          '11000,3,2,RD,1,100,TL,TU\n'
          '11040,4,1,TU,1,100,2026-01-01_00-00-10-000000\n';
      final t0 = DateTime.utc(2026).millisecondsSinceEpoch;
      final clock = DeviceClock.forRecording(raw, 'host_epoch_ms,device_ms\n');
      expect(clock.hostMs(1020), t0);
      expect(clock.hostMs(6020), t0 + 5000);
    });

    test('ignores slow handshakes and falls back to sync.csv', () {
      const raw = '1000,1,2,RD,1,100,TL,TU\n'
          '1900,2,1,TU,1,100,2026-01-01_00-00-00-000000\n';
      final clock = DeviceClock.forRecording(
          raw, 'host_epoch_ms,device_ms\n5000,1000\n6000,2000\n');
      expect(clock.hostMs(1500), 5500);
    });

    test('fits a line through jittery pairs', () {
      final pairs = [
        for (var i = 0; i <= 60; i++)
          (i * 1000, 100000 + i * 1000 + (i.isEven ? 30 : -30)),
      ];
      final clock = DeviceClock(pairs);
      expect(clock.hostMs(30000), closeTo(130000, 2));
    });

    test('follows a reboot to the next epoch', () {
      final clock = DeviceClock([
        (100000, 1000000), (200000, 1100000), // before reboot
        (1000, 1200000), (101000, 1300000), // device clock restarted
      ]);
      expect(clock.hostMs(150000), 1050000);
      expect(clock.hostMs(51000), 1250000);
    });

    test('parses the EmotiBit time format', () {
      expect(parseEmotiBitUtc('2026-11-25_18-43-29-275851'),
          DateTime.utc(2026, 11, 25, 18, 43, 29, 275).millisecondsSinceEpoch);
      expect(parseEmotiBitUtc('nope'), isNull);
    });
  });
}
