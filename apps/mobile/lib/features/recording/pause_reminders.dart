import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One local notification shown [after] the app leaves the screen.
class PauseNotice {
  const PauseNotice(this.after, this.title, this.body);
  final Duration after;
  final String title;
  final String body;

  Map<String, Object> toMap() => {
    'afterSeconds': after.inSeconds,
    'title': title,
    'body': body,
  };
}

/// iOS only: tells the tutor to come back when a recording is paused because
/// the app went to the background (iOS suspends it and the EmotiBit stream
/// stops). The notices are scheduled on the phone itself (no network) by
/// the native side in ios/Runner/AppDelegate.swift, so they fire even while
/// the app is suspended. Failures are logged and ignored.
abstract final class PauseReminders {
  @visibleForTesting
  static const channel = MethodChannel('kuusense/pause_reminders');

  /// Shown on the lock screen, so they never include the child's name.
  static const notices = [
    PauseNotice(
      Duration.zero,
      'La grabación está en pausa',
      'Vuelve a KúuSense para seguir grabando la sesión.',
    ),
    PauseNotice(
      Duration(minutes: 2),
      'La grabación sigue en pausa',
      'Mientras KúuSense esté en segundo plano no se guardan datos del EmotiBit.',
    ),
    PauseNotice(
      Duration(minutes: 4),
      'Faltan datos en la sesión',
      'Lleva 4 minutos en pausa. Vuelve a KúuSense para seguir grabando '
          'o para detener la sesión.',
    ),
  ];

  /// Asks for permission the first time (iOS shows its dialog only once).
  static Future<void> requestPermission() => _call('requestPermission');

  /// Schedules every notice from now; replaces any pending ones.
  static Future<void> schedule() =>
      _call('schedule', [for (final n in notices) n.toMap()]);

  /// Removes pending and already shown notices.
  static Future<void> cancel() => _call('cancel');

  static Future<void> _call(String method, [Object? args]) async {
    try {
      await channel.invokeMethod<Object?>(method, args);
    } catch (e) {
      debugPrint('pause reminders $method failed: $e');
    }
  }
}
