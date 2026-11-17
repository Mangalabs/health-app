import 'package:flutter/material.dart';

/// "47,36", "50" ou "62,5": sem zeros sobrando e com vírgula.
String formatKg(double kg) => kg
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

/// O peso meta fica abaixo do mínimo saudável: a pessoa decide se segue.
/// Devolve true para "Continuar assim" e false para "Ajustar meta".
Future<bool> confirmBelowFloor(
  BuildContext context,
  double floorKg,
  String? message,
) async {
  final kg = formatKg(floorKg);
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('floor-dialog'),
      title: const Text('Cuidado com o peso meta'),
      content: Text(
        message?.isNotEmpty == true
            ? message!
            : 'Esse peso fica abaixo do mínimo saudável para a sua altura '
                  '($kg kg). Você pode seguir, mas as moedas vão só até $kg kg. '
                  'Se comer ou o peso estiver difícil, conversar com um '
                  'profissional de saúde pode ajudar.',
      ),
      actions: [
        TextButton(
          key: const ValueKey('floor-adjust'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Ajustar meta'),
        ),
        TextButton(
          key: const ValueKey('floor-continue'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Continuar assim'),
        ),
      ],
    ),
  );
  return result ?? false;
}
