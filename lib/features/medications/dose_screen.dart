import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_button.dart';
import '../reminders/medication_alarms.dart';
import '../reminders/reminder_controller.dart';

/// Aberta ao tocar no aviso: as respostas do aviso e "ignorar todas de hoje",
/// que não cabe nos três botões do Android. Funciona sem internet.
class DoseScreen extends ConsumerStatefulWidget {
  const DoseScreen({
    super.key,
    required this.medicationId,
    required this.slot,
    this.title = '',
  });

  final String medicationId;

  /// `2026-12-14T08:00`.
  final String slot;
  final String title;

  @override
  ConsumerState<DoseScreen> createState() => _DoseScreenState();
}

class _DoseScreenState extends ConsumerState<DoseScreen> {
  bool _busy = false;

  Future<void> _act(DoseAction action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref
        .read(medicationAlarmsProvider)
        .act(widget.medicationId, widget.slot, action);
    final reminders = ref.read(reminderControllerProvider.notifier);
    // Sem rede a resposta fica no aparelho: não segure a pessoa na tela.
    reminders.sendReplies();
    if (!mounted) return;
    context.canPop() ? context.pop() : context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final time = widget.slot.split('T').last;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const AppBackButton(fallback: AppRoutes.home),
        title: const Text('Hora do remédio'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(
                  Icons.medication_outlined,
                  size: 56,
                  color: AppColors.brandPurpleDark,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Dose das $time',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.mutedForeground),
                ),
                const SizedBox(height: 32),
                AppButton(
                  key: const ValueKey('dose-taken'),
                  label: 'Tomei',
                  onPressed: _busy ? null : () => _act(DoseAction.taken),
                ),
                for (final (key, label, action) in const [
                  ('dose-snooze', 'Lembrar em 15 min', DoseAction.snooze),
                  ('dose-skip', 'Ignorar esta dose', DoseAction.skipped),
                  (
                    'dose-skip-all',
                    'Ignorar todas de hoje',
                    DoseAction.skipAllToday,
                  ),
                ]) ...[
                  const SizedBox(height: 12),
                  AppButton(
                    key: ValueKey(key),
                    label: label,
                    variant: AppButtonVariant.outline,
                    onPressed: _busy ? null : () => _act(action),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
