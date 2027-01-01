# Estudo Artístico — Linguagem Visual de Horizon Chase 2 aplicada ao TRAMPO

> **Objetivo:** Definir uma gramática visual original e exclusiva para a **TRAMPO Texture Library**, inspirada nos princípios artísticos e técnicos observados nas referências públicas de *Horizon Chase 2* — **sem copiar, extrair ou redistribuir nenhum arquivo do jogo original**.

## 1. Referências Analisadas

| Referência | Escopo Observado | Status de Verificação |
|---|---|---|
| [rodorodo.com/work/hc2](https://rodorodo.com/work/hc2) | Direção técnica de shaders, *painted metal* automotivo, VFX com pinceladas e pipeline UE4 escalável até mobile (iPhone 6S) | Inspecionada pelo subagente browser |
| [dioramadigital.com/projects/horizon-chase-2](https://dioramadigital.com/projects/horizon-chase-2) | Edifícios estilizados, veículos retro-boxy, van comercial, carrinho de comida, torres metálicas, rochas e props agrícolas | Inspecionada pelo subagente browser (`visited_origins` verificado) |
| [marcsantana.com/projects/1xreZX](https://www.marcsantana.com/projects/1xreZX?album_id=10058546) | Módulos de pista (*Japan Modules*), variações de faixas, wireframe modular e breakdown **Base Color / Normal / RME** | Inspecionada pelo subagente browser (`visited_origins` e captura `final_step_27.png` verificados) |

## 2. Diagnóstico do Estado Atual do TRAMPO

Antes da criação da nova biblioteca, foram inspecionados os materiais atuais do projeto (`world/materials/textures/`, `art/materiais/pranchas/visao_geral_100.png`, `art/props/props_atlas.png` e as capturas `build/views/paulista_na_rua.png` e `build/views/viaduto_do_cha_na_rua.png`):

- **Ruído fotográfico excessivo:** o asfalto (`asfalto_real_2_urbano`), concreto (`con_estrutural_viaduto`) e pedra portuguesa (`cal_pedra_portuguesa_arcos`) são scans CC0 fotográficos com pedrinhas brancas, sujeira fina, riscos e manchas escuras que brigam com a estética anime/estilizada dos personagens e da paleta vibrante dos veículos.
- **Baixa coesão entre subsistemas:** prédios (`world/materials/facades/`), chão (`city_roads.gdshader`), props (`props_atlas.png`), feira (`world/feira/textures.gd`) e vegetação (`art/vegetacao/`) misturam técnicas distintas (scan fotográfico + gradiente airbrush + toon + painterly).
- **Peso elevado em disco e VRAM:** `world/materials/textures/` soma **96 MB** em 318 PNGs (muitos carregando mapas normal/ORM completos mesmo para superfícies que não exigem micro-relevo).
- **Leitura de contraste e sombra:** paredes de concreto de viaduto e calçadas cinzas ficam opacas e "sujas" sob o sol da manhã paulistano, em vez de valorizar planos limpos e cores quentes/frias equilibradas.

## 3. Pilares da Linguagem Visual (Horizon Chase 2 → TRAMPO)

### 3.1 Paleta e Estrutura de Valores
- **Luz solar de manhã paulistana:** sem pretos absolutos. Sombras recebem matiz frio-lavanda/azul-ardósia (`#2d364b` a `#424d66`); luzes recebem calor dourado-creme (`#fff2d6`).
- **Separação figura-fundo imediata:** pista em cinza-ardósia aveludado de baixo ruído para que **veículos vibrantes** (táxi amarelo marigold, carros metálicos azul-ciano, vans creme/dourado, motos vermelhas), **faixas viárias** e **pedestres anime** se destaquem instantaneamente em alta velocidade.
- **Saturação controlada:** arquitetura residencial/corporativa usa tons moderados e quentes/neutros (`creme`, `travertino`, `ocre suave`, `salmão`, `azul-ardósia`); toques vivos ficam concentrados em letreiros, toldos, ciclofaixa vermelha, vegetação esmeralda/oliva, cones/barricadas e embalagens.

### 3.2 Granulação, Pincelada e Simplificação de Detalhes
- **Aparência ilustrada e pintada à mão:** pinceladas largas e suaves (*gouache/acrílico digital*), sem micro-ruído fotográfico e sem pontilhismo aleatório.
- **Detalhamento seletivo:** juntas de tijolos, pedras portuguesas, tábuas de madeira e painéis de concreto usam formas mais **grossas e legíveis** (*chunky silhouettes*), suavizadas nas bordas para evitar *shimmering*/aliasing em telas mobile.
- **Desgaste simplificado:** em vez de rachaduras complexas, manchas de óleo ou ferrugem fotográfica, o desgaste aparece como **variações tonais amplas**, bordas levemente mais claras/escuras e trincas estilizadas raras e finas.
- **Variação cromática natural:** cada pedra, tijolo, tábua ou tufo de grama recebe um leve deslocamento de matiz/valor (±4–10%) para eliminar aparência chapada sem poluir a leitura.

### 3.3 Acabamento, Especularidade e Profundidade (Lição Direta de HC2)
Da captura `Japan - Modules` (Marc Santana) e das notas técnicas de Rodolfo Salazar:
- **Normal maps de baixa frequência:** normais calmos em azul-lavanda suave (`#8080ff` predominante), carregando apenas chanfros, juntas amplas e ondulações macro — quase **zero** ruído de alta frequência. Isso elimina cintilação (*specular aliasing*) em celular e mantém a estética ilustrada.
- **Roughness/RME limpo e contrastado:**
  - **Asfalto seco, concreto, reboco, pedra, tijolo, terra, grama, madeira rústica, pneus e tecidos:** **alta rugosidade** (`0.72–0.94`), metálico `0.0`.
  - **Asfalto molhado / chuva (`street_wet`):** redução seletiva de rugosidade em poças (`0.10–0.28`) com reflexo suave do céu.
  - **Pintura automotiva ("painted metal"):** gradiente especular largo e acetinado (`roughness 0.22–0.32`, `metallic 0.24–0.35`) com fresnel limpo em vez de espelhamento fotorrealista duro.
  - **Vidros urbanos e vitrines:** `roughness 0.10–0.18`, reflexo aproximado de céu + diagonal suave pintada (custo zero de *raytrace*/*reflection probe* pesado).
  - **Metais pintados e oxidados:** acetinado (`0.34–0.52`, `metallic 0.55–0.80`) nas partes limpas; pátina/oxidação estilizada mais fosca (`0.70–0.85`, `metallic 0.10–0.25`).
  - **Plásticos urbanos:** semi-acetinado limpo (`0.36–0.52`, `metallic 0.0`).
- **Profundidade sem exagero (AO sutil):** cavidades e juntas recebem oclusão ambiental moderada (`0.65–1.00`), reforçando a leitura tridimensional sob marquises, beirais, pedras e tábuas sem duplicar sombras direcionais da engine.

## 4. Tradução por Família de Materiais (São Paulo — TRAMPO)

| # | Categoria | Referência Visual HC2 → Identidade Paulista | Mapas Necessários | Resolução Mobile |
|---|---|---|---|---|
| 1 | **Asfalto** (novo, antigo, desgastado, molhado) | Superfícies de pista suaves (Substance Designer estilizado), baixa frequência | Albedo + Normal (suave) + Roughness/ORM | `1024px` (pista principal) |
| 2 | **Concreto, cimento e reboco** | Plintos limpos, estuque e painéis suaves sem manchas de mofo | Albedo + Normal (seletivo) + ORM (seletivo) | `512–1024px` |
| 3 | **Tijolos e blocos** | Alvenaria quente, blocos largos e juntas creme suaves | Albedo + Normal (suave) + ORM | `512px` |
| 4 | **Calçadas e pedras portuguesas** | Ondas da Paulista, arcos do Centro, placas SP e piso tátil amarelo | Albedo + Normal (suave) + ORM | `1024px` |
| 5 | **Fachadas comerciais e residenciais** | Módulos Paulista (vidro/alumínio), Centro (art déco/pastilha), Bixiga/Liberdade (sobrados), lojas/porta de aço | Albedo + Normal (suave) + ORM/Glass | `1024px` |
| 6 | **Vidros e janelas** | Vidro ciano-azul com reflexo diagonal estilizado, cortinas suaves | Albedo + Roughness (ou escalar) | `512px` |
| 7 | **Madeira** | Tábuas quentes com veios largos estilizados, caixotes de feira e casca de árvore | Albedo + Normal (suave) | `512px` |
| 8 | **Metais pintados e oxidados** | Torres/postes azul-acinzentados, ferro urbano, cúpula verde-cobre da Sé, ferrugem suave | Albedo + ORM (seletivo) + Normal (seletivo) | `512px` |
| 9 | **Pintura automotiva** | *Painted metal* acetinado: táxi marigold, metálico azul-ciano, vermelho delivery, branco van | Albedo (cor + micro-variação suave) + ORM (seletivo) | `512px` |
| 10 | **Pneus e borrachas** | Borracha fosca profunda azulada (não preto `#000`), banda estilizada | Albedo + Normal (banda) | `512px` |
| 11 | **Terra, grama e vegetação** | Grama vibrante com tufos pintados, terra roxa BR, copas frondosas | Albedo + Normal (opcional) | `512px` |
| 12 | **Plásticos** | Cones, barricadas, lixeiras reciclagem, ABS urbano fosco | Albedo (cor limpa + desgaste sutil) | `512px` |
| 13 | **Tecidos e roupas** | Toldos listrados, lonas de feira e caminhão, algodão/jeans urbano | Albedo + Normal (trama suave, seletivo) | `512px` |
| 14 | **Alimentos e embalagens** | Papelão kraft, caixas delivery, frutas vibrantes, vime de feira | Albedo + Normal (vime/papelão, seletivo) | `512px` |
| 15 | **Sinalização e mobiliário urbano** | Placas SP, ciclofaixa/zebra, meio-fio pintado, grade/bueiro | Albedo + Normal (bueiro/grade) + ORM (seletivo) | `512px` |

## 5. Regras de Ouro da Produção (Check de Qualidade)
1. **Sem fotografia crua** e **sem ruído de alta frequência**.
2. **Sem sombras direcionais assadas** (a engine e o clima dinâmico cuidam de sol/nuvens/chuva).
3. **Seamless verificado em grade 3×3** e com medição numérica de salto nas bordas.
4. **Mapas PBR seletivos:** não criar Normal/ORM redundante para superfícies lisas ou de baixo impacto; economiza VRAM em Android/iOS (`ETC2/ASTC`).
5. **Atlas e trim sheets compartilhados** para props urbanos e detalhes arquitetônicos, minimizando *draw calls* e trocas de estado no Godot 4.8 Mobile.
