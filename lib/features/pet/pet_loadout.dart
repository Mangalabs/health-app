/// Onde cada item da loja vai no pet. O corpo (volume, músculos) não é um
/// espaço: ele espelha a vida real e não se compra.
enum LoadoutSlot {
  hair('HAIR', 'Cabelo'),
  outfit('OUTFIT', 'Roupa'),
  skin('SKIN', 'Pele'),
  background('BACKGROUND', 'Cenário');

  const LoadoutSlot(this.api, this.label);

  /// Valor usado pelo servidor em `category` e nas chaves de `petLoadout`.
  final String api;
  final String label;

  static LoadoutSlot? fromApi(String? value) {
    for (final slot in LoadoutSlot.values) {
      if (slot.api == value) return slot;
    }
    return null;
  }
}

/// Itens da loja que o pet está usando agora. Guarda só os ids; o desenho de
/// cada um vive em `pet_cosmetics.dart`, e um id que este app não conhece
/// simplesmente não é desenhado (versões novas da loja não quebram versões
/// antigas do app).
class PetLoadout {
  const PetLoadout({this.hair, this.outfit, this.skin, this.background});

  static const none = PetLoadout();

  final String? hair;
  final String? outfit;
  final String? skin;
  final String? background;

  bool get isEmpty =>
      hair == null && outfit == null && skin == null && background == null;

  String? idFor(LoadoutSlot slot) => switch (slot) {
    LoadoutSlot.hair => hair,
    LoadoutSlot.outfit => outfit,
    LoadoutSlot.skin => skin,
    LoadoutSlot.background => background,
  };

  /// Troca (ou tira, com `id` nulo) o item de um espaço.
  PetLoadout withSlot(LoadoutSlot slot, String? id) => PetLoadout(
    hair: slot == LoadoutSlot.hair ? id : hair,
    outfit: slot == LoadoutSlot.outfit ? id : outfit,
    skin: slot == LoadoutSlot.skin ? id : skin,
    background: slot == LoadoutSlot.background ? id : background,
  );

  /// Lê `{ "HAIR": "hair_bun", ... }`; qualquer outra coisa vira vazio.
  factory PetLoadout.fromJson(Object? json) {
    if (json is! Map) return none;
    String? read(LoadoutSlot slot) {
      final value = json[slot.api];
      return value is String && value.isNotEmpty ? value : null;
    }

    return PetLoadout(
      hair: read(LoadoutSlot.hair),
      outfit: read(LoadoutSlot.outfit),
      skin: read(LoadoutSlot.skin),
      background: read(LoadoutSlot.background),
    );
  }

  Map<String, String> toJson() => {
    for (final slot in LoadoutSlot.values)
      if (idFor(slot) != null) slot.api: idFor(slot)!,
  };

  @override
  bool operator ==(Object other) =>
      other is PetLoadout &&
      other.hair == hair &&
      other.outfit == outfit &&
      other.skin == skin &&
      other.background == background;

  @override
  int get hashCode => Object.hash(hair, outfit, skin, background);
}
