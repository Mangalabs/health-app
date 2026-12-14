import 'package:flutter/material.dart';

import '../../core/models/fasting_plan.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

/// O que a pessoa escolheu na tela de planos.
typedef PlanChoice = ({
  FastingPlan plan,
  int customHours,
  Map<int, FastingPlan> weekPlan,
  String startTime,
});

const _weekdayNames = [
  'Segunda',
  'Terça',
  'Quarta',
  'Quinta',
  'Sexta',
  'Sábado',
  'Domingo',
];

/// Escolha do plano, do plano por dia e do horário habitual.
class FastingPlansScreen extends StatefulWidget {
  const FastingPlansScreen({
    super.key,
    required this.plan,
    required this.customHours,
    required this.weekPlan,
    required this.startTime,
    this.extendedAvailableFrom,
    this.medicationNote = false,
  });

  final FastingPlan plan;
  final int customHours;
  final Map<int, FastingPlan> weekPlan;
  final String startTime;
  final DateTime? extendedAvailableFrom;
  final bool medicationNote;

  @override
  State<FastingPlansScreen> createState() => _PlansState();
}

class _PlansState extends State<FastingPlansScreen> {
  late FastingPlan _plan = widget.plan;
  late int _custom = widget.customHours;
  late final _week = {...widget.weekPlan};
  late String _startTime = widget.startTime;

  Future<void> _pickTime() async {
    final parts = _startTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 20,
        minute: int.tryParse(parts.last) ?? 0,
      ),
      helpText: 'Quando você costuma começar?',
      cancelText: 'Cancelar',
      confirmText: 'OK',
      hourLabelText: 'Hora',
      minuteLabelText: 'Minuto',
      errorInvalidText: 'Horário inválido',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      _startTime =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  void _save() => Navigator.of(context).pop<PlanChoice>((
    plan: _plan,
    customHours: _custom,
    weekPlan: _week,
    startTime: _startTime,
  ));

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: AppColors.mutedForeground, fontSize: 13);
    final titles = Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w700);

    return Scaffold(
      appBar: AppBar(title: const Text('Escolha o plano')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: AppButton(
            key: const ValueKey('fasting-plan-save'),
            label: 'Salvar',
            onPressed: _save,
          ),
        ),
      ),
      // Uma coluna só (sem lista preguiçosa): são poucos itens.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Os planos diários rendem o mesmo. Escolha o que cabe na sua '
              'rotina.',
              style: muted,
            ),
            for (final level in PlanLevel.values) ...[
              const SizedBox(height: 16),
              Text(level.title, style: titles),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) {
                  // O prolongado ocupa a linha inteira; os outros, meia.
                  final width = level == PlanLevel.extended
                      ? box.maxWidth
                      : (box.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final plan in FastingPlan.values)
                        if (plan.level == level)
                          SizedBox(width: width, child: _tile(plan)),
                    ],
                  );
                },
              ),
              if (level == PlanLevel.other && _plan == FastingPlan.custom)
                _customStepper(),
            ],
            const SizedBox(height: 24),
            Text('Plano por dia da semana', style: titles),
            const Text(
              'Opcional. Os dias em "Plano principal" seguem a escolha acima.',
              style: muted,
            ),
            for (var day = 1; day <= 7; day++)
              Row(
                children: [
                  SizedBox(width: 90, child: Text(_weekdayNames[day - 1])),
                  Expanded(
                    child: DropdownButton<FastingPlan?>(
                      key: ValueKey('week-$day'),
                      isExpanded: true,
                      value: _week[day],
                      items: [
                        const DropdownMenuItem(child: Text('Plano principal')),
                        for (final plan in FastingPlan.values)
                          if (!plan.isExtended)
                            DropdownMenuItem(
                              value: plan,
                              child: Text(plan.labelFor(_custom)),
                            ),
                      ],
                      onChanged: (plan) => setState(() {
                        plan == null ? _week.remove(day) : _week[day] = plan;
                      }),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              key: const ValueKey('fasting-start-time'),
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule),
              label: Text('Começo por volta das $_startTime'),
            ),
            if (widget.medicationNote) ...[
              const SizedBox(height: 10),
              const Text(
                'Remédio que precisa de comida: deixe o horário dentro da '
                'janela ou confirme com quem receitou.',
                style: muted,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tile(FastingPlan plan) {
    final selected = plan == _plan;
    final blocked = plan.isExtended ? widget.extendedAvailableFrom : null;
    return Semantics(
      selected: selected,
      child: GestureDetector(
        key: ValueKey('fasting-plan-${plan.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: blocked == null ? () => setState(() => _plan = plan) : null,
        child: AppCard(
          padding: const EdgeInsets.all(14),
          radius: BorderRadius.circular(20),
          color: selected
              ? AppColors.brandLilac.withValues(alpha: .35)
              : AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      plan.label,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brandPurpleDark,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle,
                      size: 20,
                      color: AppColors.brandPurpleDark,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                blocked == null
                    ? plan.description
                    : 'Disponível a partir de ${blocked.day}/${blocked.month}',
                style: const TextStyle(
                  color: AppColors.mutedForeground,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _customStepper() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        IconButton.filledTonal(
          key: const ValueKey('custom-minus'),
          tooltip: 'Menos uma hora',
          onPressed: _custom > FastingPlan.minCustomHours
              ? () => setState(() => _custom--)
              : null,
          icon: const Icon(Icons.remove),
        ),
        Expanded(
          child: Text(
            '$_custom h sem comer · ${24 - _custom} h para comer',
            key: const ValueKey('custom-hours'),
            textAlign: TextAlign.center,
          ),
        ),
        IconButton.filledTonal(
          key: const ValueKey('custom-plus'),
          tooltip: 'Mais uma hora',
          onPressed: _custom < FastingPlan.maxCustomHours
              ? () => setState(() => _custom++)
              : null,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
  );
}
