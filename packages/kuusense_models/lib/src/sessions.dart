part of 'models.dart';

// ------------------------------------------------------------------ sessions

enum SessionStatus { recording, uploading, uploaded, failed }

/// Why a recording ended. Anything other than [stopped] means the session
/// ended on its own and is shown as incomplete.
enum SessionEndReason {
  /// The tutor stopped it.
  stopped,

  /// The EmotiBit did not come back within the reconnection window.
  deviceLost,

  /// The app was closed or killed mid-recording; recovered on the next start.
  appClosed,
}

/// A stretch of a session with no data from the EmotiBit (phone time). The
/// recording kept going and resumed when the device reconnected.
class SessionGap {
  const SessionGap({required this.fromMs, required this.toMs});

  /// Upper bound kept by the security rules.
  static const maxPerSession = 500;

  final int fromMs;
  final int toMs;

  Duration get duration => Duration(milliseconds: toMs - fromMs);

  factory SessionGap.fromMap(Map<String, dynamic> m) =>
      SessionGap(fromMs: _ms(m['fromMs']), toMs: _ms(m['toMs']));

  Map<String, dynamic> toMap() => {'fromMs': fromMs, 'toMs': toMs};
}

/// Latest values pushed by the phone every few seconds while recording.
class LiveSnapshot {
  LiveSnapshot({
    required this.updatedAtMs,
    this.heartRate,
    this.eda,
    this.temperature,
    this.batteryPercent,
  });

  final int updatedAtMs;
  final double? heartRate;
  final double? eda;
  final double? temperature;
  final double? batteryPercent;

  factory LiveSnapshot.fromMap(Map<String, dynamic> m) => LiveSnapshot(
        updatedAtMs: _ms(m['updatedAtMs']),
        heartRate: (m['heartRate'] as num?)?.toDouble(),
        eda: (m['eda'] as num?)?.toDouble(),
        temperature: (m['temperature'] as num?)?.toDouble(),
        batteryPercent: (m['batteryPercent'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toMap() => {
        'updatedAtMs': updatedAtMs,
        'heartRate': heartRate,
        'eda': eda,
        'temperature': temperature,
        'batteryPercent': batteryPercent,
      };
}

/// One continuous EmotiBit recording of a child. Raw data lives in Cloud
/// Storage; this doc holds metadata only.
class RecordingSession {
  RecordingSession({
    required this.id,
    required this.childId,
    required this.deviceId,
    required this.createdByUid,
    required this.startedAtMs,
    required this.status,
    this.endedAtMs,
    this.packetCount = 0,
    this.streams = const [],
    this.files = const {},
    this.live,
    this.appVersion = '',
    this.context = const SessionContext(),
    this.events = const [],
    this.stats,
    this.endReason,
    this.gaps = const [],
  });

  final String id;
  final String childId;
  final String deviceId;

  /// Tutor whose phone recorded the session; only that tutor uploads files.
  final String createdByUid;
  final int startedAtMs;
  final int? endedAtMs;
  final SessionStatus status;
  final int packetCount;

  /// Type tags observed during the session (e.g. EA, PG, HR).
  final List<String> streams;

  /// file name → Storage path.
  final Map<String, String> files;
  final LiveSnapshot? live;
  final String appVersion;
  final SessionContext context;

  /// Behaviors and notes marked during the session, in order.
  final List<SessionEvent> events;

  /// Whole-session figures, written with the files at upload time.
  final SessionStats? stats;

  /// Null while recording, and in sessions recorded before this field existed.
  final SessionEndReason? endReason;

  /// Stretches without device data (connection drops that recovered).
  final List<SessionGap> gaps;

  /// Ended by itself (device lost or app closed) instead of by the tutor.
  bool get isIncomplete =>
      endReason != null && endReason != SessionEndReason.stopped;

  Duration get duration => Duration(
      milliseconds:
          (endedAtMs ?? DateTime.now().millisecondsSinceEpoch) - startedAtMs);

  /// This session with its free text filled in (for tutors and admins).
  RecordingSession withNotes(SessionNotes n) {
    if (n.isEmpty) return this;
    final byTime = {for (final note in n.notes) note.atMs: note.text};
    return RecordingSession(
      id: id,
      childId: childId,
      deviceId: deviceId,
      createdByUid: createdByUid,
      startedAtMs: startedAtMs,
      endedAtMs: endedAtMs,
      status: status,
      packetCount: packetCount,
      streams: streams,
      files: files,
      live: live,
      appVersion: appVersion,
      context: context.withComment(n.comment),
      events: [
        for (final e in events)
          e.kind == BehaviorCatalog.noteId ? e.withNote(byTime[e.atMs]) : e,
      ],
      stats: stats,
      endReason: endReason,
      gaps: gaps,
    );
  }

  factory RecordingSession.fromMap(String id, Map<String, dynamic> m) =>
      RecordingSession(
        id: id,
        childId: m['childId'] as String? ?? '',
        deviceId: m['deviceId'] as String? ?? '',
        createdByUid: m['createdByUid'] as String? ?? '',
        startedAtMs: _ms(m['startedAtMs']),
        endedAtMs: m['endedAtMs'] == null ? null : _ms(m['endedAtMs']),
        status: SessionStatus.values.asNameMap()[m['status']] ??
            SessionStatus.failed,
        packetCount: _ms(m['packetCount']),
        streams: List<String>.from(m['streams'] as List? ?? const []),
        files: Map<String, String>.from(m['files'] as Map? ?? const {}),
        live: m['live'] == null
            ? null
            : LiveSnapshot.fromMap(Map<String, dynamic>.from(m['live'] as Map)),
        appVersion: m['appVersion'] as String? ?? '',
        context: m['context'] == null
            ? const SessionContext()
            : SessionContext.fromMap(
                Map<String, dynamic>.from(m['context'] as Map)),
        events: [
          for (final e in (m['events'] as List? ?? const []))
            SessionEvent.fromMap(Map<String, dynamic>.from(e as Map)),
        ],
        stats: m['stats'] == null
            ? null
            : SessionStats.fromMap(
                Map<String, dynamic>.from(m['stats'] as Map)),
        endReason: SessionEndReason.values.asNameMap()[m['endReason']],
        gaps: [
          for (final g in (m['gaps'] as List? ?? const []))
            SessionGap.fromMap(Map<String, dynamic>.from(g as Map)),
        ],
      );

  Map<String, dynamic> toMap() => {
        'childId': childId,
        'deviceId': deviceId,
        'createdByUid': createdByUid,
        'startedAtMs': startedAtMs,
        'endedAtMs': endedAtMs,
        'status': status.name,
        'packetCount': packetCount,
        'streams': streams,
        'files': files,
        'live': live?.toMap(),
        'appVersion': appVersion,
        'context': context.toMap(),
        'events': [for (final e in events) e.toMap()],
        if (stats != null) 'stats': stats!.toMap(),
        if (endReason != null) 'endReason': endReason!.name,
        if (gaps.isNotEmpty) 'gaps': [for (final g in gaps) g.toMap()],
      };
}

/// Min, mean and max of one signal over a session.
class SignalRange {
  const SignalRange({required this.min, required this.mean, required this.max});
  final double min, mean, max;

  static SignalRange? fromMap(Object? m) {
    if (m is! Map) return null;
    double v(String k) => (m[k] as num?)?.toDouble() ?? 0;
    return SignalRange(min: v('min'), mean: v('mean'), max: v('max'));
  }

  Map<String, double> toMap() => {'min': min, 'mean': mean, 'max': max};
}

/// Whole-session figures computed by the recorder (packages/emotibit
/// `SignalPreviewBuilder.statsJson`, same keys).
class SessionStats {
  const SessionStats({
    this.heartRate,
    this.eda,
    this.temperature,
    this.scrCount = 0,
    this.lossPercent = 0,
    this.batteryStart,
    this.batteryEnd,
    this.quality,
  });

  final SignalRange? heartRate;
  final SignalRange? eda;
  final SignalRange? temperature;

  /// Skin-conductance responses detected by the device.
  final int scrCount;

  /// Packets numbered by the device that never arrived, in percent.
  final double lossPercent;
  final double? batteryStart;
  final double? batteryEnd;

  /// Signal-quality summary; null in sessions recorded before it existed.
  final SessionQuality? quality;

  factory SessionStats.fromMap(Map<String, dynamic> m) => SessionStats(
        heartRate: SignalRange.fromMap(m['heartRate']),
        eda: SignalRange.fromMap(m['eda']),
        temperature: SignalRange.fromMap(m['temperature']),
        scrCount: _ms(m['scrCount']),
        lossPercent: (m['lossPercent'] as num?)?.toDouble() ?? 0,
        batteryStart: (m['batteryStart'] as num?)?.toDouble(),
        batteryEnd: (m['batteryEnd'] as num?)?.toDouble(),
        quality: SessionQuality.fromMap(m['quality']),
      );

  Map<String, dynamic> toMap() => {
        'heartRate': heartRate?.toMap(),
        'eda': eda?.toMap(),
        'temperature': temperature?.toMap(),
        'scrCount': scrCount,
        'lossPercent': lossPercent,
        'batteryStart': batteryStart,
        'batteryEnd': batteryEnd,
        if (quality != null) 'quality': quality!.toMap(),
      };
}

/// Share of the session's 10 s windows by signal quality, in percent
/// (packages/emotibit `QualitySummary.toJson`, same keys). "Good" windows
/// are the usable ones; the detail per window is in `quality.csv`.
class SessionQuality {
  const SessionQuality({
    this.windows = 0,
    this.edaGoodPercent = 0,
    this.edaDoubtfulPercent = 0,
    this.heartRateGoodPercent = 0,
    this.heartRateDoubtfulPercent = 0,
    this.noDataPercent = 0,
    this.strongMotionPercent = 0,
  });

  final int windows;
  final double edaGoodPercent, edaDoubtfulPercent;
  final double heartRateGoodPercent, heartRateDoubtfulPercent;
  final double noDataPercent, strongMotionPercent;

  static const keys = [
    'windows',
    'edaGoodPercent',
    'edaDoubtfulPercent',
    'heartRateGoodPercent',
    'heartRateDoubtfulPercent',
    'noDataPercent',
    'strongMotionPercent',
  ];

  static SessionQuality? fromMap(Object? m) {
    if (m is! Map) return null;
    double v(String k) => (m[k] as num?)?.toDouble() ?? 0;
    return SessionQuality(
      windows: (m['windows'] as num?)?.toInt() ?? 0,
      edaGoodPercent: v('edaGoodPercent'),
      edaDoubtfulPercent: v('edaDoubtfulPercent'),
      heartRateGoodPercent: v('heartRateGoodPercent'),
      heartRateDoubtfulPercent: v('heartRateDoubtfulPercent'),
      noDataPercent: v('noDataPercent'),
      strongMotionPercent: v('strongMotionPercent'),
    );
  }

  Map<String, num> toMap() => {
        'windows': windows,
        'edaGoodPercent': edaGoodPercent,
        'edaDoubtfulPercent': edaDoubtfulPercent,
        'heartRateGoodPercent': heartRateGoodPercent,
        'heartRateDoubtfulPercent': heartRateDoubtfulPercent,
        'noDataPercent': noDataPercent,
        'strongMotionPercent': strongMotionPercent,
      };
}
