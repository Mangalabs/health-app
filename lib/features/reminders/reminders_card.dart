import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_user.dart';
import '../../core/models/body_goal.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/run_action.dart';
import '../home/widgets/card_header.dart';
import 'care_alarms.dart';
import 'reminder_controller.dart';
import 'reminder_models.dart';
import 'reminder_notices.dart';
import 'reminder_settings.dart';

/// Ajustes dos lembretes deste aparelho (ficam só no celular, não na conta).
class RemindersCard extends ConsumerStatefulWidget {
  const RemindersCard({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<RemindersCard> createState() => _RemindersCardState();
}

class _RemindersCardState extends ConsumerState<RemindersCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runAction(context, action, errorTitle: 'Não foi possível atualizar');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reminderControllerProvider);
    final controller = ref.read(reminderControllerProvider.notifier);
    final modules = widget.profile.activeModules;
    final enabled = state.prefs.enabled;
    // Com botões nos avisos (Android), dá para escolher os horários.
    final buttons = ref.watch(careAlarmsProvider).supported;

    return AppCard(
      key: const ValueKey('reminders-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.notifications_none_rounded,
            title: 'Lembretes',
            subtitle: 'Convites gentis, só neste aparelho',
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const ValueKey('reminders-switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Receber lembretes'),
              value: enabled,
              onChanged: !state.loaded || _busy
                  ? null
                  : (on) => _run(() async {
                      if (on) {
                        await controller.enable();
                      } else {
                        await controller.disable();
                      }
                    }),
            ),
          ),
          if (state.permissionDenied)
            const Padding(
              key: ValueKey('reminders-denied'),
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                notificationsOffMessage,
                style: TextStyle(color: AppColors.destructive, fontSize: 13),
              ),
            ),
          if (enabled && state.exactDenied && !state.permissionDenied)
            const ExactAlarmNotice(),
          if (enabled) ...[
            for (final kind in ReminderKind.values)
              if (kind.availableFor(modules) &&
                  (buttons || kind != ReminderKind.weight)) ...[
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: ValueKey('reminder-kind-${kind.name}'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: Icon(kind.icon, color: AppColors.brandPurple),
                    title: Text(kind.label),
                    subtitle: Text(
                      kind == ReminderKind.meals &&
                              modules.contains(TrackedModule.fasting)
                          ? 'Dentro da sua janela de alimentação'
                          : buttons
                          ? describeReminder(kind, state.prefs.times)
                          : kind.when,
                    ),
                    value: state.prefs.kinds.contains(kind),
                    onChanged: _busy
                        ? null
                        : (on) => _run(
                            () => controller.setKind(kind, on ?? false),
                          ),
                  ),
                ),
                if (buttons &&
                    state.prefs.kinds.contains(kind) &&
                    !(kind == ReminderKind.meals &&
                        modules.contains(TrackedModule.fasting)))
                  Material(
                    type: MaterialType.transparency,
                    child: ReminderDetails(kind: kind, busy: _busy),
                  ),
              ],
            if (buttons)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Das 22h às 8h só o remédio toca. O que você já fez não é '
                  'lembrado de novo.',
                  style: TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 13,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('reminder-test'),
                onPressed: _busy ? null : () => _run(controller.sendTest),
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Enviar um teste'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
