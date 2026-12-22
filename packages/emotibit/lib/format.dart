/// EmotiBit file formats only: packet parsing, type tags, session summaries
/// and the per-signal split of `raw.csv`. No sockets or files (`dart:io`), so
/// the web platform can use it; it never connects to a device.
library;

export 'src/packet.dart';
export 'src/preview.dart';
export 'src/quality.dart';
export 'src/split.dart';
export 'src/stats.dart';
export 'src/type_tags.dart';
