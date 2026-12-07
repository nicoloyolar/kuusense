import 'package:flutter/material.dart';
import 'package:kuusense_firebase/kuusense_firebase.dart';
import 'package:kuusense_ui/kuusense_ui.dart';

export 'package:kuusense_ui/kuusense_ui.dart'
    show genericErrorMessage, showMessage, confirmDialog;

/// User-facing message for an error thrown by the repository or auth.
String errorMessage(Object error) => switch (error) {
  AuthFailure e => e.message,
  _ => genericErrorMessage,
};

/// Runs [action]; on failure shows a snack bar and returns false.
Future<bool> runWithFeedback(
  BuildContext context,
  Future<void> Function() action,
) => runWithKuuFeedback(context, action, errorMessage: errorMessage);

/// Opens an admin form with the KúuSense standard ([KuuFormDialog]).
Future<T?> showFormDialog<T>(
  BuildContext context, {
  required String title,
  required IconData icon,
  required WidgetBuilder builder,
}) => showKuuDialog<T>(
  context,
  dismissible: false,
  builder: (ctx) =>
      KuuFormDialog(title: title, icon: icon, child: builder(ctx)),
);
