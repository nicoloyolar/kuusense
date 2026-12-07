/// Recording clock, `mm:ss` (minutes keep counting past an hour).
String recordingClock(Duration d) =>
    '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
