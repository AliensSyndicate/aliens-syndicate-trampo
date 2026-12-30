# Recursos de terceiros fora das bibliotecas

Conferidos em 29/12/2026. Os 100 materiais das bibliotecas estão em CATALOGO_LICENCAS.md, que é gerado por src/build_docs.py; este arquivo é mantido à mão.

| Recurso | Onde é usado | Licença | Uso comercial no jogo | Situação |
|---|---|---|---|---|
| Asfalto `asfalto_real_1_fino` a `_3_grosso` | Pista | CC0 1.0 (Poly Haven: `asphalt_track`, `asphalt_04`, `asphalt_01`) | Sim | Confirmada em make_3_real_asphalts.py |
| Calçadas `calcada_opcao_1` a `_3` | Não usadas no jogo | Feitas por código (make_3_sidewalks.py) | Sim | Próprias |
| Gataki, *Brazilian Streets – Urban Infrastructure* | Calçada, remendos da pista e mobiliário (art/gataki) | Própria do autor, no LICENSE.pdf do pacote | Sim, com modificação. Crédito opcional | **Proibido redistribuir os arquivos**, mesmo modificados. Por isso art/gataki está fora do git |
| Cosmo Art, *Low Poly Cars* | Veículos `cosmo_*` | CC0 1.0, no License.txt do pacote | Sim | Confirmada |
| Quaternius, *Stylized Nature MegaKit* (Standard, baixado em 30/12/2026) | Árvores, arbustos, grama e flores (art/vegetacao) | CC0 1.0, no License_Standard.txt do pacote (cópia em art/vegetacao/LICENSE.txt) e na [página](https://quaternius.itch.io/stylized-nature-megakit) | Sim | Confirmada |
| DesignerSoup, *Low Poly Car Pack 1* | Veículos `ds_*` | CC0 1.0 no campo de licença da [página](https://designersoup.itch.io/low-poly-car-pack-1) | Sim | A mesma página também proíbe revender ou redistribuir os modelos soltos. art/fleet está fora do git |
| AWBMECREATIONS, *Low Poly Cars Pack* | Veículos `awbme_*` (7 modelos) | **Não confirmada** | **Não confirmado** | O pacote não traz licença e a página do autor saiu do ar. Confirmar com o autor ou trocar os modelos antes de distribuir |

As peças de fachada (art/fachadas), os marcos (art/marcos) e os personagens (art/gente) são do próprio projeto. As peças usam como grão texturas CC0 daquele catálogo.
