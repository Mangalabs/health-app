# Healthy

App de autocuidado feito em Flutter: você registra os hábitos do dia e um mascote acompanha a sua
jornada. O app valoriza a constância, sem culpa: meta não cumprida não vira mascote triste.

![Os cinco mascotes nas três roupas](art/capturas/mascotes-no-app/tres-roupas.png)

## O que o app faz

- **Meta do dia** com XP, nível, sequência e dia de descanso.
- **Acompanhamentos opcionais:** água, exercício, refeições (sem contar calorias), remédios, peso
  e jejum intermitente.
- **Jejum:** planos de 12:12 a OMAD e um livre, cronômetro, lançamento retroativo, XP e moedas por
  cumprir o plano e perda de XP depois de 24 h.
- **Estatísticas** e perfil, com ajustes e metas.
- **Lembretes locais**, gerados no próprio aparelho.
- **Mascote:** gato, urso, raposa, coelho ou cachorro, com 20 expressões e três roupas (dia a dia,
  exercícios e pijama).

A roupa e a expressão ainda não mudam sozinhas conforme a rotina. Na aba **Pet** há um modo de
prévia para experimentar.

## Como rodar

Você precisa de:

- Flutter 3.47 (Dart 3.13 ou mais novo).
- A API do [healthy-backend](https://github.com/Mangalabs/healthy-backend) na porta 3000, na branch
  `feat/pet-flutter-backend`, que tem os endpoints usados pelo app.

```bash
flutter pub get
flutter run
```

No emulador Android o app usa `http://10.0.2.2:3000/api/v1`; nas demais plataformas,
`http://localhost:3000/api/v1`. Para apontar para outro servidor:

```bash
flutter run --dart-define=API_URL=https://seu-servidor/api/v1
```

Builds de release precisam de HTTPS; HTTP só funciona em debug.

O app é testado no emulador Android. A versão iOS ainda não foi compilada.

## Testes

```bash
flutter analyze
flutter test
```

## Organização

| Pasta | O que tem |
|---|---|
| `lib/core` | API, rotas, tema e modelos |
| `lib/features` | Uma pasta por área do app |
| `lib/features/pet/mascot` | Composição do mascote (cabeça e corpo) |
| `assets/mascots` | Imagens usadas pelo app |
| `art` | Ilustrações originais e o script que gera as imagens ([detalhes](art/LEIA-ME.md)) |

O contrato da API está em
[FLUTTER_MIGRATION.md](https://github.com/Mangalabs/healthy-backend/blob/feat/pet-flutter-backend/docs/FLUTTER_MIGRATION.md).

## Versão anterior

O app em React Native/Expo está na branch
[`legado/react-native`](https://github.com/Mangalabs/health-app/tree/legado/react-native).
