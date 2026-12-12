import '../pet_dna.dart';
import '../pet_look.dart';

/// Os cinco mascotes ilustrados. Cada um é montado com duas imagens
/// independentes: a cabeça (que muda com a expressão) e o corpo vestido.
///
/// Os arquivos vêm de `art/original/mascotes/`, sem redesenho; quem os gera é
/// `art/ferramentas/mascotes/fatiar_mascotes.py`.
enum Mascot {
  cat(PetSpecies.cat, 'gato'),
  bear(PetSpecies.bear, 'urso'),
  fox(PetSpecies.fox, 'raposa'),
  rabbit(PetSpecies.rabbit, 'coelho'),
  dog(PetSpecies.dog, 'cachorro');

  const Mascot(this.species, this.folder);

  final PetSpecies species;
  final String folder;

  /// Nulo para as espécies sem ilustração, que seguem no desenho por código.
  static Mascot? of(PetSpecies species) {
    for (final mascot in Mascot.values) {
      if (mascot.species == species) return mascot;
    }
    return null;
  }

  String headAsset(MascotExpression expression) =>
      'assets/mascots/$folder/expressions/${expression.file}.webp';

  String bodyAsset(MascotOutfit outfit) =>
      'assets/mascots/$folder/bodies/${outfit.file}.webp';
}

/// As três roupas oficiais; cada espécie tem um corpo desenhado para cada uma.
enum MascotOutfit {
  /// Jardineira: a aparência de sempre, na rotina.
  casual('casual', 'Dia a dia'),
  exercise('exercicio', 'Exercícios'),
  pajamas('pijama', 'Pijama');

  const MascotOutfit(this.file, this.label);

  /// Nome do arquivo do corpo (sem extensão).
  final String file;
  final String label;
}

/// Expressões que as cinco espécies têm, na ordem das folhas originais.
enum MascotExpression {
  normal('Normal'),
  happy('Feliz'),
  sad('Triste'),
  tired('Cansado'),
  angry('Bravo'),
  furious('Furioso'),
  surprised('Surpreso'),
  inLove('Apaixonado'),
  confused('Confuso'),
  excited('Animado'),
  worried('Preocupado'),
  shy('Envergonhado'),
  laughing('Risonho'),
  crying('Chorando'),
  suspicious('Desconfiado'),
  curious('Curioso'),
  bored('Entediado'),
  scared('Assustado'),
  annoyed('Irritado'),
  sleeping('Dormindo');

  const MascotExpression(this.label);
  final String label;

  /// Nome do arquivo da cabeça (sem extensão).
  String get file => label.toLowerCase();
}

/// Rosto que acompanha o humor calculado pelo app.
///
/// Dias sem registro e metas não cumpridas deixam o humor triste, cansado ou
/// doente; o rosto não acompanha: o mascote segue com a cara de sempre, para
/// ser companhia e nunca cobrança.
MascotExpression mascotExpressionFor(PetMood mood) => switch (mood) {
  PetMood.proud => MascotExpression.happy,
  PetMood.happy || PetMood.dazzled => MascotExpression.excited,
  PetMood.sleepy => MascotExpression.sleeping,
  PetMood.calm ||
  PetMood.sad ||
  PetMood.tired ||
  PetMood.sick => MascotExpression.normal,
};
