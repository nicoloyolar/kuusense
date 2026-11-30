import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuusense_mobile/features/recording/pause_reminders.dart';
import 'package:kuusense_mobile/features/recording/recording_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PauseReminders', () {
    final calls = <MethodCall>[];
    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PauseReminders.channel, (call) async {
            calls.add(call);
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PauseReminders.channel, null);
    });

    test('schedules the notices at 0, 2 and 4 minutes', () async {
      await PauseReminders.schedule();
      expect(calls.single.method, 'schedule');
      final args = (calls.single.arguments as List).cast<Map>();
      expect(args.map((n) => n['afterSeconds']), [0, 120, 240]);
      for (final n in args) {
        expect(n['title'], isNotEmpty);
        expect(n['body'], isNotEmpty);
      }
    });

    test('cancel and permission reach the native side', () async {
      await PauseReminders.requestPermission();
      await PauseReminders.cancel();
      expect(calls.map((c) => c.method), ['requestPermission', 'cancel']);
    });

    test('a missing native side is ignored', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PauseReminders.channel, null);
      await expectLater(PauseReminders.schedule(), completes);
    });
  });

  group('gapStartFor', () {
    final hidden = DateTime(2026, 11, 30, 10, 0, 0);

    test('without a pause the gap starts when the drop is noticed', () {
      final noticed = hidden.add(const Duration(minutes: 1));
      expect(RecordingController.gapStartFor(noticed), noticed);
    });

    test('a drop noticed right after coming back starts at the pause', () {
      final shown = hidden.add(const Duration(minutes: 3));
      final noticed = shown.add(const Duration(seconds: 5));
      expect(
        RecordingController.gapStartFor(
          noticed,
          hiddenAt: hidden,
          shownAt: shown,
        ),
        hidden,
      );
    });

    test(
      'a drop noticed while still in the background starts at the pause',
      () {
        final noticed = hidden.add(const Duration(seconds: 6));
        expect(
          RecordingController.gapStartFor(noticed, hiddenAt: hidden),
          hidden,
        );
      },
    );

    test('a later drop is not blamed on an old pause', () {
      final shown = hidden.add(const Duration(minutes: 1));
      final noticed = shown.add(const Duration(minutes: 5));
      expect(
        RecordingController.gapStartFor(
          noticed,
          hiddenAt: hidden,
          shownAt: shown,
        ),
        noticed,
      );
    });
  });
}
