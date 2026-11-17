import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_user.dart';
import '../auth/auth_controller.dart';
import 'reminder_controller.dart';

bool _sameReminderInputs(Profile a, Profile b) =>
    a.petName == b.petName &&
    a.setupCompleted == b.setupCompleted &&
    a.activeModules.length == b.activeModules.length &&
    a.activeModules.containsAll(b.activeModules);

/// Fica por cima do app e mantém os lembretes em dia: refaz a agenda quando a
/// sessão começa ou o perfil muda, e apaga tudo ao sair da conta.
class ReminderSync extends ConsumerWidget {
  const ReminderSync({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authControllerProvider, (previous, next) {
      final before = previous?.user;
      final now = next.user;
      final reminders = ref.read(reminderControllerProvider.notifier);
      if (before != null && now == null) {
        reminders.signedOut();
      } else if (now != null &&
          (before == null ||
              !_sameReminderInputs(before.profile, now.profile))) {
        reminders.resync();
      }
    });
    return child;
  }
}
