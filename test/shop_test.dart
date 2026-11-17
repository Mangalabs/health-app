import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_loadout.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';
import 'package:healthy_app/features/shop/shop_models.dart';
import 'package:healthy_app/features/shop/shop_repository.dart';
import 'package:healthy_app/features/shop/shop_screen.dart';

const _allIds = [
  'hair_tuft',
  'hair_bangs',
  'hair_bun',
  'hair_pigtails',
  'outfit_bandana',
  'outfit_bowtie',
  'outfit_collar',
  'outfit_cape',
  'skin_candy',
  'skin_gold',
  'skin_galaxy',
  'bg_clouds',
  'bg_meadow',
  'bg_sunset',
  'bg_night',
];

PetLoadout _loadoutWith(String id) {
  final slot = switch (id.split('_').first) {
    'hair' => LoadoutSlot.hair,
    'outfit' => LoadoutSlot.outfit,
    'skin' => LoadoutSlot.skin,
    _ => LoadoutSlot.background,
  };
  return PetLoadout.none.withSlot(slot, id);
}

Future<Uint8List> _render(PetPainter painter) async {
  final recorder = ui.PictureRecorder();
  painter.paint(ui.Canvas(recorder), const Size(160, 160));
  final image = await recorder.endRecording().toImage(160, 160);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

void main() {
  group('PetLoadout', () {
    test('lê o que o servidor manda e ignora o resto', () {
      final loadout = PetLoadout.fromJson({
        'HAIR': 'hair_bun',
        'SKIN': '',
        'OUTFIT': 7,
        'BODY': 'muscle_max',
      });
      expect(loadout.hair, 'hair_bun');
      expect(loadout.skin, isNull);
      expect(loadout.outfit, isNull);
      expect(PetLoadout.fromJson(null), PetLoadout.none);
      expect(PetLoadout.fromJson('texto'), PetLoadout.none);
      expect(PetLoadout.none.isEmpty, isTrue);
    });

    test('troca e tira itens sem mexer nos outros espaços', () {
      final base = PetLoadout.none
          .withSlot(LoadoutSlot.hair, 'hair_bun')
          .withSlot(LoadoutSlot.background, 'bg_night');
      final swapped = base.withSlot(LoadoutSlot.hair, 'hair_tuft');
      expect(swapped.hair, 'hair_tuft');
      expect(swapped.background, 'bg_night');
      expect(base.withSlot(LoadoutSlot.hair, null).hair, isNull);
      expect(base.toJson(), {'HAIR': 'hair_bun', 'BACKGROUND': 'bg_night'});
      expect(PetLoadout.fromJson(base.toJson()), base);
    });

    test('não existe espaço para o corpo do pet', () {
      expect(
        LoadoutSlot.values.map((s) => s.api),
        unorderedEquals(['HAIR', 'OUTFIT', 'SKIN', 'BACKGROUND']),
      );
    });

    test('o perfil guarda a roupa e preserva no copyWith', () {
      final profile = Profile.fromJson({
        'id': 'p1',
        'name': 'Ana',
        'petLoadout': {'HAIR': 'hair_bun', 'X': 3},
      });
      expect(profile.petLoadout, {'HAIR': 'hair_bun'});
      expect(profile.copyWith(coins: 5).petLoadout, {'HAIR': 'hair_bun'});
      expect(
        profile.copyWith(petLoadout: const {'SKIN': 'skin_gold'}).petLoadout,
        {'SKIN': 'skin_gold'},
      );
      expect(Profile.fromJson({'id': 'p', 'name': 'n'}).petLoadout, isEmpty);
    });
  });

  group('ShopData', () {
    test('ignora categorias e itens que este app não conhece', () {
      final data = ShopData.fromJson({
        'coins': 12,
        'loadout': {'HAIR': 'hair_bun'},
        'items': [
          {
            'id': 'hair_bun',
            'category': 'HAIR',
            'name': 'Coque',
            'price': 25,
            'owned': true,
            'equipped': true,
          },
          {'id': 'x', 'category': 'ROBOT', 'name': 'X', 'price': 1},
          {'id': 'y', 'category': 'HAIR', 'name': 'Y'},
          'lixo',
        ],
      });
      expect(data.coins, 12);
      expect(data.items.map((i) => i.id), ['hair_bun']);
      expect(data.items.single.equipped, isTrue);
      expect(data.loadout.hair, 'hair_bun');
      expect(data.inSlot(LoadoutSlot.outfit), isEmpty);
      expect(data.byId('hair_bun')?.name, 'Coque');
      expect(data.byId('nada'), isNull);
    });
  });

  group('desenho dos itens', () {
    testWidgets('cada item muda o desenho de todas as espécies', (tester) async {
      await tester.runAsync(() async {
        for (final species in PetSpecies.values) {
          final dna = PetDna.initial(species, seed: 3);
          final plain = await _render(PetPainter(dna));
          for (final id in _allIds) {
            final dressed = await _render(
              PetPainter(dna, loadout: _loadoutWith(id)),
            );
            expect(
              dressed,
              isNot(equals(plain)),
              reason: '$id não aparece em ${species.label}',
            );
          }
        }
      });
    });

    testWidgets('id desconhecido não desenha nada nem quebra', (tester) async {
      await tester.runAsync(() async {
        final dna = PetDna.initial(PetSpecies.cat);
        final plain = await _render(PetPainter(dna));
        for (final slot in LoadoutSlot.values) {
          final loadout = PetLoadout.none.withSlot(slot, 'item_do_futuro');
          expect(await _render(PetPainter(dna, loadout: loadout)), plain);
        }
      });
    });

    testWidgets('tudo junto desenha sem erro em todas as espécies', (
      tester,
    ) async {
      const all = PetLoadout(
        hair: 'hair_pigtails',
        outfit: 'outfit_cape',
        skin: 'skin_galaxy',
        background: 'bg_night',
      );
      for (final species in PetSpecies.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: PetView(
              dna: PetDna.initial(species).copyWith(
                accessory: PetAccessory.scarf,
              ),
              loadout: all,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('ShopScreen', () {
    late _FakeShopRepo repo;
    late _FakeAuth auth;

    Future<void> open(
      WidgetTester tester, {
      int coins = 40,
      Set<String> owned = const {},
    }) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      repo = _FakeShopRepo(startingCoins: coins);
      owned.forEach(repo.own);
      auth = _FakeAuth();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => auth),
            shopRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const ShopScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      final finder = find.byKey(ValueKey(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('mostra o saldo, as categorias e os itens de cabelo', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('Loja do pet'), findsOneWidget);
      expect(find.byKey(const ValueKey('coin-chip')), findsOneWidget);
      expect(find.text('40'), findsOneWidget);
      for (final slot in LoadoutSlot.values) {
        expect(find.byKey(ValueKey('shop-slot-${slot.name}')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('shop-none-hair')), findsOneWidget);
      expect(find.text('Coque'), findsOneWidget);
      expect(find.text('Topete'), findsOneWidget);
      expect(find.text('25 🪙'), findsOneWidget);
      // Avisa que o corpo não está à venda.
      expect(find.textContaining('não está à venda'), findsOneWidget);
    });

    testWidgets('provar um item não compra nem veste', (tester) async {
      await open(tester);
      await tapKey(tester, 'shop-item-hair_bun');

      expect(find.byKey(const ValueKey('shop-buy')), findsOneWidget);
      expect(find.text('Comprar por 25 moedas'), findsOneWidget);
      expect(repo.calls, isEmpty);
    });

    testWidgets('sem moedas suficientes o botão fica travado, sem pressão', (
      tester,
    ) async {
      await open(tester, coins: 10);
      await tapKey(tester, 'shop-item-hair_bun');

      final button = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('shop-buy')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
      expect(find.byKey(const ValueKey('shop-missing')), findsOneWidget);
      expect(find.textContaining('Faltam 15 moedas'), findsOneWidget);
      expect(repo.calls, isEmpty);
    });

    testWidgets('compra pede confirmação, cobra, já veste e atualiza o perfil', (
      tester,
    ) async {
      await open(tester);
      await tapKey(tester, 'shop-item-hair_bun');
      await tapKey(tester, 'shop-buy');

      expect(find.text('Comprar Coque?'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await tapKey(tester, 'shop-confirm-buy');

      expect(repo.calls, ['buy hair_bun', 'equip HAIR hair_bun']);
      expect(find.text('Item comprado'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-take-off')), findsOneWidget);

      // A sessão fica com o saldo e a roupa novos.
      expect(auth.updated?.coins, 15);
      expect(auth.updated?.petLoadout, {'HAIR': 'hair_bun'});
    });

    testWidgets('"Agora não" desiste da compra', (tester) async {
      await open(tester);
      await tapKey(tester, 'shop-item-hair_bun');
      await tapKey(tester, 'shop-buy');
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();

      expect(repo.calls, isEmpty);
      expect(find.text('40'), findsOneWidget);
    });

    testWidgets('item que já é seu: vestir e tirar, sem cobrar', (tester) async {
      await open(tester, owned: {'hair_tuft'});
      expect(find.text('Seu'), findsOneWidget);

      await tapKey(tester, 'shop-item-hair_tuft');
      expect(find.byKey(const ValueKey('shop-buy')), findsNothing);
      await tapKey(tester, 'shop-wear');
      expect(repo.calls, ['equip HAIR hair_tuft']);
      expect(find.text('Vestindo'), findsWidgets);
      expect(find.text('40'), findsOneWidget);

      await tapKey(tester, 'shop-take-off');
      expect(repo.calls, ['equip HAIR hair_tuft', 'equip HAIR null']);
      expect(auth.updated?.petLoadout, isEmpty);
      expect(find.text('40'), findsOneWidget);
    });

    testWidgets('erro do servidor aparece e nada muda', (tester) async {
      await open(tester);
      repo.failWith = DioException(
        requestOptions: RequestOptions(path: '/shop'),
        response: Response(
          requestOptions: RequestOptions(path: '/shop'),
          statusCode: 400,
          data: {'error': 'Moedas insuficientes.'},
        ),
        type: DioExceptionType.badResponse,
      );
      await tapKey(tester, 'shop-item-hair_bun');
      await tapKey(tester, 'shop-buy');
      await tapKey(tester, 'shop-confirm-buy');

      expect(find.text('Moedas insuficientes.'), findsOneWidget);
      expect(find.text('40'), findsOneWidget);
      expect(auth.updated, isNull);
    });

    testWidgets('troca de categoria mostra outros itens', (tester) async {
      await open(tester);
      await tapKey(tester, 'shop-slot-background');

      expect(find.text('Noite estrelada'), findsOneWidget);
      expect(find.text('Coque'), findsNothing);
    });
  });
}

class _FakeAuth extends AuthController {
  Profile? updated;

  @override
  AuthState build() => const AuthState.authenticated(
    AppUser(
      id: 'u1',
      email: 'a@b.com',
      profile: Profile(
        id: 'p1',
        name: 'Ana',
        petName: 'Mel',
        petSpecies: 'CAT',
        petDna: {'v': 1},
        coins: 40,
      ),
    ),
  );

  @override
  Future<void> updateProfile(Profile profile) async => updated = profile;
}

/// Imita o servidor: preços, saldo, itens comprados e roupa em uso.
class _FakeShopRepo extends ShopRepository {
  _FakeShopRepo({required int startingCoins})
      : _coins = startingCoins,
        super(Dio());

  static const _catalog = [
    ('hair_tuft', LoadoutSlot.hair, 'Topete', 15),
    ('hair_bangs', LoadoutSlot.hair, 'Franja', 20),
    ('hair_bun', LoadoutSlot.hair, 'Coque', 25),
    ('hair_pigtails', LoadoutSlot.hair, 'Maria-chiquinha', 30),
    ('outfit_cape', LoadoutSlot.outfit, 'Capa de herói', 40),
    ('skin_gold', LoadoutSlot.skin, 'Dourado', 60),
    ('bg_night', LoadoutSlot.background, 'Noite estrelada', 40),
  ];

  int _coins;
  final _owned = <String>{};
  var _loadout = PetLoadout.none;
  final calls = <String>[];
  Object? failWith;

  void own(String id) => _owned.add(id);

  ShopData _data() => ShopData(
    coins: _coins,
    loadout: _loadout,
    items: [
      for (final (id, slot, name, price) in _catalog)
        ShopItem(
          id: id,
          slot: slot,
          name: name,
          price: price,
          owned: _owned.contains(id),
          equipped: _loadout.idFor(slot) == id,
        ),
    ],
  );

  @override
  Future<ShopData> list() async => _data();

  @override
  Future<ShopData> buy(String itemId) async {
    final error = failWith;
    if (error != null) throw error;
    calls.add('buy $itemId');
    final price = _catalog.firstWhere((c) => c.$1 == itemId).$4;
    _coins -= price;
    _owned.add(itemId);
    return _data();
  }

  @override
  Future<ShopData> equip(LoadoutSlot slot, String? itemId) async {
    final error = failWith;
    if (error != null) throw error;
    calls.add('equip ${slot.api} $itemId');
    _loadout = _loadout.withSlot(slot, itemId);
    return _data();
  }
}
