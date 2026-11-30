import 'dart:math';

import 'packet.dart';
import 'type_tags.dart';

/// Maps the EmotiBit clock (ms since boot) to wall-clock time.
///
/// Built with [DeviceClock.forRecording], it uses the clock-sync handshakes
/// recorded in `raw.csv` (as the official DataParser does): the device sends
/// RD, the phone answers with its UTC time (TU), and that time is matched to
/// the midpoint of the round trip on the device clock. Without handshakes it
/// falls back to `sync.csv`, the phone's receive time of the packets, which
/// runs late by the WiFi latency (about 60 ms in the first real session).
///
/// The device clock restarts when the EmotiBit reboots, so the pairs are
/// split into epochs wherever the device time drops by more than
/// [rebootDropMs]. Within an epoch the mapping is a least-squares line, which
/// absorbs the jitter of the phone's receive times (like the official
/// DataParser, which also fits a line). Against DataParser output of a real
/// session the wall-clock times differ by at most ~5 ms.
///
/// [hostMs] is stateful: call it with the packets in `raw.csv` order so it
/// follows the reboots.
class DeviceClock {
  DeviceClock(List<(int device, int host)> pairs) : _epochs = _fitEpochs(pairs);

  /// Parses `sync.csv` (header `host_epoch_ms,device_ms`).
  factory DeviceClock.fromSyncCsv(String csv) {
    final pairs = <(int, int)>[];
    for (final line in csv.split('\n').skip(1)) {
      final parts = line.trim().split(',');
      if (parts.length < 2) continue;
      final host = int.tryParse(parts[0]);
      final device = int.tryParse(parts[1]);
      if (host != null && device != null) pairs.add((device, host));
    }
    return DeviceClock(pairs);
  }

  /// Handshakes from `raw.csv` when there are at least two, else `sync.csv`.
  factory DeviceClock.forRecording(String rawCsv, String syncCsv) {
    final pairs = handshakePairs(rawCsv);
    return pairs.length >= 2
        ? DeviceClock(pairs)
        : DeviceClock.fromSyncCsv(syncCsv);
  }

  /// (device ms, UTC ms) for every RD→TU handshake in `raw.csv` whose round
  /// trip is at most [maxRoundTripMs].
  static List<(int, int)> handshakePairs(String rawCsv) {
    final pairs = <(int, int)>[];
    int? rd;
    for (final line in rawCsv.split('\n')) {
      // Cheap pre-filter: the tag is the 4th field.
      if (!line.contains(',RD,') && !line.contains(',TU,')) continue;
      final p = EmotiBitPacket.tryParse(line);
      if (p == null) continue;
      if (p.typeTag == TypeTag.requestData) {
        rd = p.timestamp;
      } else if (p.typeTag == TypeTag.timestampUtc && rd != null) {
        final utc =
            p.payload.isEmpty ? null : parseEmotiBitUtc(p.payload.first);
        final rtt = p.timestamp - rd;
        if (utc != null && rtt >= 0 && rtt <= maxRoundTripMs) {
          pairs.add(((rd + p.timestamp) ~/ 2, utc));
        }
        rd = null;
      }
    }
    return pairs;
  }

  /// Handshakes slower than this are too uncertain to use.
  static const maxRoundTripMs = 200;

  /// A device-time drop larger than this is a reboot, not packet reordering
  /// (packets of different streams arrive up to ~1 s out of order).
  static const rebootDropMs = 5000;

  final List<_Line> _epochs;
  int _epoch = 0;
  int? _maxDevice;

  bool get isEmpty => _epochs.isEmpty;

  /// Wall-clock ms for a device timestamp, or null without sync data.
  int? hostMs(int deviceMs) {
    if (_epochs.isEmpty) return null;
    final max = _maxDevice;
    if (max != null && deviceMs < max - rebootDropMs) {
      if (_epoch + 1 < _epochs.length) _epoch++;
      _maxDevice = deviceMs;
    } else if (max == null || deviceMs > max) {
      _maxDevice = deviceMs;
    }
    return _epochs[_epoch].at(deviceMs);
  }

  static List<_Line> _fitEpochs(List<(int, int)> pairs) {
    final epochs = <List<(int, int)>>[];
    int? maxDevice;
    for (final p in pairs) {
      if (epochs.isEmpty ||
          (maxDevice != null && p.$1 < maxDevice - rebootDropMs)) {
        epochs.add([]);
        maxDevice = p.$1;
      }
      epochs.last.add(p);
      maxDevice = max(maxDevice!, p.$1);
    }
    return [for (final e in epochs) _Line.fit(e)];
  }
}

/// host = intercept + slope × device, fitted around the means for precision.
class _Line {
  _Line(this.meanDevice, this.meanHost, this.slope);

  factory _Line.fit(List<(int, int)> pairs) {
    final n = pairs.length;
    var sd = 0.0, sh = 0.0;
    for (final (d, h) in pairs) {
      sd += d;
      sh += h;
    }
    final md = sd / n, mh = sh / n;
    var cov = 0.0, varD = 0.0;
    for (final (d, h) in pairs) {
      cov += (d - md) * (h - mh);
      varD += (d - md) * (d - md);
    }
    // Under ~10 s of pairs the slope is noisy; the clocks tick at the same
    // rate to within ppm, so use 1.
    final span =
        pairs.map((p) => p.$1).reduce(max) - pairs.map((p) => p.$1).reduce(min);
    final slope = (varD == 0 || span < 10000) ? 1.0 : cov / varD;
    return _Line(md, mh, slope);
  }

  final double meanDevice, meanHost, slope;

  int at(int deviceMs) => (meanHost + (deviceMs - meanDevice) * slope).round();
}

/// Parses the EmotiBit time format `2026-11-25_18-43-29-275851` (as UTC) to
/// epoch ms, or null if malformed.
int? parseEmotiBitUtc(String s) {
  final m =
      RegExp(r'^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})-(\d{1,6})$')
          .firstMatch(s.trim());
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  final micros = int.parse(m.group(7)!.padRight(6, '0'));
  return DateTime.utc(g(1), g(2), g(3), g(4), g(5), g(6))
          .millisecondsSinceEpoch +
      micros ~/ 1000;
}

/// Splits a session's `raw.csv` into one CSV per type tag, in the same
/// layout as the official EmotiBit DataParser output, so tools written for
/// DataParser files work unchanged:
///
/// `LocalTimestamp,EmotiBitTimestamp,PacketNumber,DataLength,TypeTag,ProtocolVersion,DataReliability,<TAG>`
///
/// - LocalTimestamp: Unix time in seconds (3 decimals), from
///   [DeviceClock.forRecording].
/// - Signal tags get one row per sample, all samples of a packet sharing the
///   packet's timestamps (as in DataParser).
/// - Other tags (e.g. EM) get one row per packet with the whole payload.
/// - The clock-sync handshake tags (RD, TL, TU, AK) are left out; `raw.csv`
///   keeps them.
///
/// Returns tag → CSV text, tags in order of first appearance.
Map<String, String> splitRawByTag(String rawCsv, String syncCsv) {
  final clock = DeviceClock.forRecording(rawCsv, syncCsv);
  final out = <String, StringBuffer>{};
  final lastTs = <String, int>{};
  final lastStep = <String, double>{};
  for (final line in rawCsv.split('\n')) {
    final p = EmotiBitPacket.tryParse(line);
    if (p == null || _skipped.contains(p.typeTag)) continue;
    final tag = p.typeTag;
    final buf =
        out.putIfAbsent(tag, () => StringBuffer('$splitHeaderPrefix,$tag\n'));
    final tail = ',${p.packetNumber},${p.dataLength},'
        '$tag,${p.protocolVersion},${p.dataReliability},';
    if (!_perSample.contains(tag)) {
      final host = clock.hostMs(p.timestamp);
      buf
        ..write(host == null ? '' : (host / 1000).toStringAsFixed(3))
        ..write(',${p.timestamp}')
        ..write(tail)
        ..write(p.payload.join(','))
        ..write('\n');
      continue;
    }
    // The packet timestamp is the time of its last sample. As DataParser
    // does, the samples are spread evenly since the tag's previous packet;
    // after a gap (or for the first packet) the last regular step is used.
    final n = p.payload.length;
    final prev = lastTs[tag];
    final delta = prev == null ? null : (p.timestamp - prev) / n;
    final step = (delta != null && delta > 0 && delta <= _maxSampleStepMs)
        ? delta
        : lastStep[tag];
    if (step != null) lastStep[tag] = step;
    lastTs[tag] = p.timestamp;
    for (var i = 0; i < n; i++) {
      final device = step == null
          ? p.timestamp.toDouble()
          : p.timestamp - (n - 1 - i) * step;
      final host = clock.hostMs(device.round());
      final hostSec = host == null
          ? ''
          : ((host + (device - device.round())) / 1000).toStringAsFixed(3);
      buf
        ..write(hostSec)
        ..write(',')
        ..write(device.toStringAsFixed(3))
        ..write(tail)
        ..write(p.payload[i])
        ..write('\n');
    }
  }
  return {for (final e in out.entries) e.key: e.value.toString()};
}

/// Longer spacing between samples than this means packets were lost.
const _maxSampleStepMs = 1000;

/// Columns shared by every split file, before the tag's own value column.
const splitHeaderPrefix = 'LocalTimestamp,EmotiBitTimestamp,PacketNumber,'
    'DataLength,TypeTag,ProtocolVersion,DataReliability';

const _skipped = {
  TypeTag.requestData,
  TypeTag.timestampLocal,
  TypeTag.timestampUtc,
  TypeTag.ack,
};

final _perSample = {
  ...TypeTag.sensorStreams,
  ...TypeTag.derived,
  TypeTag.batteryPercent,
  TypeTag.batteryVoltage,
};
