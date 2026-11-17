import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_user.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_button.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../auth/auth_controller.dart';
import '../home/widgets/daily_goal_card.dart' show CoinChip;
import '../pet/pet_dna.dart';
import '../pet/pet_loadout.dart';
import '../pet/pet_painter.dart';
import 'shop_models.dart';
import 'shop_repository.dart';

/// Loja de enfeites do pet: cabelo, roupa, pele e cenário.
///
/// Dá para "provar" qualquer item no pet antes de comprar. O corpo do pet não
/// está à venda: ele só reflete a rotina de quem cuida dele.
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  LoadoutSlot _slot = LoadoutSlot.hair;

  /// O que está sendo provado agora; começa com o que o pet já veste.
  PetLoadout? _preview;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? success, String? message}) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runAction(
      context,
      action,
      errorTitle: 'Não foi possível concluir',
      successTitle: success,
      successMessage: message,
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _buy(ShopItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Comprar ${item.name}?'),
        content: Text(
          'Custa ${item.price} moedas. O pet já sai vestindo o item.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Agora não'),
          ),
          TextButton(
            key: const ValueKey('shop-confirm-buy'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Comprar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => ref.read(shopProvider.notifier).buyAndWear(item),
      success: 'Item comprado',
      message: item.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final shop = ref.watch(shopProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const AppBackButton(fallback: AppRoutes.pet),
        title: const Text('Loja do pet'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: profile == null
                ? const SizedBox.shrink()
                : AsyncBody<ShopData>(
                    value: shop,
                    onRetry: () => ref.invalidate(shopProvider),
                    builder: (data) => _content(profile, data),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _content(Profile profile, ShopData data) {
    final dna = PetDna.fromJson(
      profile.petDna,
      species: PetSpecies.fromApi(profile.petSpecies),
    );
    final worn = data.loadout;
    final preview = _preview ?? worn;
    final shown = data.inSlot(_slot);
    final selectedId = preview.idFor(_slot);
    final selected = data.byId(selectedId);
    final isWorn = worn.idFor(_slot) == selectedId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Center(
          child: Container(
            key: const ValueKey('shop-stage'),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: PetView(dna: dna, loadout: preview, size: 190),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(
              child: Text(
                'As moedas vêm das suas metas do dia. Aqui só tem enfeites: '
                'o corpo do pet é só dele e não está à venda.',
                style: TextStyle(
                  color: AppColors.mutedForeground,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            CoinChip(coins: data.coins),
          ],
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final slot in LoadoutSlot.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('shop-slot-${slot.name}'),
                    label: Text(slot.label),
                    selected: _slot == slot,
                    onSelected: (_) => setState(() => _slot = slot),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: .74,
          children: [
            _Tile(
              key: ValueKey('shop-none-${_slot.name}'),
              label: 'Nenhum',
              selected: selectedId == null,
              badge: worn.idFor(_slot) == null ? 'Vestindo' : null,
              preview: PetView(
                dna: dna,
                loadout: preview.withSlot(_slot, null),
                size: 78,
              ),
              onTap: () => setState(
                () => _preview = preview.withSlot(_slot, null),
              ),
            ),
            for (final item in shown)
              _Tile(
                key: ValueKey('shop-item-${item.id}'),
                label: item.name,
                selected: selectedId == item.id,
                badge: item.equipped
                    ? 'Vestindo'
                    : item.owned
                    ? 'Seu'
                    : '${item.price} 🪙',
                muted: !item.owned && item.price > data.coins,
                preview: PetView(
                  dna: dna,
                  loadout: preview.withSlot(_slot, item.id),
                  size: 78,
                ),
                onTap: () => setState(
                  () => _preview = preview.withSlot(_slot, item.id),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _Action(
          selected: selected,
          isWorn: isWorn,
          wornInSlot: worn.idFor(_slot) != null,
          coins: data.coins,
          busy: _busy,
          onBuy: selected == null ? null : () => _buy(selected),
          onWear: selected == null
              ? null
              : () => _run(
                  () => ref.read(shopProvider.notifier).wear(_slot, selected.id),
                  success: 'Pronto!',
                  message: '${selected.name} vestido',
                ),
          onTakeOff: () => _run(
            () => ref.read(shopProvider.notifier).wear(_slot, null),
            success: 'Pronto!',
            message: 'Tirou o item',
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.label,
    required this.selected,
    required this.preview,
    required this.onTap,
    this.badge,
    this.muted = false,
  });

  final String label;
  final bool selected;
  final Widget preview;
  final VoidCallback onTap;
  final String? badge;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: badge == null ? label : '$label, $badge',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.brandPurpleDark : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Opacity(
            opacity: muted ? .6 : 1,
            child: Column(
              children: [
                Expanded(child: FittedBox(child: preview)),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (badge != null)
                  Text(
                    badge!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.mutedForeground,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// O botão principal muda conforme o que está selecionado.
class _Action extends StatelessWidget {
  const _Action({
    required this.selected,
    required this.isWorn,
    required this.wornInSlot,
    required this.coins,
    required this.busy,
    required this.onBuy,
    required this.onWear,
    required this.onTakeOff,
  });

  final ShopItem? selected;
  final bool isWorn;
  final bool wornInSlot;
  final int coins;
  final bool busy;
  final VoidCallback? onBuy;
  final VoidCallback? onWear;
  final VoidCallback onTakeOff;

  @override
  Widget build(BuildContext context) {
    final item = selected;

    // "Nenhum" escolhido: só há o que fazer se o pet estiver vestindo algo.
    if (item == null) {
      return wornInSlot
          ? AppButton(
              key: const ValueKey('shop-take-off'),
              label: 'Tirar do pet',
              variant: AppButtonVariant.outline,
              loading: busy,
              onPressed: onTakeOff,
            )
          : const SizedBox.shrink();
    }
    if (!item.owned) {
      final missing = item.price - coins;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            key: const ValueKey('shop-buy'),
            label: 'Comprar por ${item.price} moedas',
            loading: busy,
            onPressed: missing > 0 ? null : onBuy,
          ),
          if (missing > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Faltam $missing moedas. Cada meta do dia cumprida rende '
                'moedas, sem pressa.',
                key: const ValueKey('shop-missing'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.mutedForeground,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      );
    }
    if (isWorn) {
      return AppButton(
        key: const ValueKey('shop-take-off'),
        label: 'Tirar do pet',
        variant: AppButtonVariant.outline,
        loading: busy,
        onPressed: onTakeOff,
      );
    }
    return AppButton(
      key: const ValueKey('shop-wear'),
      label: 'Vestir',
      loading: busy,
      onPressed: onWear,
    );
  }
}
