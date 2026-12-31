# Assets de Terceiros — TRAMPO

Este documento registra a origem, autoria, licença, data de obtenção, modificações e
exigências de atribuição de modelos 3D e dados externos avaliados ou integrados ao mapa
do **TRAMPO** (Godot 4.8, Forward Mobile, área jogável de 2 km²).

> [!IMPORTANT]
> Todos os arquivos brutos baixados para avaliação/conversão ficam em `build/landmarks_raw/`
> (diretório ignorado pelo Godot via `.gdignore` e excluído de builds Android/iOS via
> `exclude_filter` em `export_presets.cfg`). Nenhum modelo bruto ou textura fotográfica
> de terceiros é redistribuído de forma avulsa.

---

## 1. Pontos Turísticos Integrados ao Mapa

### Edifício Altino Arantes (Farol Santander / Banespa) — **INTEGRADO (Adaptado)**
- **Nome original:** Edifício Altino Arantes
- **Autor:** FefeTroncoso
- **Plataforma:** Trimble 3D Warehouse
- **URL original:** https://3dwarehouse.sketchup.com/model/130d3c81f41267bf2e9bd51ad036bd26/Edif%C3%ADcio-Altino-Arantes
- **Alternativa avaliada (descartada):** https://3dwarehouse.sketchup.com/model/da666b1f-f365-435e-81aa-97f3dba98997/Edif%C3%ADcio-Altino-Arantes (Alexandre Pereira / Di Lotti — 2.464 triângulos, menor detalhe arquitetônico de janelas/pilastras).
- **Licença:** Trimble 3D Warehouse General Model License (GML) / Termos de Uso. Permite uso comercial em **obra combinada compilada** (jogo empacotado) e **obras derivadas** com modificações substanciais; proíbe redistribuição avulsa/extraível dos arquivos originais.
- **Data de obtenção:** 2026-12-30
- **Polígonos originais → preparados:** 12.683 triângulos brutos (com plano de terreno) → 12.428 triângulos (LOD0), 7.008 (LOD1), 6.923 (LOD2).
- **Modificações substanciais realizadas (`tools/asset_pipeline/prepare_farol_santander.py`):**
  - Remoção do plano de terreno (`Geom3D.008`) e materiais/texturas fotográficas do SketchUp/Google Earth.
  - Desvinculação de nós pais glTF, aplicação de transformações, soldagem de vértices duplicados e recálculo de normais.
  - Normalização de escala em metros para o lote `44 × 48 m` (malha `33,36 × 34,67 × 132,00 m`) com origem na base central.
  - Remapeamento completo de materiais para a biblioteca/shader próprio do TRAMPO (`world/materials/city_buildings.gdshader`): camada Art Deco `Fronts.DECO` (3.663 faces), pedra `Fronts.PEDRA`, laje `Fronts.LAJE`, vidro reflexivo `Fronts.VIDRO_LISO` (reativo ao clima `street_wet`) e metal liso `Fronts.LISO`.
- **Exigência de atribuição:** Recomendado creditar o autor (`FefeTroncoso`, via 3D Warehouse) na tela/documentação de créditos.
- **Caminhos no projeto:**
  - `res://assets/environment/landmarks/farol_santander/farol_santander.glb`
  - `res://assets/environment/landmarks/farol_santander/farol_santander.tscn`
  - `res://art/marcos/altino.json` (versão assada nos setores por `tools/roads.gd`; backup anterior em `build/landmarks_raw/altino_original.json`)

---

### Catedral da Sé — **MODELO PRÓPRIO TRAMPO (Atualizado)**
- **Referência externa solicitada:** Sketchfab `catedral-da-se-de-sao-paulo`
  - **Autor:** JackeHelen
  - **URL:** https://sketchfab.com/3d-models/catedral-da-se-de-sao-paulo-a2e7c359bdbf4a4682dd165a2397fb36
  - **Licença informada:** CC BY 4.0 (permite uso comercial e modificações mediante atribuição).
  - **Status de download:** **Não baixado automaticamente** porque o endpoint `/download` da API do Sketchfab exige autenticação OAuth (não contornamos login). ~19.099 triângulos.
- **Modelo utilizado no jogo:** Geometria original procedural do próprio TRAMPO (`art/marcos/se.json`, 3.092 triângulos LOD0, 1.647 LOD1, 692 LOD2), já com duas torres e pináculos, rosácea, cúpula verde-cobre com lanternim e cruzes, arcobotantes e escadaria.
- **Modificações realizadas (`tools/asset_pipeline/export_existing_marcos.py`):**
  - Exportação padronizada para glTF 2.0 (`.glb`) com 3 níveis de LOD e cena independente `.tscn`.
  - Upgrade das camadas de material para `Fronts.PEDRA`, `Fronts.VIDRO_LISO` e `Fronts.LISO` (usando `cor.png`/`relevo.png`, crevice AO e resposta climática do TRAMPO).
- **Pendência opcional:** Caso deseje substituir pelo modelo de JackeHelen, faça login no Sketchfab, baixe o `.glb` manualmente em `build/landmarks_raw/` e adapte via `tools/asset_pipeline/` mantendo a atribuição CC BY 4.0 obrigatória.
- **Caminhos no projeto:**
  - `res://assets/environment/landmarks/cathedral_se/cathedral_se.glb`
  - `res://assets/environment/landmarks/cathedral_se/cathedral_se.tscn`
  - `res://art/marcos/se.json`

---

### MASP (Museu de Arte de São Paulo) — **MODELO PRÓPRIO TRAMPO (Atualizado)**
- **Alternativas avaliadas e descartadas (Trimble 3D Warehouse):**
  - Opção 1 (`Loyal`): https://3dwarehouse.sketchup.com/model/9c7a57b70139ed4a171e56b42bfa6225/Museu-de-Arte-de-S%C3%A3o-Paulo-MASP — 914 triângulos, 70 texturas fotográficas pequenas do Google Earth + terreno embutido.
  - Opção 2 (`World Art Decó Blog`): https://3dwarehouse.sketchup.com/model/b34f56a14643f807ad779cca09d39ffc/MASP — 298 triângulos (bloco simples + terreno gigante).
- **Motivo da escolha:** O modelo original do TRAMPO (`art/marcos/masp.json`, 2.698 triângulos) preserva com muito mais fidelidade e clareza anime-3D os 4 pórticos vermelhos, sapatas, claraboias, mezanino e pele de vidro suspensa, integrando-se diretamente ao vão livre transitável (`OPEN_SITES`).
- **Caminhos no projeto:**
  - `res://assets/environment/landmarks/masp/masp.glb` (2.698 / 1.482 / 537 tris)
  - `res://assets/environment/landmarks/masp/masp.tscn`
  - `res://art/marcos/masp.json`

---

### Edifício Copan — **MODELO PRÓPRIO TRAMPO (Atualizado)**
- **Alternativas avaliadas e descartadas (Trimble 3D Warehouse):**
  - Opção 1 (`Guilherme`): https://3dwarehouse.sketchup.com/model/4854d3a317a262588920b718f5843db/Copan — 2.247 triângulos (parede lisa extrudada dependente de fotos de 2008).
  - Opção 2 (`Henrike`): https://3dwarehouse.sketchup.com/model/d06b1143f0ee3c19878f0953e612d32b/Edif%C3%ADcio-Copan — 2.365 triângulos (parede lisa extrudada dependente de fotos de 2007).
- **Motivo da escolha:** O modelo original do TRAMPO (`art/marcos/copan.json`, 8.421 triângulos) possui brises horizontais curvos modelados em 3D real, faixas contínuas de vidro e marquise térrea "COPAN".
- **Caminhos no projeto:**
  - `res://assets/environment/landmarks/copan/copan.glb` (8.421 / 4.631 / 2.097 tris)
  - `res://assets/environment/landmarks/copan/copan.tscn`
  - `res://art/marcos/copan.json`

---

### Shopping Light (Edifício Alexandre Mackenzie) — **MODELO PRÓPRIO TRAMPO (Novo)**
- **Referência avaliada e descartada (Trimble 3D Warehouse):**
  - `Panais B.`: https://3dwarehouse.sketchup.com/model/6d7f21d8306406c715c3202c4379fe3b/Shopping-Light — apenas 76 triângulos (caixa lisa com 8 fotos de baixa resolução do Street View de 2009).
- **Modelo utilizado no jogo:** Construído do zero em Blender Python (`tools/asset_pipeline/build_shopping_light.py`), com licença própria do projeto (sem restrições de terceiros). Arquitetura eclética/Beaux-Arts (1929): cantos chanfrados voltados para o Viaduto do Chá e Praça Ramos de Azevedo, embasamento em pedra escura, galeria térrea de vitrines reflexivas (`VIDRO_LISO`), 5 pavimentos superiores com pilastras clássicas, cornijas, balcões, marquise bronze/burgundy/dourada, torres de canto verde-cobre e claraboia central envidraçada.
- **Lot coordinates:** centro `(-359, 27)`, lote `23 × 32 m` (malha `22,0 × 30,5 × 28,8 m`), face norte voltada para o Viaduto do Chá, Praça Ramos de Azevedo e Theatro Municipal.
- **Caminhos no projeto:**
  - `res://assets/environment/landmarks/shopping_light/shopping_light.glb` (6.374 / 1.574 / 574 tris)
  - `res://assets/environment/landmarks/shopping_light/shopping_light.tscn`
  - `res://art/marcos/shopping_light.json`

---

## 2. Dados Geográficos já utilizados no Projeto
- **Malha viária (`world/roads/atlas.gd`):** © OpenStreetMap contributors, **ODbL 1.0** (`openstreetmap.org/copyright`).
- **Altimetria (`world/roads/dem.gd`):** Open-Meteo Elevation API (**Copernicus DEM GLO-90**).

## 3. Texto Sugerido para Créditos no Jogo
> Dados de ruas © OpenStreetMap contributors (ODbL 1.0). Altimetria: Copernicus DEM GLO-90 (Open-Meteo).
> Geometria base do Edifício Altino Arantes (Farol Santander) adaptada e estilizada a partir de modelo de FefeTroncoso (Trimble 3D Warehouse, General Model License).
