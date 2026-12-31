# Hyundai Creta viatura: relatório do modelo (30/12/2026)

## Dimensões (medidas no modelo, pelo `creta.py`)

| Medida | Oficial | Modelo |
| --- | --- | --- |
| Comprimento (m) | 4,330 | 4,330 |
| Largura sem retrovisores (m) | 1,790 | 1,790 |
| Altura sem barras (m) | 1,620 | 1,620 |
| Altura com barras (m) | 1,635 | 1,635 |
| Entre-eixos (m) | 2,610 | 2,610 |
| Bitola dianteira (m) | 1,560 | 1,560 |
| Bitola traseira (m) | 1,564 | 1,564 |
| Altura livre do solo (m) | 0,190 | 0,190 |
| Diâmetro do pneu (m) | 0,6898 | 0,690 |
| Largura do pneu (m) | 0,215 | 0,215 |
| Ângulo de entrada (°) | 19,9 (mínimo) | 20,141 |
| Ângulo de saída (°) | 30,3 (mínimo) | 30,798 |

O manual (p. 2-14) dá comprimento 4.333 mm; a ficha técnica e o catálogo dão 4.330 mm. Usei 4.330, como na especificação.

## Medidas estimadas (não são oficiais)

- Balanços: dianteiro 0.876 m, traseiro 0.844 m (proporção medida na vista lateral do catálogo).
- A vista lateral do catálogo tem o entre-eixos cerca de 3% maior que o oficial; foi corrigida por trechos.
- Largura ao longo do comprimento (vista de cima): não há vista superior oficial.
- Curvatura das seções, do capô, do teto e das pontas.
- Largura com retrovisores: 2.05 m.
- Desenho do aro: cinco raios duplos, da folha de referência; o catálogo mostra o aro 18" de outra configuração.
- Alturas na vista frontal e traseira (as imagens não são ortográficas puras).
- Posição e tamanho do giroflex, da pintura e das letras.
- Interior simplificado.

## Níveis de detalhe (triângulos)

| Nível | Meta | Modelo | Distância no jogo |
| --- | --- | --- | --- |
| LOD0 | 20.000 | 19900 | até 35 m |
| LOD1 | 8.000 | 6786 | 35 a 80 m |
| LOD2 | 2.000 | 1506 | acima de 80 m |

## Sobreposição com o catálogo

Interseção/união das silhuetas (1,0 = idênticas): lateral 0.956, frontal 0.873, traseira 0.925.
Imagens em `build/creta/render/` (vermelho: só na referência; azul: só no modelo).

## O que ficou diferente da especificação

- Sem logotipo nem nomes da Hyundai no modelo (marca registrada).
- Sem normal maps: a pintura é um atlas de 2048 px desenhado pelo `creta.py` e projetado na carroceria.
- Capô, portas, porta-malas e para-choques são peças separadas, sem dobradiças nem parte interna.
- Não houve fotografias da viatura além da folha de referência.
- Desempenho não medido no Android; iOS não testado.

## Método (30/12/2026)

Seguiu as skills `vehicle-artist` (arjun988/blender-skills) e `blender-hardsurface-modeling` (EL4CTEO/blender-skills): proporções travadas antes do detalhe, carroceria feita de uma malha-guia grosseira com subdivisão e arestas vincadas, peças assentadas na superfície pronta. A conferência `qa_check.py` (blender-asset-qa) ainda aponta faces coplanares sobrepostas na carroceria e nos faróis e algumas arestas com orientação invertida nas peças dos para-choques.

## Arquivos

- `tools/creta/creta.py`, `render.py`, `creta_police.blend`
- `art/police/creta_police.glb`, `_lod1.glb`, `_lod2.glb`, `creta_police.tscn` (com colisão), `creta_atlas.png`
- `world/police.gd`: níveis de detalhe, rodas e giroflex no jogo
