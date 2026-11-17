import '../pet/pet_loadout.dart';

/// Um item à venda. Nome e preço vêm do servidor; o desenho vem do `id`.
class ShopItem {
  const ShopItem({
    required this.id,
    required this.slot,
    required this.name,
    required this.price,
    this.owned = false,
    this.equipped = false,
  });

  final String id;
  final LoadoutSlot slot;
  final String name;
  final int price;
  final bool owned;
  final bool equipped;

  /// Itens de uma categoria que este app não conhece são ignorados.
  static ShopItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final slot = LoadoutSlot.fromApi(json['category'] as String?);
    final id = json['id'];
    final name = json['name'];
    final price = json['price'];
    if (slot == null || id is! String || name is! String || price is! num) {
      return null;
    }
    return ShopItem(
      id: id,
      slot: slot,
      name: name,
      price: price.toInt(),
      owned: json['owned'] == true,
      equipped: json['equipped'] == true,
    );
  }
}

class ShopData {
  const ShopData({
    required this.coins,
    required this.items,
    required this.loadout,
  });

  final int coins;
  final List<ShopItem> items;

  /// O que o pet está vestindo agora.
  final PetLoadout loadout;

  List<ShopItem> inSlot(LoadoutSlot slot) => [
    for (final item in items)
      if (item.slot == slot) item,
  ];

  ShopItem? byId(String? id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  factory ShopData.fromJson(Map<String, dynamic> json) => ShopData(
    coins: (json['coins'] as num?)?.toInt() ?? 0,
    items: [
      for (final raw in (json['items'] as List?) ?? const [])
        ?ShopItem.tryParse(raw),
    ],
    loadout: PetLoadout.fromJson(json['loadout']),
  );
}
