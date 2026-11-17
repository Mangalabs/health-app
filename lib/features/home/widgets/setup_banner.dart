import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';

/// Convite para quem ainda não passou pelo "Sobre você" (contas antigas ou
/// quem pulou). Some assim que o perfil é configurado.
class SetupBanner extends StatelessWidget {
  const SetupBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const ValueKey('setup-banner'),
      color: AppColors.brandLilac.withValues(alpha: .2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.brandPurpleDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Complete seu perfil',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.brandPurpleDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Escolha o que acompanhar e conte um pouco sobre você. O seu pet '
            'e as suas metas ficam sob medida.',
            style: TextStyle(color: AppColors.mutedForeground),
          ),
          const SizedBox(height: 12),
          AppButton(
            key: const ValueKey('setup-start'),
            label: 'Começar',
            onPressed: () => context.push(AppRoutes.setup),
          ),
        ],
      ),
    );
  }
}
