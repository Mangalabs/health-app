import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/models/app_user.dart';
import '../auth/auth_controller.dart';
import '../goals/goals_repository.dart';
import '../health/health_providers.dart';
import '../pet/pet_loadout.dart';
import 'shop_models.dart';

class ShopRepository {
  ShopRepository(this._dio);

  final Dio _dio;

  ShopData _parse(Response<dynamic> response) => ShopData.fromJson(
    Map<String, dynamic>.from(unwrap(response.data) as Map),
  );

  Future<ShopData> list() async => _parse(await _dio.get('/shop'));

  Future<ShopData> buy(String itemId) async =>
      _parse(await _dio.post('/shop/items/$itemId/buy'));

  /// `itemId` nulo tira o que estiver vestido no espaço.
  Future<ShopData> equip(LoadoutSlot slot, String? itemId) async => _parse(
    await _dio.put(
      '/shop/loadout',
      data: {'category': slot.api, 'itemId': itemId},
    ),
  );
}

final shopRepositoryProvider = Provider<ShopRepository>(
  (ref) => ShopRepository(ref.watch(dioProvider)),
);

/// Loja e roupa do pet. Cada ação devolve a loja atualizada, que também vai
/// para o perfil da sessão (saldo e roupa aparecem certos nas outras telas).
class ShopController extends AsyncNotifier<ShopData> {
  @override
  Future<ShopData> build() => ref.read(shopRepositoryProvider).list();

  /// Compra e já veste o item.
  Future<void> buyAndWear(ShopItem item) async {
    final repository = ref.read(shopRepositoryProvider);
    var data = await repository.buy(item.id);
    _publish(data);
    data = await repository.equip(item.slot, item.id);
    _publish(data);
  }

  Future<void> wear(LoadoutSlot slot, String? itemId) async {
    _publish(await ref.read(shopRepositoryProvider).equip(slot, itemId));
  }

  void _publish(ShopData data) {
    state = AsyncData(data);
    final auth = ref.read(authControllerProvider.notifier);
    final profile = ref.read(authControllerProvider).user?.profile;
    if (profile != null) {
      auth.updateProfile(
        profile.copyWith(coins: data.coins, petLoadout: data.loadout.toJson()),
      );
    }
    ref.invalidate(gamificationProvider);
    ref.invalidate(dailyGoalProvider);
  }
}

final shopProvider = AsyncNotifierProvider.autoDispose<ShopController, ShopData>(
  ShopController.new,
);

/// Roupa do pet da sessão, para qualquer tela que desenhe o pet.
PetLoadout loadoutOf(Profile profile) => PetLoadout.fromJson(profile.petLoadout);
