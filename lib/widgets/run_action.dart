import 'package:flutter/widgets.dart';

import '../core/api/api_client.dart';
import 'app_toast.dart';

/// Executa uma chamada à API e mostra o resultado em toast.
/// Retorna true se deu certo.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  String? successTitle,
  String? successMessage,
  String errorTitle = 'Ops!',
}) async {
  try {
    await action();
    if (context.mounted && successTitle != null) {
      AppToast.show(
        context,
        title: successTitle,
        message: successMessage,
        type: ToastType.success,
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      AppToast.show(
        context,
        title: errorTitle,
        message: apiErrorMessage(error),
        type: ToastType.error,
      );
    }
    return false;
  }
}
