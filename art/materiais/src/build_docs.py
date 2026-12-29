#!/usr/bin/env python3
"""Gera documentação completa de licenciamento, QA e avaliação das bibliotecas (CATALOGO_LICENCAS.md)."""
import json
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
ART_DIR = REPO / "art" / "materiais"
DATA = json.loads((ART_DIR / "catalogo_licencas.json").read_text(encoding="utf-8"))

CAT_LABELS = {
    "fachadas_antigas": "Fachadas de prédios antigos",
    "fachadas_modernas": "Fachadas de prédios modernos",
    "fachadas_comerciais": "Fachadas comerciais",
    "asfalto": "Asfalto",
    "calcadas": "Calçadas",
    "concreto": "Concreto",
    "tijolos": "Tijolos",
    "vidros": "Vidros",
    "metais": "Metais",
    "grama": "Grama",
    "troncos": "Troncos de árvores",
    "folhagens": "Folhagens",
    "terra": "Terra",
    "pedras_paralelepipedos": "Pedras e paralelepípedos",
}

PH_MODELS = [
    ("jacaranda_tree", "312.356", "24,2 × 18,0 × 19,8 m", "Árvore icônica de SP; **exige** baking/cartões de folhagem e LOD (< 2.500 tris) para mobile."),
    ("concrete_road_barrier", "80.776", "1,55 × 0,64 × 0,84 m", "Barreira urbana; **exige** decimação/retopologia (< 300 tris) antes do uso em jogo."),
    ("concrete_road_barrier_02", "42.578", "1,57 × 0,44 × 1,11 m", "Barreira variante; simplificável para ~200 tris."),
    ("fire_hydrant", "86.316", "0,87 × 0,32 × 0,80 m", "Hidrante; alta malha original, recomendado re-bake em ~400 tris."),
    ("metal_trash_can", "13.960", "1,85 × 0,56 × 0,91 m", "Lixeira urbana; ótima referência para simplificar em ~350–600 tris."),
    ("modular_street_seating", "25.156", "4,34 × 0,77 × 0,95 m", "Banco de praça; modular, viável após decimação para ~500 tris."),
    ("modular_chainlink_fence", "89.232", "8,12 × 2,15 × 2,52 m", "Alambrado; substituir malha por plano alpha-cutout (~20 tris) no mobile."),
    ("CoffeeCart_01", "27.659", "2,17 × 1,07 × 1,72 m", "Carrinho ambulante; bom para referência de prop destrutível (< 800 tris)."),
    ("WetFloorSign_01", "228", "0,30 × 0,36 × 0,63 m", "**Pronto para mobile** (228 tris)."),
    ("ceramic_pot", "3.592", "0,66 × 0,50 × 0,37 m", "Vaso ornamental; LOD rápido em ~250–400 tris."),
    ("shrub_02", "52.317", "5,34 × 2,06 × 2,07 m", "Arbusto; usar como fonte de bake para cartões alpha-cutout."),
    ("fern_02", "6.232", "1,97 × 1,72 × 0,43 m", "Samambaia; simplificável para ~150 tris em canteiros do Trianon."),
]

def main():
    mats = DATA["materiais"]
    by_src = Counter(m["biblioteca"] for m in mats)
    by_cat = Counter(m["categoria"] for m in mats)
    total_kb = sum(m["qa"]["disk_kb"] for m in mats)

    lines = [
        "# TRAMPO — Catálogo de Texturas, Materiais PBR e Licenças",
        "",
        f"**Direção artística:** Stylized Urban Realism (ref. *Ananta* + *Crazy Taxi World Tour*)  ",
        f"**Plataformas:** Android e iOS (Godot 4.8 Mobile, ETC2/ASTC + mipmaps)  ",
        f"**Total de materiais:** {len(mats)} (100% CC0 1.0 Universal, uso comercial permitido, sem atribuição obrigatória)  ",
        f"**Resolução utilizada (mobile):** {DATA['resolucao_mobile']} PNG (lossless, normal OpenGL +Y, ORM `R=AO / G=Roughness / B=Metallic`)  ",
        f"**Tamanho em disco (fontes PNG 512 px):** {total_kb/1024:.1f} MB ({total_kb/len(mats):.0f} KB/material em média)",
        "",
        "> **Nota:** o texto da solicitação original terminou em `- Molduras` dentro da Atividade 03. Os materiais históricos foram entregues integralmente com suporte a molduras, estuque, mármore, granito, pedra natural, tijolos aparentes e rebocos envelhecidos para todos os marcos listados.",
        "",
        "## 1. Avaliação das Bibliotecas Pesquisadas (Atividade 01)",
        "",
        "| Biblioteca | URL | Status de acesso | Licença | Uso comercial | Atribuição | Papel no TRAMPO |",
        "|---|---|---|---|---|---|---|",
        f"| **ambientCG** | https://ambientcg.com/ | HTTP 200 (API v2 oficial) | CC0 1.0 | Sim | Não | **Fonte principal** ({by_src['ambientCG']} materiais + atlas de folhagens alpha-cutout) |",
        f"| **Poly Haven** | https://polyhaven.com/textures | HTTP 200 (API oficial) | CC0 1.0 | Sim | Não | **Fonte natural/urbana** ({by_src['Poly Haven']} materiais + avaliação de modelos 3D) |",
        "| **TextureCan** | https://www.texturecan.com/ | HTTP 200 | CC0 1.0 | Sim | Não | Complementar para fachadas, janelas e telhas (verificada manualmente) |",
        "| **Share Textures** | https://www.sharetextures.com/ | HTTP 200 | CC0 customizado | Sim | Não | Complementar — **proíbe scraping automatizado e redistribuição de pacotes**; nenhum arquivo raspado |",
        "| **CGBookcase** | https://www.cgbookcase.com/textures | HTTP 308 → `/textures` | CC0 1.0 | Sim | Não | Complementar para paredes antigas, concreto desgastado e madeira |",
        "| **3D Textures** | https://3dtextures.me/ | HTTP 200 | CC0 1.0 | Sim | Não | Complementar para superfícies estilizadas e procedurais repetíveis |",
        "| **Kenney** | https://kenney.nl/assets | HTTP **403** (restrição de acesso automatizado) | CC0 1.0 | Sim | Não | Não acessado via script (sem contorno). Estética low-poly requer adaptação para não destoar |",
        "| **OpenGameArt** | https://opengameart.org/ | HTTP 200 | Mista (CC0 / CC-BY / CC-BY-SA / GPL) | Depende do item | Depende | Reserva para itens pontuais; exige conferência individual (evitar copyleft GPL/SA em builds comerciais fechados) |",
        "",
        "### Modelos 3D avaliados em Poly Haven (CC0)",
        "",
        "| Modelo | Triângulos (original) | Dimensões aprox. | Avaliação para mobile (Android/iOS) |",
        "|---|---:|---|---|",
    ]
    for name, polys, dims, note in PH_MODELS:
        lines.append(f"| [`{name}`](https://polyhaven.com/a/{name}) | {polys} | {dims} | {note} |")

    lines += [
        "",
        "## 2. Distribuição da Biblioteca (Atividade 02)",
        "",
        "| Categoria | Pasta | Quantidade |",
        "|---|---|---:|",
    ]
    for cat, label in CAT_LABELS.items():
        lines.append(f"| {label} | `{cat}` | {by_cat[cat]} |")
    lines.append(f"| **Total** | | **{len(mats)}** |")

    lines += [
        "",
        "## 3. Arquitetura Histórica — Centro de São Paulo (Atividade 03)",
        "",
        "| Referência arquitetônica | Materiais recomendados da biblioteca |",
        "|---|---|",
        "| Edifício Martinelli | `ant_reboco_rosa_martinelli`, `ant_moldura_estuque_ornamento`, `ant_marmore_bege_base`, `met_bronze_dourado` |",
        "| Edifício Altino Arantes | `ant_granito_se_altino`, `ant_pedra_natural_travertino`, `ant_marmore_bege_base` |",
        "| Theatro Municipal | `ant_reboco_creme`, `ant_marmore_claro_moldura`, `ant_moldura_estuque_ornamento`, `met_bronze_dourado`, `met_ferro_preto_fosco` |",
        "| Mosteiro de São Bento | `ant_reboco_bege`, `ant_reboco_branco_patio`, `tij_bege_historico`, `ped_calcada_historica` |",
        "| Catedral da Sé | `ant_granito_se_altino`, `ant_marmore_claro_moldura`, `met_bronze_dourado`, `ped_granito_polido_praca`, `tro_palmeira_imperial` |",
        "| Pátio do Colégio | `ant_reboco_branco_patio`, `ant_reboco_creme`, `ped_paralelepipedo_largo`, `tro_palmeira_imperial` |",
        "| Mercado Municipal | `tij_vermelho_mercadao`, `ant_reboco_amarelado`, `ant_tijolo_reboco_parcial`, `com_chapa_ondulada_azul` |",
        "| Galeria do Rock | `mod_painel_concreto`, `com_pastilha_ceramica_02`, `com_reboco_azul_loja`, `vid_vitrine_comercial` |",
        "| Rua Boa Vista | `ant_reboco_bege`, `ant_reboco_amarelado`, `ant_moldura_estuque_ornamento`, `asf_remendado_aspero` |",
        "| Rua Líbero Badaró | `ant_reboco_cinza`, `ant_moldura_estuque_ornamento`, `ant_pedra_natural_travertino`, `cal_pedra_pequena_cinza` |",
        "",
        "## 4. Pipeline Técnico & Estratégia de Reutilização",
        "",
        "- **Sem texturas únicas por prédio:** os 100 `.tres` usam `MaterialLibrary.make_variant(id, tint, uv_scale)` no Godot, permitindo centenas de combinações de cor e escala UV compartilhando exatamente as mesmas texturas na VRAM.",
        "- **Vidros mobile-safe (GDD 6.2):** os 5 materiais em `vidros/` usam superfícies opacas com `clearcoat` e rugosidade baixa + reflexo do céu/ambiente, evitando overdraw caro de transparência em centenas de janelas.",
        "- **Folhagens alpha-cutout:** os 5 atlas em `folhagens/` usam `ALPHA_SCISSOR` (`threshold = 0.45`), `CULL_DISABLED` e **dilatação de RGB para fora da máscara alpha** (evita halos pretos em mipmaps).",
        "- **Compressão VRAM:** todas as texturas em `world/materials/textures/` estão configuradas para `ETC2/ASTC` (`compress/mode=2`) com mipmaps ativos e `compress/normal_map=1` nos normal maps.",
        "- **Biblioteca Blender:** `art/materiais/TRAMPO_Materiais_SP.blend` contém todos os 100 materiais marcados como *Assets* com nó `glTF Material Output` (Occlusion).",
        "- **Pranchas de revisão:** `art/materiais/pranchas/` (`visao_geral_100.png`, `centro_historico.png`, `modernos_comerciais.png`, `vias_infra_natureza.png`, `seams_pbr_check.png`).",
        "",
        "## 5. Registro Completo de Licenciamento e QA (100 Materiais)",
        "",
        "| # | ID TRAMPO | Nome | Categoria | Original | Biblioteca | Autor | Licença | Orig. | Uso | Seam (antes→depois) | KB | Modificações |",
        "|---:|---|---|---|---|---|---|---|---|---|---|---:|---|",
    ]
    for idx, m in enumerate(mats, 1):
        qa = m["qa"]
        mods_short = "; ".join(m["modificacoes"][:2])
        if len(m["modificacoes"]) > 5:
            mods_short += f"; {m['modificacoes'][-1]}"
        lines.append(
            f"| {idx} | `{m['id']}` | {m['nome_pt']} | `{m['categoria']}` | "
            f"[{m['nome_original']}]({m['url_original']}) | {m['biblioteca']} | {m['autor']} | "
            f"{m['licenca']} (comercial OK, s/ atrib.) | {m['resolucao_original']} | {m['resolucao_utilizada']} | "
            f"{qa['seam_before']:.3f}→{qa['seam_after']:.3f} | {qa['disk_kb']:.0f} | {mods_short} |"
        )

    out = ART_DIR / "CATALOGO_LICENCAS.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Documentação gerada: {out} ({len(lines)} linhas)")


if __name__ == "__main__":
    main()
