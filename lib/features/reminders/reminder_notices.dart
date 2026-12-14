import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/run_action.dart';
import 'reminder_controller.dart';
import 'reminder_models.dart';

const notificationsOffMessage =
    'As notificações estão desligadas para este app. Ative nas configurações '
    'do aparelho para receber os lembretes.';

/// Aparece quando o Android não deixa tocar na hora exata.
class ExactAlarmNotice extends ConsumerWidget {
  const ExactAlarmNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Notice(
    message:
        'Os avisos podem atrasar. Permita “Alarmes e lembretes” para '
        'tocarem na hora certa.',
    actionKey: const ValueKey('reminders-exact'),
    actionLabel: 'Permitir',
    action: ref.read(reminderControllerProvider.notifier).allowExact,
  );
}

/// Na tela de remédios: diz o que falta para o aviso tocar, e resolve ali.
/// Com tudo certo, não ocupa espaço.
class MedicationReminderNotice extends ConsumerWidget {
  const MedicationReminderNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(reminderControllerProvider);
    if (!state.loaded) return const SizedBox.shrink();

    final on =
        state.prefs.enabled &&
        state.prefs.kinds.contains(ReminderKind.medication);
    final Widget notice;
    if (!on) {
      notice = _Notice(
        message: state.permissionDenied
            ? notificationsOffMessage
            : 'Os avisos de remédio estão desligados neste aparelho.',
        actionKey: const ValueKey('medication-reminder-enable'),
        actionLabel: 'Ligar aviso',
        action: ref
            .read(reminderControllerProvider.notifier)
            .enableMedication,
      );
    } else if (state.permissionDenied) {
      notice = const _Notice(message: notificationsOffMessage);
    } else if (state.exactDenied) {
      notice = const ExactAlarmNotice();
    } else {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        key: const ValueKey('medication-reminder-notice'),
        child: notice,
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.message,
    this.action,
    this.actionKey,
    this.actionLabel,
  });

  final String message;
  final Future<void> Function()? action;
  final Key? actionKey;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.notifications_off_outlined,
            size: 20,
            color: AppColors.brandPurple,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
        ],
      ),
      if (action != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: actionKey,
            onPressed: () => runAction(
              context,
              action!,
              errorTitle: 'Não foi possível atualizar',
            ),
            child: Text(actionLabel!),
          ),
        ),
    ],
  );
}
