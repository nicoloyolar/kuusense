import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:emotibit/emotibit.dart';

/// Terminal tool for working with an EmotiBit from a computer.
///
///   `dart run emotibit_cli:emotibit COMMAND [options]`
///   (or `make emotibit ARGS="..."` from the repo root)
Future<void> main(List<String> args) async {
  final runner = CommandRunner<void>('emotibit', 'Herramientas para EmotiBit (KúuSense).')
    ..addCommand(ScanCommand())
    ..addCommand(MonitorCommand())
    ..addCommand(RecordCommand())
    ..addCommand(AnalyzeCommand())
    ..addCommand(PreviewCommand())
    ..addCommand(QualityCommand())
    ..addCommand(SimulateCommand());
  try {
    await runner.run(args);
  } on UsageException catch (e) {
    stderr.writeln(e);
    exit(64);
  } on EmotiBitException catch (e) {
    stderr.writeln('Error: ${e.message}');
    exit(1);
  }
}

String _time() => DateTime.now().toIso8601String().substring(11, 23);
void _log(String line) => stdout.writeln('[${_time()}] $line');

void _addDiscoveryOptions(Command<void> c) {
  c.argParser
    ..addOption('ip', help: 'IP del EmotiBit (si la búsqueda por broadcast no funciona).')
    ..addOption('id', help: 'ID del EmotiBit a usar si hay varios en la red.')
    ..addFlag('verbose', abbr: 'v', help: 'Muestra cada mensaje del protocolo (diagnóstico).');
}

Future<List<DiscoveredEmotiBit>> _discover(Command<void> c) async {
  final ip = c.argResults!['ip'] as String?;
  final verbose = c.argResults!['verbose'] as bool;
  _log(ip == null ? 'Buscando EmotiBits en la red (broadcast)…' : 'Buscando EmotiBit en $ip…');
  return EmotiBitHost.discover(
    targets: ip == null ? null : [InternetAddress(ip)],
    timeout: const Duration(seconds: 3),
    log: verbose ? _log : null,
  );
}

// ---------------------------------------------------------------- scan

class ScanCommand extends Command<void> {
  ScanCommand() {
    _addDiscoveryOptions(this);
  }
  @override
  String get name => 'scan';
  @override
  String get description => 'Busca EmotiBits en la red WiFi.';

  @override
  Future<void> run() async {
    final found = await _discover(this);
    if (found.isEmpty) {
      _log('No se encontró ningún EmotiBit. Revisa docs/EMOTIBIT_PRIMEROS_PASOS.md');
      exitCode = 1;
      return;
    }
    for (final d in found) {
      stdout.writeln('  • ${d.deviceId.padRight(24)} ${d.address.address.padRight(16)} '
          '${d.isAvailable ? 'disponible' : 'EN USO por otro equipo'}');
    }
  }
}

// ---------------------------------------------------------------- monitor / record

class MonitorCommand extends Command<void> {
  MonitorCommand() {
    _addDiscoveryOptions(this);
    argParser
      ..addOption('record', help: 'Carpeta donde grabar la sesión (raw.csv, sync.csv, events.csv, signals.csv, stats.json, resumen.txt).')
      ..addOption('seconds', help: 'Detenerse después de N segundos (por defecto: hasta Ctrl+C).')
      ..addOption('refresh', defaultsTo: '2', help: 'Segundos entre actualizaciones de la tabla.');
  }

  @override
  String get name => 'monitor';
  @override
  String get description => 'Se conecta y muestra en vivo qué envía el EmotiBit (frecuencias, rangos, pérdidas).';

  String? get recordDir => argResults!['record'] as String?;

  @override
  Future<void> run() async {
    final found = await _discover(this);
    final wantedId = argResults!['id'] as String?;
    final candidates = found.where((d) => wantedId == null || d.deviceId == wantedId).toList();
    if (candidates.isEmpty) {
      throw EmotiBitException(wantedId == null
          ? 'No se encontró ningún EmotiBit.'
          : 'No se encontró el EmotiBit $wantedId (vistos: ${found.map((d) => d.deviceId).join(', ')}).');
    }
    if (candidates.length > 1) {
      _log('Hay ${candidates.length} EmotiBits; usando ${candidates.first.deviceId} (elige otro con --id).');
    }
    final device = candidates.first;
    if (!device.isAvailable) {
      _log('Atención: ${device.deviceId} reporta estar conectado a otro equipo (¿EmotiBit Oscilloscope abierto?).');
    }

    final verbose = argResults!['verbose'] as bool;
    _log('Conectando a ${device.deviceId} (${device.address.address})…');
    final conn = await EmotiBitHost.connect(device, log: verbose ? _log : null);
    _log('Conectado. Ctrl+C para terminar.');

    final stats = EmotiBitStats();
    SessionRecorder? recorder;
    if (recordDir != null) {
      recorder = await SessionRecorder.start(Directory(recordDir!));
      _log('Grabando en ${recorder.directory.absolute.path}');
    }

    final seenTags = <String>{};
    final sub = conn.packets.listen((p) {
      stats.add(p);
      recorder?.add(p);
      if (seenTags.add(p.typeTag) && !TypeTag.sensorStreams.contains(p.typeTag)) {
        _log('Nuevo tipo de paquete: ${p.typeTag} → ${p.toString()}');
      }
    });
    conn.controlMessages.listen((p) => _log('Mensaje de control: $p'));

    final done = Completer<String>();
    final secs = int.tryParse(argResults!['seconds'] as String? ?? '');
    if (secs != null) Timer(Duration(seconds: secs), () => done.complete('tiempo cumplido'));
    final sigint = ProcessSignal.sigint.watch().listen((_) {
      if (!done.isCompleted) done.complete('Ctrl+C');
    });
    conn.statusChanges.listen((s) {
      if (s == EmotiBitConnectionStatus.disconnected && !done.isCompleted) {
        done.complete('el EmotiBit se desconectó');
      }
    });

    final refresh = Duration(seconds: int.tryParse(argResults!['refresh'] as String) ?? 2);
    final ticker = Timer.periodic(refresh, (_) {
      if (!verbose && stdout.hasTerminal) stdout.write('\x1B[2J\x1B[H'); // clear screen
      stdout
        ..writeln('EmotiBit ${device.deviceId} · ${device.address.address}'
            '${recorder != null ? ' · ● grabando' : ''}')
        ..writeln(stats.toTable())
        ..writeln();
    });

    final reason = await done.future;
    ticker.cancel();
    await sigint.cancel();
    await sub.cancel();
    _log('Terminando ($reason)…');
    await conn.close();

    stdout
      ..writeln()
      ..writeln(stats.toTable());
    if (recorder != null) {
      await recorder.stop();
      await _writeStatsJson(recorder.directory.path, recorder.statsJson());
      final summary = File('${recorder.directory.path}/resumen.txt');
      await summary.writeAsString('EmotiBit ${device.deviceId} (${device.address.address})\n'
          'Inicio: ${recorder.startedAt}\nFin: ${recorder.endedAt}\n\n${stats.toTable()}\n');
      _log('Sesión guardada en ${recorder.directory.absolute.path}');
    }
    exit(0);
  }
}

class RecordCommand extends MonitorCommand {
  @override
  String get name => 'record';
  @override
  String get description => 'Igual que monitor, pero grabando en recordings/<fecha-hora>/ por defecto.';

  @override
  String? get recordDir {
    final explicit = argResults!['record'] as String?;
    if (explicit != null) return explicit;
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
    return 'recordings/$stamp';
  }
}

// ---------------------------------------------------------------- analyze

class AnalyzeCommand extends Command<void> {
  @override
  String get name => 'analyze';
  @override
  String get description => 'Analiza un raw.csv grabado (o un archivo de la microSD del EmotiBit).';
  @override
  String get invocation => 'emotibit analyze <archivo.csv>';

  @override
  Future<void> run() async {
    final rest = argResults!.rest;
    if (rest.isEmpty) usageException('Falta el archivo a analizar.');
    final file = File(rest.first);
    if (!file.existsSync()) throw EmotiBitException('No existe ${file.path}');

    final stats = EmotiBitStats();
    var lines = 0, malformed = 0;
    await for (final line in file.openRead().transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.trim().isEmpty) continue;
      lines++;
      final p = EmotiBitPacket.tryParse(line);
      p == null ? malformed++ : stats.add(p);
    }
    stdout
      ..writeln('${file.path}: $lines líneas, $malformed no reconocidas')
      ..writeln(stats.toTable());
  }
}

// ---------------------------------------------------------------- preview

/// Session figures for `make import-session` (keys match `SessionStats`).
Future<void> _writeStatsJson(String dir, Map<String, Object?> stats) =>
    File('$dir/stats.json').writeAsString(const JsonEncoder.withIndent('  ').convert(stats));

class PreviewCommand extends Command<void> {
  @override
  String get name => 'preview';
  @override
  String get description =>
      'Genera signals.csv (resumen por segundo), quality.csv (calidad cada 10 s) '
      'y stats.json de una grabación ya hecha.';
  @override
  String get invocation => 'emotibit preview <carpeta de la grabación>';

  @override
  Future<void> run() async {
    final rest = argResults!.rest;
    if (rest.isEmpty) usageException('Falta la carpeta de la grabación.');
    final dir = rest.first;
    final raw = File('$dir/raw.csv');
    final sync = File('$dir/sync.csv');
    if (!raw.existsSync() || !sync.existsSync()) {
      throw EmotiBitException('La carpeta debe tener raw.csv y sync.csv: $dir');
    }
    final rawText = await raw.readAsString();
    final syncText = await sync.readAsString();
    final preview = SignalPreviewBuilder.fromRecording(rawText, syncText);
    final quality = SignalQualityMonitor.fromRecording(rawText, syncText);
    final stats = sessionStatsJson(preview, quality);
    await File('$dir/signals.csv').writeAsString(preview.toCsv());
    await File('$dir/${SignalQualityMonitor.fileName}').writeAsString(quality.toCsv());
    await _writeStatsJson(dir, stats);
    stdout
      ..writeln('Escrito $dir/signals.csv, $dir/${SignalQualityMonitor.fileName} y $dir/stats.json')
      ..writeln(const JsonEncoder.withIndent('  ').convert(stats));
  }
}

// ---------------------------------------------------------------- quality

class QualityCommand extends Command<void> {
  @override
  String get name => 'quality';
  @override
  String get description =>
      'Evalúa la calidad de señal cada 10 s y escribe quality.csv y quality.json '
      'en cada grabación (busca raw.csv dentro de la carpeta, también en subcarpetas).';
  @override
  String get invocation => 'emotibit quality <carpeta>';

  @override
  Future<void> run() async {
    final rest = argResults!.rest;
    if (rest.isEmpty) usageException('Falta la carpeta.');
    final root = Directory(rest.first);
    if (!root.existsSync()) throw EmotiBitException('No existe la carpeta: ${root.path}');
    final dirs = [
      if (File('${root.path}/raw.csv').existsSync()) root,
      ...root
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.uri.pathSegments.last == 'raw.csv' && f.parent.path != root.path)
          .map((f) => f.parent),
    ]..sort((a, b) => a.path.compareTo(b.path));
    if (dirs.isEmpty) throw EmotiBitException('No hay grabaciones (raw.csv) en ${root.path}');

    String pct(int n, int of) => of == 0 ? '—' : '${(100 * n / of).round()} %';
    stdout.writeln('${'Grabación'.padRight(44)} ${'Min'.padLeft(5)} ${'EDA ok'.padLeft(7)} '
        '${'dudosa'.padLeft(7)} ${'Pulso ok'.padLeft(8)} ${'Sin datos'.padLeft(9)} ${'Mov. fuerte'.padLeft(11)}  Razones EDA');
    var total = 0, edaGood = 0, edaDoubt = 0, hrGood = 0, noData = 0, motion = 0;
    for (final dir in dirs) {
      final sync = File('${dir.path}/sync.csv');
      if (!sync.existsSync()) {
        stderr.writeln('Sin sync.csv, se omite: ${dir.path}');
        continue;
      }
      final m = SignalQualityMonitor.fromRecording(
          await File('${dir.path}/raw.csv').readAsString(), await sync.readAsString());
      await File('${dir.path}/quality.csv').writeAsString(m.toCsv());
      final s = m.summary();
      await File('${dir.path}/quality.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(s.toJson()));
      final reasons = <String, int>{};
      for (final w in m.windows) {
        for (final r in w.eda.reasons) {
          reasons[r.name] = (reasons[r.name] ?? 0) + 1;
        }
      }
      final top = (reasons.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(3)
          .map((e) => '${e.key} ${e.value}')
          .join(', ');
      final label = dir.path.substring(root.path.length).replaceFirst(RegExp(r'^/'), '');
      final shown = label.isEmpty ? dir.uri.pathSegments.where((p) => p.isNotEmpty).last : label;
      stdout.writeln('${(shown.length > 44 ? '…${shown.substring(shown.length - 43)}' : shown).padRight(44)} '
          '${(s.windows / 6).toStringAsFixed(1).padLeft(5)} '
          '${pct(s.edaGood, s.windows).padLeft(7)} ${pct(s.edaDoubtful, s.windows).padLeft(7)} '
          '${pct(s.heartRateGood, s.windows).padLeft(8)} ${pct(s.noData, s.windows).padLeft(9)} '
          '${pct(s.strongMotion, s.windows).padLeft(11)}  $top');
      total += s.windows;
      edaGood += s.edaGood;
      edaDoubt += s.edaDoubtful;
      hrGood += s.heartRateGood;
      noData += s.noData;
      motion += s.strongMotion;
    }
    if (dirs.length > 1) {
      stdout.writeln('${'TOTAL'.padRight(44)} ${(total / 6).toStringAsFixed(1).padLeft(5)} '
          '${pct(edaGood, total).padLeft(7)} ${pct(edaDoubt, total).padLeft(7)} '
          '${pct(hrGood, total).padLeft(8)} ${pct(noData, total).padLeft(9)} ${pct(motion, total).padLeft(11)}');
    }
    stdout.writeln('\nEscrito quality.csv y quality.json en cada grabación (tramos de 10 s).');
  }
}

// ---------------------------------------------------------------- simulate

class SimulateCommand extends Command<void> {
  SimulateCommand() {
    argParser
      ..addOption('id', defaultsTo: 'SIM-0001', help: 'ID del dispositivo simulado.')
      ..addOption('hr', defaultsTo: '72', help: 'Frecuencia cardíaca simulada (bpm).')
      ..addOption('port', defaultsTo: '${EmotiBitPorts.advertising}', help: 'Puerto UDP de anuncio.');
  }
  @override
  String get name => 'simulate';
  @override
  String get description => 'Ejecuta un EmotiBit simulado en este computador.';

  @override
  Future<void> run() async {
    final sim = EmotiBitSimulator(
      deviceId: argResults!['id'] as String,
      heartRateBpm: double.parse(argResults!['hr'] as String),
      advertisingPort: int.parse(argResults!['port'] as String),
    );
    sim.log.listen(_log);
    await sim.start();
    final ips = (await NetworkInterface.list(type: InternetAddressType.IPv4))
        .expand((i) => i.addresses)
        .map((a) => a.address);
    _log('IPs de este equipo: ${ips.join(', ')}. Ctrl+C para detener.');
    await ProcessSignal.sigint.watch().first;
    await sim.stop();
    exit(0);
  }
}
