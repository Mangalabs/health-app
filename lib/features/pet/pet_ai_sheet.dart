import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import 'pet_ai.dart';
import 'pet_dna.dart';

const petAiExamples = <String>[
  'Todo rosa, com cílios longos',
  'Caramelo e sorridente',
  'Azul com listras e olhos brilhantes',
  'Escuro e misterioso, mas fofo',
];

/// Pergunta como a pessoa imagina o pet e devolve o resultado da IA, ou null
/// se ela desistir.
Future<PetAiResult?> showPetAiSheet(
  BuildContext context, {
  required PetDna base,
}) {
  return showModalBottomSheet<PetAiResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => PetAiSheet(base: base),
  );
}

class PetAiSheet extends ConsumerStatefulWidget {
  const PetAiSheet({super.key, required this.base});

  final PetDna base;

  @override
  ConsumerState<PetAiSheet> createState() => _PetAiSheetState();
}

class _PetAiSheetState extends ConsumerState<PetAiSheet> {
  final _description = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_loading) return;
    final text = _description.text.trim();
    if (text.length < 3) {
      setState(() => _error = 'Descreva o pet com pelo menos 3 letras.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(petAiRepositoryProvider)
          .generate(base: widget.base, description: text);
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(
          error,
          fallback: 'Não foi possível criar agora. Tente de novo.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 6,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Criar com IA',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Conte como imagina o seu ${widget.base.species.label.toLowerCase()}. '
              'A IA escolhe cores e traços, e você ajusta o que quiser.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 20),
            TextField(
              key: const ValueKey('ai-description'),
              controller: _description,
              autofocus: true,
              enabled: !_loading,
              maxLength: 200,
              minLines: 2,
              maxLines: 3,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _generate(),
              decoration: InputDecoration(
                hintText: 'Ex.: pelagem cor de mel, olhos brilhantes…',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < petAiExamples.length; i++)
                  ActionChip(
                    key: ValueKey('ai-example-$i'),
                    label: Text(petAiExamples[i]),
                    onPressed: _loading
                        ? null
                        : () => setState(() {
                            _description.text = petAiExamples[i];
                            _error = null;
                          }),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  key: const ValueKey('ai-error'),
                  style: const TextStyle(
                    color: AppColors.destructive,
                    fontSize: 13,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            AppButton(
              key: const ValueKey('ai-generate'),
              label: 'Gerar',
              icon: const Icon(Icons.auto_awesome, size: 18),
              loading: _loading,
              onPressed: _generate,
            ),
          ],
        ),
      ),
    );
  }
}
