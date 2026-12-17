# Arte do pet

## Mascotes definitivos (no app desde 2026-12-11)

Gato, urso, raposa, coelho e cachorro, **aprovados pela usuária: não redesenhar, recolorir nem
gerar versões novas**. São eles que o app mostra.

- **Originais intocados:** `original/mascotes/` (`cabecas-<especie>-a|b.webp`, 10 expressões cada;
  `corpo-casual|exercicio|pijama-<especie>.webp`, 1500×2000).
- **Cadeia:** `python art/ferramentas/mascotes/fatiar_mascotes.py` recorta as 100 cabeças (tela
  única de 440×492, ponta do pescoço em 220,480; WebP sem perdas, conferido pixel a pixel) e copia
  os corpos byte a byte para `../assets/mascots/<especie>/{expressions,bodies}/`.
- **Composição** (`lib/features/pet/mascot/`): a cabeça fica atrás do corpo, ampliada 1,955× só na
  exibição (era 2,3× até 2026-12-11; a usuária achou os mascotes cabeçudos, então não mudar). A
  ponta do pescoço encaixa em x=750 e numa altura que depende da gola: y=920 na redonda (dia a dia
  e exercícios) e y=965 no V do pijama. As mesmas medidas valem para as cinco espécies.
- **Roupas:** dia a dia (jardineira, a padrão), exercícios e pijama. Nada troca sozinho: a folha
  "Testar roupas e expressões" na tela do Pet é só prévia. As regras de quando usar cada roupa e
  expressão ainda serão definidas com a usuária.
- **Nomes das expressões** são a leitura das folhas; no gato, `surpreso`, `preocupado` e `curioso`
  são quase iguais. `dormindo` é o rosto sereno de olhos fechados.
- **Defeito no original:** o corpo da raposa tem um pequeno dente no lado esquerdo do V da gola.
- **Capturas no emulador:** `capturas/mascotes-no-app/`.

## Cenários (atrás do mascote)

- **Dia ensolarado** (`../assets/scenes/dia_ensolarado.webp`, 2000×1125): imagem entregue e
  aprovada pela usuária, copiada byte a byte. **Não editar, filtrar nem redesenhar.** A primeira
  versão, em pé, está em `original/cenarios/` e não vai no app.
- É o cenário padrão na tela do Pet e na tela de dar nome. Não há clima, regra de troca nem
  escolha manual. Os próximos (chuva, noite, dia claro e nublado) entram em `PetScene`
  (`lib/features/pet/scene/pet_scene.dart`), que também guarda a altura do chão de cada imagem.
- A moldura é deitada, 16:10 (a imagem é 16:9): sobra um corte pequeno nas laterais. A usuária
  pediu o modo paisagem em 2026-12-15.
- **Capturas no emulador:** `capturas/cenario-dia-ensolarado/`.

## Clima

- Cenários em `assets/scenes/` (cópias sem edição das imagens aprovadas); quem escolhe é `lib/features/weather/pet_context.dart`.
- **Capturas no emulador:** `capturas/clima/`.
