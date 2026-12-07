import 'package:flutter/material.dart';

import 'dialogs.dart';

/// Fallback user-facing message for an unexpected error.
const genericErrorMessage =
    'No se pudo completar la acción. Revisa tu conexión e inténtalo de nuevo.';

/// Shows [text] in a snack bar.
void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Runs [action]; on failure logs it, shows [errorMessage] of the error in a
/// snack bar and returns false.
Future<bool> runWithKuuFeedback(
  BuildContext context,
  Future<void> Function() action, {
  required String Function(Object error) errorMessage,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } catch (e, st) {
    debugPrint('action failed: $e\n$st');
    messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    return false;
  }
}

/// Yes/no dialog with the KúuSense standard ([showKuuConfirm]); resolves to
/// true only when the user confirms. [destructive] paints it as a danger.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
  IconData? icon,
}) => showKuuConfirm(
  context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
  icon:
      icon ??
      (destructive ? Icons.warning_amber_rounded : Icons.help_outline_rounded),
  tone: destructive ? KuuDialogTone.danger : KuuDialogTone.primary,
);
