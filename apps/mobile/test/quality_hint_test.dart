import 'package:emotibit/emotibit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuusense_mobile/features/recording/widgets/session_quality_hint.dart';

QualityWindow _w(List<QualityReason> eda, {bool? worn = true}) => QualityWindow(
  startMs: 0,
  eda: SignalQuality(
    eda.isEmpty ? QualityLevel.good : QualityLevel.doubtful,
    eda,
  ),
  heartRate: const SignalQuality(QualityLevel.good),
  data: const SignalQuality(QualityLevel.good),
  worn: worn,
);

String? _text(QualityWindow? q, {bool recording = false}) =>
    SessionQualityHint.hintFor(q, recording: recording)?.text;

void main() {
  test('nothing to say before data arrives', () {
    expect(_text(null), isNull);
    expect(_text(_w([QualityReason.noData])), isNull);
  });

  test('the most actionable problem wins', () {
    expect(
      _text(_w([QualityReason.noContact, QualityReason.settling], worn: false)),
      contains('suelto'),
    );
    expect(
      _text(_w([QualityReason.noContact, QualityReason.settling])),
      contains('no está tocando bien la piel'),
    );
    expect(_text(_w([QualityReason.lowSignal])), contains('muy débil'));
    expect(_text(_w([QualityReason.settling])), contains('esperar un minuto'));
    expect(
      _text(_w([QualityReason.settling]), recording: true),
      contains('primer minuto'),
    );
  });

  test('movement is never flagged to the tutor', () {
    expect(_text(_w([QualityReason.motion])), 'El sensor está bien puesto.');
    expect(_text(_w([])), 'El sensor está bien puesto.');
  });
}
