import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/day_utils.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_input.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
import 'card_header.dart';

/// Aceita vírgula ou ponto; retorna null se não for um peso válido.
double? parseWeight(String input) {
  final value = double.tryParse(input.trim().replaceAll(',', '.'));
  if (value == null || !value.isFinite || value <= 0) return null;
  return value;
}

String formatKg(double kg) =>
    '${NumberFormat('0.0#', 'pt_BR').format(kg)} kg';

class WeightCard extends ConsumerStatefulWidget {
  const WeightCard({super.key});

  @override
  ConsumerState<WeightCard> createState() => _WeightCardState();
}

class _WeightCardState extends ConsumerState<WeightCard> {
  final _controller = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(bool hasToday) async {
    if (_saving) return;
    final kg = parseWeight(_controller.text);
    if (kg == null) {
      AppToast.show(
        context,
        title: 'Valor inválido',
        message: 'Insira um peso maior que zero (ex: 68,5).',
        type: ToastType.error,
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).addWeight(kg),
      successTitle: hasToday ? 'Peso atualizado' : 'Peso registrado',
      successMessage: formatKg(kg),
    );
    if (ok) {
      _controller.clear();
      ref.invalidate(weightHistoryProvider);
      ref.invalidate(gamificationProvider);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(weightHistoryProvider);

    return AppCard(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(40),
        topRight: Radius.circular(24),
        bottomRight: Radius.circular(40),
        bottomLeft: Radius.circular(32),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.monitor_weight_outlined,
            title: 'Peso corporal',
            subtitle: 'Acompanhe sua evolução',
          ),
          const SizedBox(height: 16),
          AsyncBody<List<WeightLog>>(
            value: history,
            onRetry: () => ref.invalidate(weightHistoryProvider),
            builder: (logs) {
              final sorted = [...logs]..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
              final now = DateTime.now();
              final today = sorted.where((l) => isSameLocalDay(l.loggedAt, now)).firstOrNull;
              final previous = today == null
                  ? sorted.firstOrNull
                  : sorted.where((l) => l.loggedAt.isBefore(today.loggedAt)).firstOrNull;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          label: 'Hoje',
                          value: today == null ? '--' : formatKg(today.weightKg),
                          highlight: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Stat(
                          label: 'Último',
                          value: previous == null ? '--' : formatKg(previous.weightKg),
                          caption: previous == null
                              ? null
                              : DateFormat('dd/MM').format(previous.loggedAt.toLocal()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    today != null ? 'Deseja atualizar seu peso de hoje?' : 'Registrar peso atual',
                    style: const TextStyle(color: AppColors.mutedForeground, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: AppInput(
                          controller: _controller,
                          hint: 'Ex: 68,5',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(today != null),
                          enabled: !_saving,
                          suffix: const Padding(
                            padding: EdgeInsets.only(right: 16),
                            child: Center(
                              widthFactor: 1,
                              child: Text('kg', style: TextStyle(color: AppColors.mutedForeground)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppButton(
                        label: today != null ? 'Atualizar' : 'Salvar',
                        expand: false,
                        loading: _saving,
                        onPressed: () => _submit(today != null),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.caption,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? caption;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.brandLilac.withValues(alpha: 0.12)
            : AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlight ? AppColors.brandLilac.withValues(alpha: 0.3) : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: highlight ? AppColors.brandPurple : AppColors.foreground,
            ),
          ),
          if (caption != null)
            Text(caption!, style: const TextStyle(color: AppColors.mutedForeground, fontSize: 12)),
        ],
      ),
    );
  }
}
