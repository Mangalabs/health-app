"""Gera os assets dos mascotes a partir dos originais, sem redesenhar nada.

Cabecas: cada folha tem 10 expressoes. Cada uma e recortada e colocada numa
tela de tamanho unico, com a ponta do pescoco sempre no mesmo ponto, para
trocar de expressao sem a cabeca pular. Os pixels nao sao reamostrados nem
recoloridos, e a saida e WebP sem perdas.

Corpos: copiados byte a byte.

Uso (na raiz do health_flutter):
    python art/ferramentas/mascotes/fatiar_mascotes.py
"""
import shutil
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / 'art' / 'original' / 'mascotes'
OUT = ROOT / 'assets' / 'mascots'

SPECIES = ['gato', 'urso', 'raposa', 'coelho', 'cachorro']
OUTFITS = ['casual', 'exercicio', 'pijama']

# Ordem das expressoes nas duas folhas (linha de cima, depois a de baixo).
EXPRESSIONS = {
    'a': [
        'normal', 'feliz', 'triste', 'cansado', 'bravo',
        'furioso', 'surpreso', 'apaixonado', 'confuso', 'animado',
    ],
    'b': [
        'preocupado', 'envergonhado', 'risonho', 'chorando', 'desconfiado',
        'curioso', 'entediado', 'assustado', 'irritado', 'dormindo',
    ],
}


def split_heads(sheet):
    """Devolve, na ordem da folha, a mascara de pixels de cada uma das 10."""
    alpha = sheet[..., 3]
    labels, n = ndimage.label(alpha > 16, structure=np.ones((3, 3)))
    sizes = ndimage.sum(np.ones_like(alpha), labels, range(1, n + 1))
    ids = [i + 1 for i, s in enumerate(sizes) if s > 15000]
    if len(ids) != 10:
        raise SystemExit(f'esperava 10 cabecas, achei {len(ids)}')
    boxes = ndimage.find_objects(labels)
    ids.sort(key=lambda i: (
        boxes[i - 1][0].start + boxes[i - 1][0].stop > alpha.shape[0],
        boxes[i - 1][1].start,
    ))
    # Todo pixel visivel (bigodes, lagrimas, franja do contorno) vai para a
    # cabeca mais proxima. Longe do desenho so ha ruido com alpha 1 ou 2 (menos
    # de 1% de opacidade), que so aumentaria a tela.
    core = np.where(np.isin(labels, ids), labels, 0)
    near = ndimage.distance_transform_edt(
        core == 0, return_distances=False, return_indices=True,
    )
    owner = core[near[0], near[1]]
    drawn = ndimage.distance_transform_edt(alpha <= 16) <= 10
    return [(owner == i) & (alpha > 0) & drawn for i in ids]


def neck_tip(sheet, mask):
    ys, xs = np.where(mask & (sheet[..., 3] > 128))
    low = ys.max()
    return float(np.median(xs[ys >= low - 4])), int(low)


def main():
    heads = []
    for species in SPECIES:
        for sheet_id, names in EXPRESSIONS.items():
            path = SRC / f'cabecas-{species}-{sheet_id}.webp'
            sheet = np.array(Image.open(path).convert('RGBA'))
            for index, mask in enumerate(split_heads(sheet)):
                x, y = neck_tip(sheet, mask)
                heads.append((species, names[index], index % 5, sheet, mask, x, y))

    # As folhas seguem uma grade: o centro de cada coluna e a mediana das
    # pontas, assim cabecas inclinadas continuam inclinadas sobre o pescoco.
    columns = [
        round(float(np.median([h[5] for h in heads if h[2] == c])))
        for c in range(5)
    ]

    boxes = []
    for species, name, column, sheet, mask, _, tip_y in heads:
        ys, xs = np.where(mask)
        boxes.append((
            columns[column] - xs.min(), xs.max() + 1 - columns[column],
            tip_y - ys.min(), ys.max() + 1 - tip_y,
        ))
    half = int(max(max(b[0], b[1]) for b in boxes)) + 2
    above = int(max(b[2] for b in boxes)) + 2
    below = int(max(b[3] for b in boxes)) + 2
    width, height = half * 2, above + below

    for species, name, column, sheet, mask, _, tip_y in heads:
        ys, xs = np.where(mask)
        canvas = np.zeros((height, width, 4), dtype=np.uint8)
        dx = half - columns[column]
        dy = above - tip_y
        canvas[ys + dy, xs + dx] = sheet[ys, xs]
        if not np.array_equal(canvas[ys + dy, xs + dx], sheet[ys, xs]):
            raise SystemExit(f'pixels alterados em {species}/{name}')
        folder = OUT / species / 'expressions'
        folder.mkdir(parents=True, exist_ok=True)
        file = folder / f'{name}.webp'
        Image.fromarray(canvas).save(file, lossless=True, exact=True, method=6)
        saved = np.array(Image.open(file).convert('RGBA'))
        if not np.array_equal(saved, canvas):
            raise SystemExit(f'WebP com perda em {file}')

    for species in SPECIES:
        folder = OUT / species / 'bodies'
        folder.mkdir(parents=True, exist_ok=True)
        for outfit in OUTFITS:
            shutil.copyfile(
                SRC / f'corpo-{outfit}-{species}.webp', folder / f'{outfit}.webp',
            )

    print(f'{len(heads)} cabecas em {width}x{height}, ponta do pescoco em '
          f'({half}, {above}); colunas {columns}')


if __name__ == '__main__':
    main()
