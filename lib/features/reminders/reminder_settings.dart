import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/value_sheet.dart';
import 'care_plan.dart';
import 'reminder_controller.dart';
import 'reminder_models.dart';

const _cups = [200, 250, 300, 500];
const _maxTimes = 8;
const _mealNames = ['Café', 'Almoço', 'Jantar'];

/// O resumo do que está escolhido, na linha de cada tipo de aviso.
String describeReminder(ReminderKind kind, ReminderTimes times) =>
    switch (kind) {
      ReminderKind.water => _join([...times.water]..sort()),
      ReminderKind.meals => _join(times.meals),
      ReminderKind.exercise =>
        '${times.exercise} e última chamada às ${times.exerciseLast}',
      ReminderKind.weight => 'Uma vez por semana, às ${times.weight}',
      ReminderKind.fasting => 'Começo, tempo correndo e meta',
      ReminderKind.pet => '${times.pet}, se nada mais avisou',
      ReminderKind.medication => kind.when,
    };

String _join(List<String> times) => times.length < 2
    ? times.join()
    : '${times.sublist(0, times.length - 1).join(', ')} e ${times.last}';

/// Horários (e o copo, na água) de um tipo de aviso ligado.
class ReminderDetails extends ConsumerWidget {
  const ReminderDetails({super.key, required this.kind, this.busy = false});

  final ReminderKind kind;
  final bool busy;

  /// Abre o relógio; recusa o silêncio da noite.
  Future<String?> _pick(BuildContext context, String current) async {
    final (hour, minute) = parseTimeOfDay(current) ?? (12, 0);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !context.mounted) return null;
    if (inQuietHours(DateTime(2000, 1, 1, picked.hour, picked.minute))) {
      AppToast.show(
        context,
        title: 'Horário de descanso',
        message: 'Das 22h às 8h só o remédio toca.',
      );
      return null;
    }
    return '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _otherCup(BuildContext context, ReminderController c) async {
    final text = await showValueSheet(
      context,
      title: 'Meu copo',
      subtitle: 'Quantos ml cabem nele?',
      hint: 'ml',
      formatters: [FilteringTextInputFormatter.digitsOnly],
    );
    final ml = int.tryParse(text ?? '');
    if (ml != null && ml > 0 && ml <= 3000) await c.setCup(ml);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(reminderControllerProvider.select((s) => s.prefs));
    final controller = ref.read(reminderControllerProvider.notifier);
    final times = prefs.times;

    Widget time(
      String key,
      String label,
      String value,
      ReminderTimes Function(String) change,
    ) => ActionChip(
      key: ValueKey(key),
      label: Text('$label $value'),
      onPressed: busy
          ? null
          : () async {
              final picked = await _pick(context, value);
              if (picked != null) await controller.setTimes(change(picked));
            },
    );

    final List<Widget> chips = switch (kind) {
      ReminderKind.water => [
        for (final (i, value) in ([...times.water]..sort()).indexed)
          InputChip(
            key: ValueKey('water-time-$i'),
            label: Text(value),
            onDeleted: busy || times.water.length < 2
                ? null
                : () => controller.setTimes(
                    times.copyWith(
                      water: [...times.water]..remove(value),
                    ),
                  ),
          ),
        if (times.water.length < _maxTimes)
          ActionChip(
            key: const ValueKey('water-time-add'),
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Horário'),
            onPressed: busy
                ? null
                : () async {
                    final picked = await _pick(context, '12:00');
                    if (picked != null && !times.water.contains(picked)) {
                      await controller.setTimes(
                        times.copyWith(water: [...times.water, picked]..sort()),
                      );
                    }
                  },
          ),
      ],
      ReminderKind.meals => [
        for (var i = 0; i < 3; i++)
          time(
            'meal-time-$i',
            _mealNames[i],
            times.meals[i],
            (picked) =>
                times.copyWith(meals: [...times.meals]..[i] = picked),
          ),
      ],
      ReminderKind.exercise => [
        time(
          'exercise-time',
          'Lembrete',
          times.exercise,
          (picked) => times.copyWith(exercise: picked),
        ),
        time(
          'exercise-last-time',
          'Última chamada',
          times.exerciseLast,
          (picked) => times.copyWith(exerciseLast: picked),
        ),
      ],
      ReminderKind.weight => [
        time(
          'weight-time',
          'Às',
          times.weight,
          (picked) => times.copyWith(weight: picked),
        ),
      ],
      ReminderKind.pet => [
        time('pet-time', 'Às', times.pet, (p) => times.copyWith(pet: p)),
      ],
      ReminderKind.medication || ReminderKind.fasting => const [],
    };
    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (kind == ReminderKind.water) ...[
            Text(
              prefs.cupMl == null
                  ? 'Escolha o seu copo para registrar com um toque'
                  : 'Meu copo',
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final ml in _cups)
                  ChoiceChip(
                    key: ValueKey('cup-$ml'),
                    label: Text('$ml ml'),
                    selected: prefs.cupMl == ml,
                    onSelected: busy ? null : (_) => controller.setCup(ml),
                  ),
                ChoiceChip(
                  key: const ValueKey('cup-other'),
                  label: Text(
                    prefs.cupMl == null || _cups.contains(prefs.cupMl)
                        ? 'Outro'
                        : '${prefs.cupMl} ml',
                  ),
                  selected:
                      prefs.cupMl != null && !_cups.contains(prefs.cupMl),
                  onSelected: busy
                      ? null
                      : (_) => _otherCup(context, controller),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Wrap(spacing: 8, runSpacing: 4, children: chips),
        ],
      ),
    );
  }
}
