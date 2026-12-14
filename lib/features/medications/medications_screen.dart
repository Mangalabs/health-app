import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../health/dose_plan.dart';
import '../health/health_models.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import '../reminders/reminder_controller.dart';
import '../reminders/reminder_notices.dart';
import 'medication_form.dart';

export 'medication_form.dart' show normalizeTime, validateTime;

class MedicationsScreen extends ConsumerWidget {
  const MedicationsScreen({super.key});

  /// Cadastra um remédio ou, com [med], edita o que já existe.
  Future<void> _save(
    BuildContext context,
    WidgetRef ref, [
    Medication? med,
  ]) async {
    final draft = await showModalBottomSheet<MedicationDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => MedicationForm(initial: med),
    );
    if (draft == null || !context.mounted) return;

    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).saveMedication(
            id: med?.id,
            name: draft.name,
            dosage: draft.dosage,
            times: draft.times,
            frequency: draft.frequency,
            weekdays: draft.weekdays,
            monthDay: draft.monthDay,
            stockCount: draft.stock,
          ),
      successTitle:
          med == null ? 'Medicamento adicionado' : 'Medicamento atualizado',
      successMessage: draft.name,
    );
    if (ok) {
      ref.invalidate(medicationsTodayProvider);
      ref.read(reminderControllerProvider.notifier).resync();
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, Medication med) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover medicamento?'),
        content: Text('${med.name} deixa de aparecer nas suas doses de hoje. O histórico é mantido.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover', style: TextStyle(color: AppColors.destructive)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).deactivateMedication(med.id),
      successTitle: 'Medicamento removido',
      successMessage: med.name,
    );
    if (ok) {
      ref.invalidate(medicationsTodayProvider);
      ref.read(reminderControllerProvider.notifier).resync();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(medicationsTodayProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const AppBackButton(fallback: AppRoutes.home),
        title: const Text('Medicamentos'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _save(context, ref),
        backgroundColor: AppColors.brandPurpleDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Adicionar'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                AsyncBody<MedicationsToday>(
                  value: today,
                  onRetry: () => ref.invalidate(medicationsTodayProvider),
                  builder: (data) {
                    if (data.items.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: Text(
                          'Nenhum medicamento ainda.\nToque em "Adicionar" para cadastrar o primeiro.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.mutedForeground),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        const MedicationReminderNotice(),
                        for (final med in data.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AppCard(
                              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      key: ValueKey('med-edit-${med.id}'),
                                      onTap: () => _save(context, ref, med),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${med.name} (${med.dosage})',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '${med.times.join(', ')} · ${frequencyLabel(med)}',
                                            style: const TextStyle(
                                              color: AppColors.mutedForeground,
                                              fontSize: 13,
                                            ),
                                          ),
                                          Text(
                                            '${stockLabel(med.stockCount)} · toque para editar',
                                            style: const TextStyle(
                                              color: AppColors.mutedForeground,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remover ${med.name}',
                                    onPressed: () => _remove(context, ref, med),
                                    icon: const Icon(Icons.delete_outline, color: AppColors.destructive),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
