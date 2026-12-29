#!/usr/bin/env python3
"""TRAMPO — Pipeline de aquisição, estilização e empacotamento PBR mobile (100 materiais CC0).

Fontes oficiais utilizadas (todas CC0 1.0, uso comercial permitido, sem atribuição obrigatória):
  - ambientCG (API v2 oficial: https://ambientcg.com/api/v2/)
  - Poly Haven (API oficial: https://api.polyhaven.com/)

Execução (usa o Python embutido do Blender com OpenImageIO + NumPy):
  SSL_CERT_FILE=$(...) /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 \\
      art/materiais/src/build_library.py [--res 512] [--only id1,id2] [--skip-download]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import math
import os
import ssl
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

import certifi
import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
ART_DIR = REPO / "art" / "materiais"
TEX_DIR = REPO / "world" / "materials" / "textures"
DEFAULT_CACHE = Path("/Users/charlessantos/.gemini/antigravity/brain/48488303-a397-4c98-9b68-bad2b16557f6/scratch/raw_downloads")
SSL_CTX = ssl.create_default_context(cafile=certifi.where())
UA = {"User-Agent": "TRAMPO-MaterialPipeline/1.0"}

# ---------------------------------------------------------------------------
# Manifesto curado: exatamente 100 materiais CC0 (Atividade 02 + Atividade 03)
# Campos: (id, nome_pt, src, asset_id, escala_m, marcos_sp, tags, estilo_dict)
# ---------------------------------------------------------------------------
def _m(mid, nome, src, aid, escala=3.0, marcos=None, tags=None, **estilo):
    return {
        "id": mid,
        "nome_pt": nome,
        "src": src,
        "asset_id": aid,
        "escala_m": escala,
        "marcos_sp": marcos or [],
        "tags": tags or [],
        "estilo": estilo,
    }


MANIFEST: dict[str, list[dict]] = {
    "fachadas_antigas": [
        _m("ant_reboco_bege", "Reboco Antigo Bege", "ph", "beige_wall_001", 4.0,
           ["Mosteiro de São Bento", "Rua Boa Vista"], ["historico", "reboco", "bege", "centro"],
           sat=1.08, val=1.05, smooth=0.14, rough_range=(0.74, 0.94), tint=(1.02, 0.98, 0.92)),
        _m("ant_reboco_creme", "Reboco Creme Neoclássico", "ph", "plastered_wall_02", 4.0,
           ["Theatro Municipal", "Pátio do Colégio"], ["historico", "reboco", "creme", "neoclassico"],
           sat=1.06, val=1.08, smooth=0.58, rough_range=(0.72, 0.92), tint=(1.03, 0.99, 0.90)),
        _m("ant_reboco_cinza", "Reboco Cinza Envelhecido", "ph", "grey_plaster", 4.0,
           ["Rua Líbero Badaró", "Centro Histórico"], ["historico", "reboco", "cinza"],
           sat=0.95, val=1.08, smooth=0.55, rough_range=(0.76, 0.95)),
        _m("ant_reboco_amarelado", "Reboco Ocre Amarelado", "ph", "yellow_plaster", 4.0,
           ["Mercado Municipal", "Rua Boa Vista"], ["historico", "reboco", "amarelo", "ocre"],
           sat=1.12, val=1.06, smooth=0.55, rough_range=(0.74, 0.93)),
        _m("ant_reboco_amarelo_desg", "Reboco Amarelo Desgastado", "ph", "yellow_plaster_02", 4.0,
           ["Rua 25 de Março", "Centro Histórico"], ["historico", "reboco", "amarelo", "desgastado"],
           sat=1.10, val=1.05, smooth=0.50, rough_range=(0.76, 0.95)),
        _m("ant_reboco_rosa_martinelli", "Reboco Rosa Martinelli", "acg", "PaintedPlaster001", 4.0,
           ["Edifício Martinelli"], ["historico", "reboco", "rosa", "art_deco"],
           sat=0.50, val=1.32, smooth=0.35, rough_range=(0.70, 0.90), tint=(1.12, 0.90, 0.86),
           nota="Tonalidade ajustada para rosa-salmão pastel inspirado no Edifício Martinelli"),
        _m("ant_reboco_azul_colonial", "Fachada Azul Histórica", "ph", "blue_plaster_wall", 4.0,
           ["Centro Histórico", "Liberdade"], ["historico", "reboco", "azul", "sobrado"],
           sat=1.08, val=1.08, smooth=0.55, rough_range=(0.72, 0.92)),
        _m("ant_reboco_branco_patio", "Cal Branca Colonial", "ph", "white_plaster_02", 4.0,
           ["Pátio do Colégio", "Mosteiro de São Bento"], ["historico", "reboco", "branco", "cal"],
           sat=0.95, val=1.04, smooth=0.58, rough_range=(0.76, 0.94), tint=(1.01, 0.99, 0.95)),
        _m("ant_reboco_quebrado_tijolo", "Reboco Descascado com Tijolo", "ph", "rough_plaster_brick_02", 3.5,
           ["Bixiga", "Centro Histórico"], ["historico", "reboco", "tijolo", "desgastado"],
           sat=1.12, val=1.06, smooth=0.42, rough_range=(0.78, 0.96)),
        _m("ant_tijolo_reboco_parcial", "Reboco Ocre sobre Tijolo", "acg", "PaintedPlaster007", 3.5,
           ["Mercado Municipal", "Rua 25 de Março"], ["historico", "tijolo", "reboco", "ocre"],
           sat=1.12, val=1.08, smooth=0.42, rough_range=(0.78, 0.95)),
        _m("ant_pedra_natural_travertino", "Pedra Travertino Bege", "acg", "Travertine001", 3.2,
           ["Edifício Altino Arantes", "Theatro Municipal"], ["historico", "pedra", "travertino", "nobre"],
           sat=1.08, val=1.04, smooth=0.52, rough_range=(0.45, 0.72)),
        _m("ant_marmore_claro_moldura", "Mármore Claro de Moldura", "acg", "Marble012", 3.0,
           ["Theatro Municipal", "Catedral da Sé"], ["historico", "marmore", "claro", "moldura"],
           sat=0.98, val=1.04, smooth=0.55, rough_range=(0.18, 0.42), clearcoat=0.45),
        _m("ant_marmore_bege_base", "Mármore Bege Clássico", "acg", "Marble020", 3.0,
           ["Theatro Municipal", "Edifício Altino Arantes"], ["historico", "marmore", "bege", "base"],
           sat=1.08, val=1.03, smooth=0.55, rough_range=(0.20, 0.45), clearcoat=0.45),
        _m("ant_granito_se_altino", "Granito Monumental Cinza", "ph", "granite_wall", 3.5,
           ["Catedral da Sé", "Edifício Altino Arantes"], ["historico", "granito", "pedra", "monumento"],
           sat=0.98, val=1.08, smooth=0.45, rough_range=(0.55, 0.80)),
        _m("ant_moldura_estuque_ornamento", "Moldura e Estuque Ornamental", "ph", "patterned_plaster_wall", 2.5,
           ["Theatro Municipal", "Rua Líbero Badaró", "Rua Boa Vista"], ["historico", "moldura", "estuque", "ornamento"],
           sat=1.05, val=1.06, smooth=0.48, rough_range=(0.68, 0.90), tint=(1.02, 0.98, 0.91)),
    ],
    "fachadas_modernas": [
        _m("mod_torre_vidro_01", "Torre Cortina de Vidro Azul", "acg", "Facade001", 8.0,
           ["Avenida Paulista"], ["moderno", "vidro", "arranha_ceu", "corporativo"],
           sat=1.12, val=1.08, smooth=0.30, rough_range=(0.08, 0.45), metal_scale=1.0, clearcoat=0.6),
        _m("mod_torre_vidro_02", "Torre Cortina Cinza Azulada", "acg", "Facade002", 8.0,
           ["Avenida Paulista", "Consolação"], ["moderno", "vidro", "escritorio"],
           sat=1.08, val=1.08, smooth=0.30, rough_range=(0.10, 0.48), clearcoat=0.55),
        _m("mod_torre_vidro_03", "Fachada Corporativa Escura", "acg", "Facade003", 8.0,
           ["Edifício da FIESP", "Avenida Brigadeiro Luís Antônio"], ["moderno", "vidro", "corporativo"],
           sat=1.10, val=1.12, smooth=0.30, rough_range=(0.08, 0.45), clearcoat=0.6),
        _m("mod_torre_vidro_04", "Fachada de Vidro Esverdeada", "acg", "Facade004", 8.0,
           ["Avenida Paulista"], ["moderno", "vidro", "verde"],
           sat=1.12, val=1.08, smooth=0.30, rough_range=(0.10, 0.48), clearcoat=0.55),
        _m("mod_torre_vidro_05", "Fachada Modular Clara", "acg", "Facade005", 8.0,
           ["Conjunto Nacional", "Avenida São Luís"], ["moderno", "modular", "claro"],
           sat=1.06, val=1.06, smooth=0.30, rough_range=(0.12, 0.55), clearcoat=0.45),
        _m("mod_torre_vidro_06", "Fachada Corporativa em Grade", "acg", "Facade006", 8.0,
           ["República", "Vale do Anhangabaú"], ["moderno", "grade", "escritorio"],
           sat=1.08, val=1.08, smooth=0.30, rough_range=(0.12, 0.55), clearcoat=0.45),
        _m("mod_grade_cinza_18a", "Arranha-Céu Grade Horizontal A", "acg", "Facade018A", 10.0,
           ["Avenida Paulista", "República"], ["moderno", "arranha_ceu", "horizontal"],
           sat=1.05, val=1.08, smooth=0.25, rough_range=(0.14, 0.62), clearcoat=0.35),
        _m("mod_grade_cinza_18b", "Arranha-Céu Grade Horizontal B", "acg", "Facade018B", 10.0,
           ["Avenida Paulista"], ["moderno", "arranha_ceu", "horizontal"],
           sat=1.05, val=1.08, smooth=0.25, rough_range=(0.14, 0.62), clearcoat=0.35),
        _m("mod_grade_cinza_19a", "Edifício Residencial Moderno A", "acg", "Facade019A", 10.0,
           ["Bela Vista", "Consolação"], ["moderno", "residencial", "janelas"],
           sat=1.06, val=1.08, smooth=0.25, rough_range=(0.18, 0.68)),
        _m("mod_grade_cinza_19b", "Edifício Residencial Moderno B", "acg", "Facade019B", 10.0,
           ["Bela Vista", "Liberdade"], ["moderno", "residencial", "janelas"],
           sat=1.06, val=1.08, smooth=0.25, rough_range=(0.18, 0.68)),
        _m("mod_grade_cinza_20a", "Fachada de Brises e Caixilhos", "acg", "Facade020A", 10.0,
           ["Edifício Copan", "Edifício Itália"], ["moderno", "brise", "iconico"],
           sat=1.05, val=1.08, smooth=0.25, rough_range=(0.20, 0.72)),
        _m("mod_escritorio_21a", "Escritórios Vidro e Grafite", "acg", "Facade021A", 9.0,
           ["Avenida Paulista", "Avenida Nove de Julho"], ["moderno", "vidro", "grafite"],
           sat=1.08, val=1.10, smooth=0.28, rough_range=(0.08, 0.42), clearcoat=0.55),
        _m("mod_escritorio_22a", "Corporativo Contemporâneo", "acg", "Facade022A", 9.0,
           ["Avenida Paulista"], ["moderno", "vidro", "contemporaneo"],
           sat=1.08, val=1.10, smooth=0.28, rough_range=(0.10, 0.45), clearcoat=0.55),
        _m("mod_painel_concreto", "Painel Concreto Arquitetônico", "ph", "concrete_tile_facade", 5.0,
           ["MASP", "Galeria do Rock"], ["moderno", "concreto", "painel", "brutalista"],
           sat=1.02, val=1.08, smooth=0.10, rough_range=(0.68, 0.90)),
        _m("mod_pastilha_retangular", "Pastilha Cerâmica Retangular", "ph", "rectangular_facade_tiles", 3.5,
           ["Avenida São Luís", "República"], ["moderno", "pastilha", "ceramica"],
           sat=1.08, val=1.06, smooth=0.10, rough_range=(0.35, 0.62), clearcoat=0.3),
    ],
    "fachadas_comerciais": [
        _m("com_porta_aco_pintada", "Porta de Aço Comercial Pintada", "ph", "painted_metal_shutter", 3.0,
           ["Rua 25 de Março", "Santa Ifigênia"], ["comercial", "porta_aco", "metal", "terreo"],
           sat=1.10, val=1.08, smooth=0.40, rough_range=(0.32, 0.62), metal_bias=0.55),
        _m("com_porta_aco_desg", "Porta de Aço Desgastada", "ph", "worn_shutter", 3.0,
           ["Rua 25 de Março", "Centro Histórico"], ["comercial", "porta_aco", "desgastada"],
           sat=1.05, val=1.08, smooth=0.38, rough_range=(0.45, 0.78), metal_bias=0.45),
        _m("com_chapa_ondulada_azul", "Chapa Ondulada Azul", "acg", "CorrugatedSteel007A", 3.0,
           ["Mercado Municipal", "Terminal Parque Dom Pedro II"], ["comercial", "chapa", "azul", "marquise"],
           sat=1.12, val=1.08, smooth=0.40, rough_range=(0.30, 0.60), metal_bias=0.55),
        _m("com_chapa_ondulada_verm", "Chapa Ondulada Vermelha", "acg", "CorrugatedSteel002", 3.0,
           ["Rua 25 de Março", "Bixiga"], ["comercial", "chapa", "vermelho", "toldo"],
           sat=1.14, val=1.08, smooth=0.40, rough_range=(0.32, 0.60), metal_bias=0.45),
        _m("com_reboco_amarelo_loja", "Pintura Comercial Amarela", "acg", "PaintedPlaster004", 3.5,
           ["Rua 25 de Março", "Liberdade"], ["comercial", "pintura", "amarelo", "loja"],
           sat=1.14, val=1.05, smooth=0.58, rough_range=(0.68, 0.88)),
        _m("com_reboco_laranja_loja", "Pintura Comercial Laranja", "acg", "PaintedPlaster005", 3.5,
           ["Bixiga", "República"], ["comercial", "pintura", "laranja", "restaurante"],
           sat=1.12, val=1.05, smooth=0.55, rough_range=(0.68, 0.88)),
        _m("com_reboco_verde_loja", "Pintura Comercial Verde", "acg", "PaintedPlaster003", 3.5,
           ["Rua Augusta", "Centro Histórico"], ["comercial", "pintura", "verde", "banca"],
           sat=1.10, val=1.08, smooth=0.55, rough_range=(0.68, 0.88)),
        _m("com_reboco_azul_loja", "Pintura Comercial Azul", "acg", "PaintedPlaster002", 3.5,
           ["Santa Ifigênia", "Galeria do Rock"], ["comercial", "pintura", "azul", "loja"],
           sat=1.12, val=1.08, smooth=0.55, rough_range=(0.68, 0.88)),
        _m("com_pastilha_ceramica_02", "Pastilha de Térreo Comercial", "ph", "rectangular_facade_tiles_02", 3.0,
           ["Galeria do Rock", "República"], ["comercial", "pastilha", "galeria"],
           sat=1.08, val=1.06, smooth=0.42, rough_range=(0.30, 0.58), clearcoat=0.35),
        _m("com_tijolo_pintado_azul", "Tijolo Pintado de Café", "acg", "PaintedBricks001", 3.0,
           ["Rua Augusta", "Bixiga"], ["comercial", "tijolo", "pintado", "cafe"],
           sat=1.12, val=1.08, smooth=0.45, rough_range=(0.68, 0.88)),
    ],
    "asfalto": [
        _m("asf_urbano_escuro", "Asfalto Urbano Escuro", "acg", "Asphalt015", 5.0,
           ["Avenida Nove de Julho", "Avenida São João"], ["asfalto", "via", "principal"],
           sat=0.92, val=1.12, smooth=0.50, rough_range=(0.74, 0.92)),
        _m("asf_avenida_limpo", "Asfalto Novo de Avenida", "acg", "Asphalt010", 5.0,
           ["Avenida Paulista"], ["asfalto", "avenida", "limpo"],
           sat=0.92, val=1.10, smooth=0.55, rough_range=(0.70, 0.88)),
        _m("asf_rachado_desgastado", "Asfalto com Rachaduras Seladas", "acg", "Asphalt012", 5.0,
           ["Rua da Consolação", "Avenida Ipiranga"], ["asfalto", "rachado", "desgastado"],
           sat=0.94, val=1.12, smooth=0.45, rough_range=(0.72, 0.92)),
        _m("asf_remendado_aspero", "Asfalto Áspero Centro", "ph", "asphalt_02", 5.0,
           ["Centro Histórico", "Rua Boa Vista"], ["asfalto", "aspero", "centro"],
           sat=0.94, val=1.12, smooth=0.45, rough_range=(0.78, 0.95)),
        _m("asf_claro_pista", "Asfalto Cinza Claro", "acg", "Asphalt031", 5.0,
           ["Ligação Leste-Oeste", "Avenida Prestes Maia"], ["asfalto", "claro", "corredor"],
           sat=0.92, val=1.06, smooth=0.50, rough_range=(0.74, 0.92)),
    ],
    "calcadas": [
        _m("cal_xadrez_paulista", "Calçada Paulista Xadrez", "ph", "checkered_pavement_tiles", 3.2,
           ["Avenida Paulista", "Centro Histórico"], ["calcada", "paulista", "xadrez", "iconico"],
           sat=0.98, val=1.04, smooth=0.45, rough_range=(0.68, 0.88)),
        _m("cal_concreto_retangular", "Placas de Concreto Retangular", "acg", "PavingStones144", 3.2,
           ["Avenida Paulista", "Praça da República"], ["calcada", "concreto", "moderna"],
           sat=0.96, val=1.06, smooth=0.48, rough_range=(0.70, 0.90)),
        _m("cal_intertravado_paver", "Piso Intertravado Paver", "acg", "PavingStones081", 3.0,
           ["Vale do Anhangabaú", "Praça Roosevelt"], ["calcada", "paver", "praca"],
           sat=1.04, val=1.06, smooth=0.45, rough_range=(0.72, 0.92)),
        _m("cal_pedra_pequena_cinza", "Pedra Pequena Cinza", "acg", "PavingStones143", 3.0,
           ["Centro Histórico", "Rua Direita"], ["calcada", "pedra", "centro"],
           sat=0.98, val=1.06, smooth=0.45, rough_range=(0.72, 0.92)),
        _m("cal_pedra_portuguesa_arcos", "Pedra Portuguesa em Arcos", "acg", "PavingStones150", 3.0,
           ["Praça da Sé", "Praça do Patriarca", "Vale do Anhangabaú"], ["calcada", "portuguesa", "historico"],
           sat=1.04, val=1.06, smooth=0.45, rough_range=(0.70, 0.90)),
        _m("cal_concreto_hexagonal", "Ladrilho Hexagonal Urbano", "ph", "hexagonal_concrete_paving", 3.0,
           ["Parque Trianon", "Praça Dom Orione"], ["calcada", "hexagonal", "parque"],
           sat=1.00, val=1.06, smooth=0.48, rough_range=(0.72, 0.90)),
        _m("cal_tatil_alerta", "Piso Tátil Alerta Amarelo", "acg", "TactilePaving002", 1.2,
           ["Avenida Paulista", "Metrô Sé", "Metrô Consolação"], ["calcada", "tatil", "alerta", "acessibilidade"],
           sat=1.25, val=1.02, smooth=0.55, rough_range=(0.55, 0.78), tint=(1.04, 0.88, 0.24),
           nota="Tonalidade ajustada para amarelo padrão de sinalização tátil brasileira"),
        _m("cal_tatil_direcional", "Piso Tátil Direcional", "acg", "TactilePaving004", 1.2,
           ["Metrô Trianon-MASP", "Metrô República"], ["calcada", "tatil", "direcional", "metro"],
           sat=1.20, val=1.02, smooth=0.55, rough_range=(0.55, 0.78), tint=(1.02, 0.85, 0.26),
           nota="Tonalidade ajustada para amarelo padrão de sinalização tátil brasileira"),
    ],
    "concreto": [
        _m("con_aparente_liso", "Concreto Aparente Liso", "ph", "brushed_concrete", 4.0,
           ["MASP", "Viaduto do Chá"], ["concreto", "aparente", "pilar"],
           sat=0.96, val=1.06, smooth=0.55, rough_range=(0.68, 0.88)),
        _m("con_estrutural_viaduto", "Concreto Estrutural Viaduto", "acg", "Concrete030", 4.0,
           ["Viaduto Santa Ifigênia", "Viaduto Nove de Julho", "Ligação Leste-Oeste"], ["concreto", "viaduto", "estrutural"],
           sat=0.96, val=1.08, smooth=0.50, rough_range=(0.74, 0.94)),
        _m("con_brutalista_placa", "Placa Concreto Brutalista", "ph", "concrete_slab_wall", 4.5,
           ["Túnel Nove de Julho", "Edifício da FIESP"], ["concreto", "brutalista", "placa"],
           sat=0.98, val=1.06, smooth=0.50, rough_range=(0.72, 0.92)),
        _m("con_muro_blocos", "Bloco de Concreto Estrutural", "ph", "concrete_block_wall", 3.5,
           ["Terminal Bandeira", "Terminal Parque Dom Pedro II"], ["concreto", "bloco", "muro"],
           sat=0.98, val=1.06, smooth=0.45, rough_range=(0.78, 0.95)),
        _m("con_desgastado_tunel", "Concreto Escurecido Túnel", "ph", "dirty_concrete", 4.0,
           ["Túnel São João Paulo II", "Túnel Nove de Julho"], ["concreto", "tunel", "desgastado"],
           sat=0.96, val=1.12, smooth=0.48, rough_range=(0.76, 0.95)),
        _m("con_lascado_urbano", "Concreto Lascado de Rampa", "ph", "chipped_concrete", 3.5,
           ["Viaduto Jaceguai", "Ladeira Porto Geral"], ["concreto", "lascado", "rampa"],
           sat=0.98, val=1.08, smooth=0.45, rough_range=(0.76, 0.95)),
        _m("con_cinza_medio", "Concreto Cinza Médio", "acg", "Concrete019", 4.0,
           ["Praça Roosevelt", "Centro Histórico"], ["concreto", "modular", "medio"],
           sat=0.96, val=1.06, smooth=0.55, rough_range=(0.70, 0.90)),
        _m("con_cinza_claro", "Concreto Claro de Mureta", "acg", "Concrete012", 4.0,
           ["Vale do Anhangabaú", "Avenida Paulista"], ["concreto", "claro", "mureta"],
           sat=0.96, val=1.04, smooth=0.55, rough_range=(0.68, 0.88)),
    ],
    "tijolos": [
        _m("tij_vermelho_mercadao", "Tijolo Vermelho Aparente", "acg", "Bricks059", 3.0,
           ["Mercado Municipal", "Estação da Luz", "Pinacoteca"], ["tijolo", "vermelho", "historico"],
           sat=1.12, val=1.08, smooth=0.42, rough_range=(0.76, 0.94)),
        _m("tij_laranja_moderno", "Tijolo Laranja Limpo", "acg", "Bricks051", 3.0,
           ["Bela Vista", "Avenida Paulista"], ["tijolo", "laranja", "moderno"],
           sat=1.14, val=1.06, smooth=0.45, rough_range=(0.74, 0.92)),
        _m("tij_bege_historico", "Tijolo Bege Histórico", "acg", "Bricks075A", 3.0,
           ["Estação da Luz", "Mosteiro de São Bento"], ["tijolo", "bege", "historico"],
           sat=1.08, val=1.06, smooth=0.45, rough_range=(0.76, 0.94)),
        _m("tij_escuro_industrial", "Tijolo Escuro Industrial", "acg", "Bricks085", 3.0,
           ["Rua 25 de Março", "Luz"], ["tijolo", "escuro", "industrial"],
           sat=1.08, val=1.12, smooth=0.42, rough_range=(0.78, 0.95)),
        _m("tij_antigo_desgastado", "Tijolo Antigo Desgastado", "acg", "Bricks097", 3.0,
           ["Bixiga", "Centro Histórico"], ["tijolo", "antigo", "desgastado"],
           sat=1.10, val=1.10, smooth=0.38, rough_range=(0.80, 0.96)),
        _m("tij_pintado_branco", "Tijolo Pintado de Branco", "acg", "PaintedBricks004", 3.0,
           ["Rua Augusta", "Liberdade"], ["tijolo", "branco", "pintado"],
           sat=0.96, val=1.04, smooth=0.50, rough_range=(0.68, 0.88)),
    ],
    "vidros": [
        _m("vid_cortina_azul_espelhado", "Vidro Cortina Azul Reflexivo", "acg", "Facade021B", 6.0,
           ["Avenida Paulista"], ["vidro", "reflexivo", "azul"],
           sat=1.18, val=1.12, smooth=0.30, rough_range=(0.06, 0.24), metal_bias=0.35, clearcoat=0.85,
           tint=(0.78, 0.94, 1.15), nota="Configurado como vidro opaco estilizado para desempenho mobile (GDD 6.2)"),
        _m("vid_cortina_verde_agua", "Vidro Verde-Água Corporativo", "acg", "Facade022B", 6.0,
           ["Avenida Paulista", "Avenida Brigadeiro Luís Antônio"], ["vidro", "verde", "corporativo"],
           sat=1.16, val=1.12, smooth=0.30, rough_range=(0.06, 0.24), metal_bias=0.35, clearcoat=0.85,
           tint=(0.76, 1.06, 1.02), nota="Configurado como vidro opaco estilizado para desempenho mobile (GDD 6.2)"),
        _m("vid_cortina_grafite", "Vidro Fumê Grafite", "acg", "Facade023B", 6.0,
           ["Edifício da FIESP", "Avenida Nove de Julho"], ["vidro", "fume", "grafite"],
           sat=1.05, val=1.14, smooth=0.30, rough_range=(0.06, 0.22), metal_bias=0.40, clearcoat=0.88,
           nota="Configurado como vidro opaco estilizado para desempenho mobile (GDD 6.2)"),
        _m("vid_modulo_luminoso", "Vidro Modular com Reflexo Claro", "acg", "Facade024B", 6.0,
           ["Conjunto Nacional", "República"], ["vidro", "modular", "claro"],
           sat=1.10, val=1.16, smooth=0.30, rough_range=(0.08, 0.28), metal_bias=0.30, clearcoat=0.80,
           tint=(0.90, 0.98, 1.08), nota="Configurado como vidro opaco estilizado para desempenho mobile (GDD 6.2)"),
        _m("vid_vitrine_comercial", "Vitrine Escura de Loja", "acg", "Facade025B", 4.0,
           ["Galeria do Rock", "Rua Augusta", "Avenida Paulista"], ["vidro", "vitrine", "comercial"],
           sat=1.12, val=1.12, smooth=0.32, rough_range=(0.06, 0.22), metal_bias=0.38, clearcoat=0.88,
           tint=(0.82, 0.90, 1.04), nota="Configurado como vidro opaco estilizado para desempenho mobile (GDD 6.2)"),
    ],
    "metais": [
        _m("met_aco_escovado", "Aço Escovado Urbano", "acg", "Metal009", 2.0,
           ["Avenida Paulista", "MASP"], ["metal", "aco", "escovado"],
           sat=1.00, val=1.04, smooth=0.45, rough_range=(0.22, 0.45), metal_bias=0.92),
        _m("met_aluminio_liso", "Alumínio de Postes e Placas", "acg", "Metal032", 2.0,
           ["Avenida Paulista", "Centro Histórico"], ["metal", "aluminio", "poste"],
           sat=1.00, val=1.06, smooth=0.55, rough_range=(0.24, 0.42), metal_bias=0.88),
        _m("met_ferro_preto_fosco", "Ferro Pintado Preto Histórico", "acg", "Metal029", 2.0,
           ["Viaduto Santa Ifigênia", "Theatro Municipal", "Praça da Sé"], ["metal", "ferro", "preto", "grade"],
           sat=1.00, val=1.22, smooth=0.50, rough_range=(0.32, 0.56), metal_bias=0.78),
        _m("met_bronze_dourado", "Bronze Dourado Ornamental", "acg", "Metal007", 2.0,
           ["Theatro Municipal", "Catedral da Sé"], ["metal", "bronze", "dourado", "historico"],
           sat=1.15, val=1.05, smooth=0.48, rough_range=(0.20, 0.42), metal_bias=0.94),
        _m("met_chapa_industrial", "Chapa Metálica Riscada", "acg", "Metal038", 2.5,
           ["Terminal Bandeira", "Mercado Municipal"], ["metal", "industrial", "chapa"],
           sat=1.00, val=1.08, smooth=0.42, rough_range=(0.28, 0.55), metal_bias=0.90),
    ],
    "grama": [
        _m("gra_parque_densa", "Grama Densa de Parque", "acg", "Grass001", 3.5,
           ["Parque Trianon", "Vale do Anhangabaú"], ["grama", "parque", "densa"],
           sat=1.12, val=1.10, smooth=0.42, rough_range=(0.76, 0.94)),
        _m("gra_jardim_viva", "Grama Vibrante de Praça", "acg", "Grass004", 3.5,
           ["Praça da Sé", "Praça da República", "Praça Roosevelt"], ["grama", "praca", "viva"],
           sat=1.14, val=1.10, smooth=0.45, rough_range=(0.76, 0.94)),
        _m("gra_curta_aparada", "Grama Aparada de Canteiro", "acg", "Grass005", 3.5,
           ["Avenida Paulista", "Mirante 9 de Julho"], ["grama", "canteiro", "curta"],
           sat=1.12, val=1.08, smooth=0.48, rough_range=(0.74, 0.92)),
        _m("gra_mista_musgo", "Grama com Folhas Caídas", "ph", "leafy_grass", 3.5,
           ["Parque Trianon", "Praça Dom Orione"], ["grama", "folhas", "sombra"],
           sat=1.10, val=1.10, smooth=0.42, rough_range=(0.78, 0.95)),
    ],
    "troncos": [
        _m("tro_tipuana_marrom", "Casca Marrom Tipuana", "ph", "bark_brown_01", 2.0,
           ["Avenida Paulista", "Praça da República"], ["tronco", "casca", "marrom", "arvore"],
           sat=1.08, val=1.12, smooth=0.38, rough_range=(0.80, 0.96)),
        _m("tro_platano_manchado", "Casca Clara Plátano", "ph", "bark_platanus", 2.0,
           ["Parque Trianon", "Praça Dom Orione"], ["tronco", "casca", "clara", "platano"],
           sat=1.06, val=1.06, smooth=0.40, rough_range=(0.78, 0.94)),
        _m("tro_eucalipto_liso", "Casca Descascada Eucalipto", "ph", "eucalyptus_bark", 2.0,
           ["Parque Trianon"], ["tronco", "eucalipto", "clara"],
           sat=1.08, val=1.06, smooth=0.42, rough_range=(0.76, 0.92)),
        _m("tro_palmeira_imperial", "Tronco de Palmeira Imperial", "ph", "palm_bark", 1.8,
           ["Catedral da Sé", "Pátio do Colégio", "Parque Trianon"], ["tronco", "palmeira", "tropical"],
           sat=1.06, val=1.10, smooth=0.38, rough_range=(0.80, 0.96)),
        _m("tro_casca_escura_musgo", "Casca Escura com Musgo", "acg", "Bark008", 2.0,
           ["Parque Trianon", "Praça da Sé"], ["tronco", "musgo", "antigo"],
           sat=1.10, val=1.14, smooth=0.38, rough_range=(0.80, 0.96)),
    ],
    "folhagens": [
        _m("fol_copa_verde_densa", "Folhagem de Copa Densa", "acg_atlas", "LeafSet009", 2.0,
           ["Parque Trianon", "Praça da República"], ["folhagem", "copa", "alpha", "atlas"],
           sat=1.14, val=1.12, smooth=0.32, rough_range=(0.50, 0.72), cutout=True),
        _m("fol_copa_verde_viva", "Folhagem Tropical Viva", "acg_atlas", "LeafSet010", 2.0,
           ["Avenida Paulista", "Praça da Sé"], ["folhagem", "tropical", "alpha", "atlas"],
           sat=1.16, val=1.12, smooth=0.32, rough_range=(0.48, 0.70), cutout=True),
        _m("fol_copa_primavera", "Folhagem Verde Clara", "acg_atlas", "LeafSet014", 2.0,
           ["Vale do Anhangabaú", "Praça Dom Orione"], ["folhagem", "clara", "alpha", "atlas"],
           sat=1.14, val=1.10, smooth=0.32, rough_range=(0.50, 0.72), cutout=True),
        _m("fol_trepadeira_hera", "Trepadeira e Jardim Vertical", "acg_atlas", "LeafSet017", 2.0,
           ["Avenida Paulista", "Mirante 9 de Julho"], ["folhagem", "hera", "vertical", "alpha"],
           sat=1.14, val=1.12, smooth=0.32, rough_range=(0.50, 0.74), cutout=True),
        _m("fol_arbusto_jardim", "Arbusto e Grama de Canteiro", "acg_atlas", "Foliage001", 2.0,
           ["Praça da Liberdade", "Parque Trianon"], ["folhagem", "arbusto", "canteiro", "alpha"],
           sat=1.14, val=1.12, smooth=0.32, rough_range=(0.54, 0.78), cutout=True),
    ],
    "terra": [
        _m("ter_roxa_brasileira", "Terra Vermelha Laterita", "ph", "red_laterite_soil_stones", 3.5,
           ["Parque Trianon", "Bela Vista"], ["terra", "vermelha", "brasileira", "laterita"],
           sat=1.18, val=1.10, smooth=0.10, rough_range=(0.82, 0.96)),
        _m("ter_canteiro_parque", "Terra Compactada de Parque", "ph", "park_dirt", 3.5,
           ["Parque Trianon", "Praça da República"], ["terra", "parque", "compactada"],
           sat=1.08, val=1.10, smooth=0.45, rough_range=(0.82, 0.96)),
        _m("ter_marrom_seca", "Terra Seca de Canteiro", "ph", "brown_mud_dry", 3.5,
           ["Avenida Paulista", "Centro Histórico"], ["terra", "seca", "canteiro"],
           sat=1.06, val=1.12, smooth=0.45, rough_range=(0.82, 0.96)),
        _m("ter_trilha_pedrinhas", "Trilha de Terra e Pedrisco", "ph", "stony_dirt_path", 3.5,
           ["Parque Trianon", "Praça Dom Orione"], ["terra", "trilha", "pedrisco"],
           sat=1.06, val=1.10, smooth=0.42, rough_range=(0.80, 0.96)),
    ],
    "pedras_paralelepipedos": [
        _m("ped_paralelepipedo_historico", "Paralelepípedo Histórico Cinza", "ph", "cobblestone_01", 3.0,
           ["Centro Histórico", "Bixiga", "Ladeira Porto Geral"], ["pedra", "paralelepipedo", "historico"],
           sat=1.00, val=1.08, smooth=0.40, rough_range=(0.68, 0.90)),
        _m("ped_paralelepipedo_colorido", "Paralelepípedo Tons Naturais", "ph", "cobblestone_color", 3.0,
           ["Bixiga", "Rua Treze de Maio"], ["pedra", "paralelepipedo", "natural"],
           sat=1.10, val=1.08, smooth=0.40, rough_range=(0.68, 0.90)),
        _m("ped_paralelepipedo_largo", "Pedra Larga de Praça", "ph", "cobblestone_large_01", 3.2,
           ["Pátio do Colégio", "Largo São Francisco"], ["pedra", "praca", "historico"],
           sat=1.02, val=1.08, smooth=0.42, rough_range=(0.68, 0.88)),
        _m("ped_granito_polido_praca", "Granito Polido de Praça", "ph", "granite_tile", 3.0,
           ["Praça do Patriarca", "Praça da Sé", "Avenida Paulista"], ["pedra", "granito", "polido", "praca"],
           sat=1.02, val=1.06, smooth=0.50, rough_range=(0.35, 0.62), clearcoat=0.25),
        _m("ped_calcada_historica", "Pedra Urbana Escura", "acg", "PavingStones142", 3.0,
           ["Mosteiro de São Bento", "Catedral da Sé"], ["pedra", "urbana", "escura", "historico"],
           sat=0.98, val=1.12, smooth=0.42, rough_range=(0.66, 0.88)),
    ],
}


# ---------------------------------------------------------------------------
# Utilidades HTTP & OpenImageIO / NumPy
# ---------------------------------------------------------------------------
def http_get(url: str, timeout: int = 45, retries: int = 3) -> bytes:
    last_err = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, context=SSL_CTX, timeout=timeout) as r:
                return r.read()
        except Exception as e:
            last_err = e
            time.sleep(1.0 * (attempt + 1))
    raise RuntimeError(f"Falha ao baixar {url}: {last_err}")


def fetch_json(url: str) -> dict:
    return json.loads(http_get(url, timeout=30).decode("utf-8"))


def oiio_load_rgb(path: Path) -> np.ndarray:
    buf = oiio.ImageBuf(str(path))
    if buf.has_error:
        raise RuntimeError(f"OIIO erro ao ler {path}: {buf.geterror()}")
    arr = np.asarray(buf.get_pixels(oiio.FLOAT), dtype=np.float32)
    if arr.ndim == 2:
        arr = np.repeat(arr[..., None], 3, axis=2)
    if arr.shape[2] == 1:
        arr = np.repeat(arr, 3, axis=2)
    return arr[..., :3].copy()


def oiio_resize(arr: np.ndarray, size: int) -> np.ndarray:
    h, w, c = arr.shape
    if h == size and w == size:
        return arr
    spec_in = oiio.ImageSpec(w, h, c, oiio.FLOAT)
    buf_in = oiio.ImageBuf(spec_in)
    buf_in.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, c), arr.astype(np.float32))
    buf_out = oiio.ImageBufAlgo.resize(buf_in, roi=oiio.ROI(0, size, 0, size, 0, 1, 0, c))
    return np.asarray(buf_out.get_pixels(oiio.FLOAT), dtype=np.float32).copy()


def oiio_save_png(path: Path, arr_01: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, c = arr_01.shape
    u8 = np.clip(np.round(arr_01 * 255.0), 0, 255).astype(np.uint8)
    spec = oiio.ImageSpec(w, h, c, oiio.UINT8)
    spec.attribute("png:compressionLevel", 7)
    out = oiio.ImageOutput.create(str(path))
    if out is None:
        raise RuntimeError(f"OIIO não conseguiu criar {path}")
    out.open(str(path), spec)
    out.write_image(u8)
    out.close()


def srgb_to_linear(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * (x ** (1.0 / 2.4)) - 0.055)


def toroidal_bilateral(img: np.ndarray, radius: int = 2, sigma_r: float = 0.08) -> np.ndarray:
    """Filtro bilateral periódico (preserva bordas arquitetônicas e emendas)."""
    if radius <= 0 or sigma_r <= 0:
        return img
    acc = np.zeros_like(img, dtype=np.float32)
    wsum = np.zeros(img.shape[:2] + (1,), dtype=np.float32)
    inv_2sr2 = 1.0 / (2.0 * sigma_r * sigma_r)
    inv_2ss2 = 1.0 / (2.0 * (radius * 0.85) ** 2)
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            ws = math.exp(-(dx * dx + dy * dy) * inv_2ss2)
            shifted = np.roll(np.roll(img, dy, axis=0), dx, axis=1)
            diff = shifted - img
            dist2 = np.sum(diff * diff, axis=2, keepdims=True)
            wr = np.exp(-dist2 * inv_2sr2)
            w = ws * wr
            acc += shifted * w
            wsum += w
    return acc / np.maximum(wsum, 1e-6)


def seam_delta(img: np.ndarray) -> float:
    dh = float(np.mean(np.abs(img[:, 0, :] - img[:, -1, :])))
    dv = float(np.mean(np.abs(img[0, :, :] - img[-1, :, :])))
    return round((dh + dv) * 0.5, 4)


def make_seamless_gentle(img: np.ndarray, band: int = 20) -> np.ndarray:
    """Suaviza emendas residuais nas bordas caso seam_delta esteja acima do ideal."""
    h, w, _ = img.shape
    out = img.copy()
    # Horizontal blend across left/right border using half-shifted patch
    t = np.linspace(0.0, 1.0, band, dtype=np.float32)[None, :, None]
    smooth_t = t * t * (3.0 - 2.0 * t)
    rolled_x = np.roll(out, w // 2, axis=1)
    # Apply only near the borders
    mask_x = np.zeros((1, w, 1), dtype=np.float32)
    mask_x[0, :band, 0] = (1.0 - smooth_t[0, :, 0]) * 0.5
    mask_x[0, -band:, 0] = smooth_t[0, :, 0] * 0.5
    out = out * (1.0 - mask_x) + rolled_x * mask_x

    rolled_y = np.roll(out, h // 2, axis=0)
    mask_y = np.zeros((h, 1, 1), dtype=np.float32)
    mask_y[:band, 0, 0] = (1.0 - smooth_t[0, :, 0]) * 0.5
    mask_y[-band:, 0, 0] = smooth_t[0, :, 0] * 0.5
    out = out * (1.0 - mask_y) + rolled_y * mask_y
    return out


def dilate_alpha_rgb(rgb: np.ndarray, alpha: np.ndarray, iters: int = 6) -> np.ndarray:
    """Expande RGB das folhas para fora da máscara alpha (evita halos pretos em mipmaps)."""
    out = rgb.copy()
    mask = alpha > 0.35
    for _ in range(iters):
        if np.all(mask):
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(mask.shape, dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sm = np.roll(np.roll(mask, dy, axis=0), dx, axis=1)
            sr = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
            acc += sr * sm[..., None]
            cnt += sm.astype(np.float32)
        fill = (~mask) & (cnt > 0)
        out[fill] = acc[fill] / cnt[fill, None]
        mask = mask | fill
    return out


def stylize_albedo(rgb_srgb: np.ndarray, estilo: dict) -> np.ndarray:
    """Aplica direção de arte Stylized Urban Realism (inspirada em Ananta)."""
    lin = srgb_to_linear(rgb_srgb)
    smooth = float(estilo.get("smooth", 0.45))
    if not estilo.get("cutout", False) and smooth > 0.0:
        filt = toroidal_bilateral(lin, radius=2, sigma_r=0.05 + 0.06 * smooth)
        lin = lin * (1.0 - smooth * 0.65) + filt * (smooth * 0.65)
    # Luminance-preserving shadow lift so mobile scenes avoid pure crushed black
    val = float(estilo.get("val", 1.06))
    lin = np.power(np.clip(lin, 0.0, 1.0), 1.0 / val)
    lin = lin * 0.94 + 0.012
    # Saturation adjustment
    sat = float(estilo.get("sat", 1.05))
    luma = (0.2126 * lin[..., 0] + 0.7152 * lin[..., 1] + 0.0722 * lin[..., 2])[..., None]
    lin = luma + (lin - luma) * sat
    # Optional controlled tint (Martinelli pink, Brazilian tactile yellow, glass hue)
    if "tint" in estilo:
        tint = np.array(estilo["tint"], dtype=np.float32)[None, None, :]
        lin = lin * tint
    # Keep albedo within PBR-safe linear range (0.02..0.88)
    lin = np.clip(lin, 0.015, 0.90)
    return linear_to_srgb(lin)


def normalize_normal(nor: np.ndarray, strength: float = 0.85) -> np.ndarray:
    """Garante normal map OpenGL (+Y up) com vetores unitários e força estilizada."""
    v = nor * 2.0 - 1.0
    v[..., 0] *= strength
    v[..., 1] *= strength
    v[..., 2] = np.maximum(v[..., 2], 0.15)
    n = np.linalg.norm(v, axis=2, keepdims=True)
    v = v / np.maximum(n, 1e-6)
    return np.clip(v * 0.5 + 0.5, 0.0, 1.0)


def remap_range(arr: np.ndarray, lo: float, hi: float) -> np.ndarray:
    p5, p95 = float(np.percentile(arr, 5)), float(np.percentile(arr, 95))
    if p95 - p5 < 0.04:
        return np.clip(np.full_like(arr, (lo + hi) * 0.5), lo, hi)
    norm = np.clip((arr - p5) / (p95 - p5), 0.0, 1.0)
    return lo + norm * (hi - lo)


# ---------------------------------------------------------------------------
# Download por fonte oficial
# ---------------------------------------------------------------------------
def download_acg(aid: str, raw_dir: Path) -> dict:
    """Baixa ZIP 1K-JPG da ambientCG e extrai mapas relevantes."""
    out = raw_dir / f"acg_{aid}"
    meta_file = out / "_meta.json"
    if meta_file.exists():
        return json.loads(meta_file.read_text())
    out.mkdir(parents=True, exist_ok=True)
    info = fetch_json(f"https://ambientcg.com/api/v2/full_json?id={aid}&include=downloadData,tagData")
    assets = info.get("foundAssets", [])
    if not assets:
        raise RuntimeError(f"ambientCG asset não encontrado: {aid}")
    asset = assets[0]
    dls = asset.get("downloadFolders", {}).get("default", {}).get("downloadFiletypeCategories", {}).get("zip", {}).get("downloads", [])
    dl = next((d for d in dls if d.get("attribute") == "1K-JPG"), None) or next((d for d in dls if d.get("attribute") == "1K-PNG"), None)
    if not dl:
        raise RuntimeError(f"ambientCG sem pacote 1K para {aid}")
    zbytes = http_get(dl["fullDownloadPath"], timeout=60)
    files = {}
    with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
        for name in zf.namelist():
            low = name.lower()
            if not (low.endswith(".jpg") or low.endswith(".png")):
                continue
            key = None
            if "_color." in low:
                key = "albedo"
            elif "_normalgl." in low:
                key = "normal"
            elif "_roughness." in low:
                key = "rough"
            elif "_metalness." in low:
                key = "metal"
            elif "_ambientocclusion." in low:
                key = "ao"
            elif "_opacity." in low:
                key = "opacity"
            if key:
                dest = out / f"{key}{Path(name).suffix.lower()}"
                dest.write_bytes(zf.read(name))
                files[key] = str(dest)
    meta = {
        "source": "ambientCG",
        "asset_id": aid,
        "display_name": asset.get("displayName", aid),
        "author": "Lennart Demes (ambientCG)",
        "url": asset.get("shortLink", f"https://ambientcg.com/a/{aid}"),
        "license": "CC0 1.0 Universal",
        "orig_res": "1024x1024",
        "download_attr": dl["attribute"],
        "files": files,
    }
    meta_file.write_text(json.dumps(meta, indent=2))
    return meta


def download_ph(aid: str, raw_dir: Path, ph_catalog: dict) -> dict:
    """Baixa mapas 1K oficiais da Poly Haven (Diffuse, nor_gl, arm ou Rough/AO)."""
    out = raw_dir / f"ph_{aid}"
    meta_file = out / "_meta.json"
    if meta_file.exists():
        return json.loads(meta_file.read_text())
    out.mkdir(parents=True, exist_ok=True)
    finfo = fetch_json(f"https://api.polyhaven.com/files/{aid}")
    files = {}

    def pick_dl(map_key: str, dest_key: str):
        if map_key not in finfo:
            return False
        res1k = finfo[map_key].get("1k", {})
        fmt = res1k.get("png") if dest_key == "normal" and "png" in res1k else (res1k.get("jpg") or res1k.get("png"))
        if not fmt or "url" not in fmt:
            return False
        ext = ".png" if fmt["url"].lower().endswith(".png") else ".jpg"
        dest = out / f"{dest_key}{ext}"
        dest.write_bytes(http_get(fmt["url"], timeout=60))
        files[dest_key] = str(dest)
        return True

    pick_dl("Diffuse", "albedo")
    pick_dl("nor_gl", "normal")
    if not pick_dl("arm", "arm"):
        pick_dl("AO", "ao")
        pick_dl("Rough", "rough")
        pick_dl("Metal", "metal")
    pick_dl("Alpha", "opacity")

    cinfo = ph_catalog.get(aid, {})
    authors = ", ".join(cinfo.get("authors", {"Poly Haven": "All"}).keys())
    max_res = cinfo.get("max_resolution", [1024, 1024])
    meta = {
        "source": "Poly Haven",
        "asset_id": aid,
        "display_name": cinfo.get("name", aid),
        "author": authors,
        "url": f"https://polyhaven.com/a/{aid}",
        "license": "CC0 1.0 Universal",
        "orig_res": f"1024x1024 (max {max_res[0]}x{max_res[1]})",
        "download_attr": "1k",
        "files": files,
    }
    meta_file.write_text(json.dumps(meta, indent=2))
    return meta


# ---------------------------------------------------------------------------
# Processamento completo de 1 material
# ---------------------------------------------------------------------------
def process_item(cat: str, item: dict, res: int, cache_dir: Path, ph_catalog: dict, skip_dl: bool) -> dict:
    mid = item["id"]
    src = item["src"]
    aid = item["asset_id"]
    estilo = item["estilo"]
    is_cutout = bool(estilo.get("cutout", False))

    if src in ("acg", "acg_atlas"):
        meta = json.loads((cache_dir / f"acg_{aid}" / "_meta.json").read_text()) if skip_dl else download_acg(aid, cache_dir)
    else:
        meta = json.loads((cache_dir / f"ph_{aid}" / "_meta.json").read_text()) if skip_dl else download_ph(aid, cache_dir, ph_catalog)

    f = meta["files"]
    if "albedo" not in f:
        raise RuntimeError(f"Sem albedo para {mid} ({aid})")

    # Load & resize maps
    alb_raw = oiio_resize(oiio_load_rgb(Path(f["albedo"])), res)
    seam_before = seam_delta(alb_raw) if not is_cutout else 0.0
    alb_srgb = stylize_albedo(alb_raw, estilo)
    is_organic_seam = cat in ("asfalto", "terra", "grama", "troncos")
    if not is_cutout and is_organic_seam and seam_before > 0.05:
        alb_srgb = make_seamless_gentle(alb_srgb, band=max(12, res // 24))
    seam_after = seam_delta(alb_srgb) if not is_cutout else 0.0

    # Normal map
    if "normal" in f:
        nor = oiio_resize(oiio_load_rgb(Path(f["normal"])), res)
        nor_strength = 0.72 if is_cutout else (0.65 if cat in ("fachadas_modernas", "vidros") else 0.85)
        nor = normalize_normal(nor, strength=nor_strength)
    else:
        nor = np.zeros((res, res, 3), dtype=np.float32)
        nor[..., 0] = 0.5
        nor[..., 1] = 0.5
        nor[..., 2] = 1.0

    # ORM packing (R=AO, G=Roughness, B=Metallic)
    if "arm" in f:
        arm = oiio_resize(oiio_load_rgb(Path(f["arm"])), res)
        ao = arm[..., 0]
        rough = arm[..., 1]
        metal = arm[..., 2]
    else:
        ao = oiio_resize(oiio_load_rgb(Path(f["ao"])), res)[..., 0] if "ao" in f else np.ones((res, res), dtype=np.float32)
        rough = oiio_resize(oiio_load_rgb(Path(f["rough"])), res)[..., 0] if "rough" in f else np.full((res, res), 0.72, dtype=np.float32)
        metal = oiio_resize(oiio_load_rgb(Path(f["metal"])), res)[..., 0] if "metal" in f else np.zeros((res, res), dtype=np.float32)

    # Stylized PBR calibration
    ao = np.clip(0.45 + 0.55 * ao, 0.35, 1.0)
    rlo, rhi = estilo.get("rough_range", (0.55, 0.90))
    rough = np.clip(remap_range(rough, rlo, rhi), 0.05, 0.98)
    if "metal_bias" in estilo:
        mb = float(estilo["metal_bias"])
        metal = np.clip(np.maximum(metal, mb * 0.85), 0.0, 1.0)
    else:
        metal = np.clip(metal, 0.0, 1.0)
    if not is_cutout:
        rough = toroidal_bilateral(rough[..., None], radius=1, sigma_r=0.10)[..., 0]

    orm = np.stack([ao, rough, metal], axis=-1)

    # Foliage alpha cutout packing + mipmap-safe RGB dilation
    alpha_cov = 1.0
    if is_cutout:
        if "opacity" in f:
            op = oiio_resize(oiio_load_rgb(Path(f["opacity"])), res)[..., 0]
        else:
            op = np.ones((res, res), dtype=np.float32)
        alpha = np.clip((op - 0.12) / 0.76, 0.0, 1.0)
        alb_srgb = dilate_alpha_rgb(alb_srgb, alpha, iters=8)
        alb_out = np.concatenate([alb_srgb, alpha[..., None]], axis=-1)
        alpha_cov = round(float(np.mean(alpha > 0.45)), 3)
    else:
        alb_out = alb_srgb

    out_dir = TEX_DIR / cat
    p_alb = out_dir / f"{mid}_albedo.png"
    p_nor = out_dir / f"{mid}_normal.png"
    p_orm = out_dir / f"{mid}_orm.png"
    oiio_save_png(p_alb, alb_out)
    oiio_save_png(p_nor, nor)
    oiio_save_png(p_orm, orm)

    mods = [
        f"Redimensionado de {meta['download_attr']} para {res}x{res} PNG",
        "Filtro bilateral periódico (redução de ruído fotográfico)",
        "Grading Stylized Urban Realism (saturação e elevação de sombras)",
        "Normal map OpenGL (+Y) normalizado",
        "Empacotamento ORM (R=AO, G=Roughness, B=Metallic)",
    ]
    if is_cutout:
        mods.append("Máscara alpha embutida no albedo RGBA com dilatação de borda anti-halo")
    elif is_organic_seam and seam_before > 0.05:
        mods.append(f"Harmonização suave de emendas ({seam_before:.3f} -> {seam_after:.3f})")
    if "nota" in estilo:
        mods.append(estilo["nota"])

    mean_luma = round(float(np.mean(0.2126 * alb_srgb[..., 0] + 0.7152 * alb_srgb[..., 1] + 0.0722 * alb_srgb[..., 2])), 3)
    total_kb = round((p_alb.stat().st_size + p_nor.stat().st_size + p_orm.stat().st_size) / 1024.0, 1)

    return {
        "id": mid,
        "nome_pt": item["nome_pt"],
        "categoria": cat,
        "nome_original": meta["display_name"],
        "asset_id_original": aid,
        "biblioteca": meta["source"],
        "url_original": meta["url"],
        "autor": meta["author"],
        "licenca": meta["license"],
        "uso_comercial": True,
        "atribuicao_obrigatoria": False,
        "resolucao_original": meta["orig_res"],
        "resolucao_utilizada": f"{res}x{res}",
        "escala_m": item["escala_m"],
        "marcos_sp": item["marcos_sp"],
        "tags": item["tags"],
        "alpha_cutout": is_cutout,
        "clearcoat": float(estilo.get("clearcoat", 0.0)),
        "modificacoes": mods,
        "arquivos": {
            "albedo": f"res://world/materials/textures/{cat}/{mid}_albedo.png",
            "normal": f"res://world/materials/textures/{cat}/{mid}_normal.png",
            "orm": f"res://world/materials/textures/{cat}/{mid}_orm.png",
            "tres": f"res://world/materials/lib/{cat}/{mid}.tres",
        },
        "qa": {
            "seam_before": seam_before,
            "seam_after": seam_after,
            "mean_luma_srgb": mean_luma,
            "mean_roughness": round(float(np.mean(rough)), 3),
            "mean_metallic": round(float(np.mean(metal)), 3),
            "alpha_coverage": alpha_cov,
            "disk_kb": total_kb,
        },
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--res", type=int, default=512)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--cache", type=Path, default=DEFAULT_CACHE)
    ap.add_argument("--only", type=str, default="")
    ap.add_argument("--skip-download", action="store_true")
    args = ap.parse_args()

    args.cache.mkdir(parents=True, exist_ok=True)
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    ART_DIR.mkdir(parents=True, exist_ok=True)

    ph_cat_path = Path("/Users/charlessantos/.gemini/antigravity/brain/48488303-a397-4c98-9b68-bad2b16557f6/scratch/ph_textures.json")
    ph_catalog = json.loads(ph_cat_path.read_text()) if ph_cat_path.exists() else {}

    only_set = set(x.strip() for x in args.only.split(",") if x.strip())
    tasks = []
    for cat, items in MANIFEST.items():
        for item in items:
            if only_set and item["id"] not in only_set:
                continue
            tasks.append((cat, item))

    print(f"TRAMPO PBR Pipeline: {len(tasks)} materiais | res={args.res}x{args.res} | workers={args.workers}")
    results = []
    errors = []
    t0 = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = {ex.submit(process_item, cat, item, args.res, args.cache, ph_catalog, args.skip_download): item["id"] for cat, item in tasks}
        for i, fut in enumerate(concurrent.futures.as_completed(futs), 1):
            mid = futs[fut]
            try:
                rec = fut.result()
                results.append(rec)
                print(f"[{i:3d}/{len(tasks)}] OK {mid:30s} | {rec['biblioteca']:10s} | {rec['qa']['disk_kb']:6.1f} KB | seam {rec['qa']['seam_before']:.3f}->{rec['qa']['seam_after']:.3f}", flush=True)
            except Exception as e:
                errors.append((mid, str(e)))
                print(f"[{i:3d}/{len(tasks)}] ERRO {mid}: {e}", flush=True)

    # Preserve manifest order
    order = {item["id"]: idx for idx, (_, items) in enumerate(MANIFEST.items()) for item in items}
    order = {}
    k = 0
    for cat, items in MANIFEST.items():
        for item in items:
            order[item["id"]] = k
            k += 1
    results.sort(key=lambda r: order.get(r["id"], 999))

    if not only_set:
        full_json = ART_DIR / "catalogo_licencas.json"
        full_json.write_text(json.dumps({
            "projeto": "TRAMPO",
            "estilo": "Stylized Urban Realism (ref. Ananta + Crazy Taxi World Tour)",
            "resolucao_mobile": f"{args.res}x{args.res}",
            "total_materiais": len(results),
            "erros": errors,
            "materiais": results,
        }, indent=2, ensure_ascii=False))

        # Lightweight runtime catalog for Godot
        runtime_dir = REPO / "world" / "materials"
        runtime_dir.mkdir(parents=True, exist_ok=True)
        runtime_items = [{
            "id": r["id"],
            "nome_pt": r["nome_pt"],
            "categoria": r["categoria"],
            "escala_m": r["escala_m"],
            "marcos_sp": r["marcos_sp"],
            "tags": r["tags"],
            "alpha_cutout": r["alpha_cutout"],
            "clearcoat": r["clearcoat"],
            "tres": r["arquivos"]["tres"],
        } for r in results]
        (runtime_dir / "catalog.json").write_text(json.dumps({
            "version": 1,
            "count": len(runtime_items),
            "materials": runtime_items,
        }, indent=2, ensure_ascii=False))

    total_mb = sum(r["qa"]["disk_kb"] for r in results) / 1024.0
    print(f"\nConcluído em {time.time()-t0:.1f}s | OK={len(results)} | ERROS={len(errors)} | Total={total_mb:.1f} MB")
    if errors:
        print("Erros:", errors)
        sys.exit(1)


if __name__ == "__main__":
    main()
