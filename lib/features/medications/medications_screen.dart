import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_input.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../health/health_models.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import '../reminders/reminder_controller.dart';

final _timeRegex = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Completa "9:00" para "09:00"; qualquer outro texto volta só sem espaços.
String normalizeTime(String value) {
  final text = value.trim();
  return RegExp(r'^\d:[0-5]\d$').hasMatch(text) ? '0$text' : text;
}

/// Valida `HH:MM`; retorna a mensagem de erro ou null.
String? validateTime(String value) => _timeRegex.hasMatch(normalizeTime(value))
    ? null
    : 'Use o formato HH:MM (ex: 08:00).';

class MedicationsScreen extends ConsumerWidget {
  const MedicationsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<_NewMedication>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _AddMedicationSheet(),
    );
    if (result == null || !context.mounted) return;

    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).createMedication(
            name: result.name,
            dosage: result.dosage,
            timeOfDay: result.timeOfDay,
            stockCount: result.stock,
          ),
      successTitle: 'Medicamento adicionado',
      successMessage: result.name,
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
        onPressed: () => _add(context, ref),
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
                        for (final med in data.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AppCard(
                              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${med.name} (${med.dosage})',
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          '${med.timeOfDay} · ${stockLabel(med.stockCount)}',
                                          style: const TextStyle(
                                            color: AppColors.mutedForeground,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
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

class _NewMedication {
  const _NewMedication(this.name, this.dosage, this.timeOfDay, this.stock);

  final String name;
  final String dosage;
  final String timeOfDay;
  final int stock;
}

class _AddMedicationSheet extends StatefulWidget {
  const _AddMedicationSheet();

  @override
  State<_AddMedicationSheet> createState() => _AddMedicationSheetState();
}

class _AddMedicationSheetState extends State<_AddMedicationSheet> {
  final _name = TextEditingController();
  final _dosage = TextEditingController();
  final _time = TextEditingController(text: '08:00');
  final _stock = TextEditingController(text: '30');

  @override
  void dispose() {
    _name.dispose();
    _dosage.dispose();
    _time.dispose();
    _stock.dispose();
    super.dispose();
  }

  // Erros ficam nos campos: um toast apareceria atrás da folha modal.
  String? _nameError;
  String? _dosageError;
  String? _timeError;
  String? _stockError;

  void _submit() {
    final stock = int.tryParse(_stock.text.trim());
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Informe o nome.' : null;
      _dosageError = _dosage.text.trim().isEmpty ? 'Informe a dosagem.' : null;
      _timeError = validateTime(_time.text);
      _stockError = stock == null || stock < 0 ? 'Informe 0 ou mais.' : null;
    });

    if ([_nameError, _dosageError, _timeError, _stockError].any((e) => e != null)) {
      return;
    }

    Navigator.of(context).pop(
      _NewMedication(
        _name.text.trim(),
        _dosage.text.trim(),
        normalizeTime(_time.text),
        stock!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Novo medicamento',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            AppInput(
              controller: _name,
              label: 'Nome',
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            AppInput(
              controller: _dosage,
              label: 'Dosagem',
              hint: 'Ex: 1 comprimido, 500mg',
              errorText: _dosageError,
              onChanged: (_) => setState(() => _dosageError = null),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    controller: _time,
                    label: 'Horário',
                    hint: 'HH:MM',
                    errorText: _timeError,
                    onChanged: (_) => setState(() => _timeError = null),
                    keyboardType: TextInputType.datetime,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppInput(
                    controller: _stock,
                    label: 'Estoque',
                    errorText: _stockError,
                    onChanged: (_) => setState(() => _stockError = null),
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            AppButton(label: 'Salvar', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
