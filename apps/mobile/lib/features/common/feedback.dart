import 'package:flutter/material.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

export 'package:kuusense_ui/kuusense_ui.dart'
    show genericErrorMessage, showMessage, confirmDialog;

/// User-facing message for an error thrown by the repository or auth.
String errorMessage(Object error) => switch (error) {
  InviteFailure e => e.message,
  AuthFailure e => e.message,
  _ => genericErrorMessage,
};

/// Runs [action]; on failure shows a snack bar and returns false.
Future<bool> runWithFeedback(
  BuildContext context,
  Future<void> Function() action,
) => runWithKuuFeedback(context, action, errorMessage: errorMessage);

/// Centered spinner used while a stream has no data yet.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
