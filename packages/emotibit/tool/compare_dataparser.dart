// Compares splitRawByTag with official DataParser output in a session folder.
// Usage: dart run tool/compare_dataparser.dart <session dir>
import 'dart:io';
import 'package:emotibit/format.dart';

void main(List<String> args) {
  final dir = args.single;
  final split = splitRawByTag(File('$dir/raw.csv').readAsStringSync(),
      File('$dir/sync.csv').readAsStringSync());
  var worstOverall = 0.0;
  for (final e in split.entries) {
    final f = File('$dir/raw_${e.key}.csv');
    if (!f.existsSync()) {
      print('${e.key}: no DataParser file');
      continue;
    }
    final ours = e.value.trim().split('\n');
    final theirs = f.readAsStringSync().trim().split('\n');
    var mismatch = 0;
    var worst = 0.0;
    var sum = 0.0;
    final n = ours.length < theirs.length ? ours.length : theirs.length;
    for (var i = 1; i < n; i++) {
      final a = ours[i].split(','), b = theirs[i].split(',');
      if (a.sublist(2).join(',') != b.sublist(2).join(',') ||
          (double.parse(a[1]) - double.parse(b[1])).abs() > 0.01) {
        mismatch++;
        continue;
      }
      final d = (double.parse(a[0]) - double.parse(b[0])).abs();
      sum += d;
      if (d > worst) worst = d;
    }
    if (worst > worstOverall) worstOverall = worst;
    print('${e.key}: rows ${ours.length - 1} vs ${theirs.length - 1}, '
        'mismatches $mismatch, time diff mean ${(sum / (n - 1) * 1000).toStringAsFixed(1)} ms, max ${(worst * 1000).toStringAsFixed(1)} ms');
  }
  print('worst ${(worstOverall * 1000).toStringAsFixed(1)} ms');
}
