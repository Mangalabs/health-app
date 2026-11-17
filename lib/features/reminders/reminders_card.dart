import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_user.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/run_action.dart';
import '../home/widgets/card_header.dart';
import 'reminder_controller.dart';
import 'reminder_models.dart';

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
                'As notificações estão desligadas para este app. Ative nas '
                'configurações do aparelho para receber os lembretes.',
                style: TextStyle(color: AppColors.destructive, fontSize: 13),
              ),
            ),
          if (enabled) ...[
            for (final kind in ReminderKind.values)
              if (kind.availableFor(modules))
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: ValueKey('reminder-kind-${kind.name}'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: Icon(kind.icon, color: AppColors.brandPurple),
                    title: Text(kind.label),
                    subtitle: Text(kind.when),
                    value: state.prefs.kinds.contains(kind),
                    onChanged: _busy
                        ? null
                        : (on) => _run(
                            () => controller.setKind(kind, on ?? false),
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
