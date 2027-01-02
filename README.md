# TRAMPO · Start

Godot 4.8 stable, GDScript, Mobile, landscape 1280×720 com expansão e margens da área segura. A fonte oficial de requisitos é o [GDD 3.0](docs/TRAMPO_GDD_v3.0.md), e este trecho cobre a seção 25. Game agora inclui o trecho experimental e os quatro veículos.

## Rodar no Mac

Neste workspace a engine arm64 está em `.tools/Godot.app` e a extensão já está instalada. No Terminal, na raiz, rode `tools/godot` para jogar ou `tools/godot --editor` para editar e iniciar com F5.

Em outro checkout, instale [Godot 4.8](https://github.com/godotengine/godot/releases/tag/4.8-stable), defina `export GODOT=/Applications/Godot.app/Contents/MacOS/Godot` e rode `tools/install_sqlite.sh`. O instalador verifica o SHA-256 do pacote fixado antes de extrair. O [godot-sqlite 4.9](https://github.com/2shady4u/godot-sqlite/releases/tag/v4.9) é MIT, publicado em agosto de 2026, requer Godot ≥4.7 e registra SQLite via GDExtension. Preserve addons/godot-sqlite/LICENSE.md na distribuição. A engine e os binários da extensão ficam fora do Git.

```sh
tools/godot --headless --import
tools/godot --headless -s tests/start.gd
tools/godot --headless -s tests/start.gd -- --production
```

O modo editor debug usa fixtures locais, plataforma Android simulada e perfil local-test. Fica identificado na tela. No Android, somente builds debug com a feature trampo_local habilitam esse modo. O preset Android Local é exclusivo para testes. Para recompilar use `tools/godot --headless --export-debug "Android Local" build/trampo-debug.apk` após criar build/. Mantenha a importação das imagens de fixtures como Keep para preservar os bytes. Para verificar o bloqueio no Mac use `tools/godot -- --production`. Sem bucket configurado a tentativa falha. macOS não é plataforma de distribuição. O segundo teste de produção pressupõe bucket vazio. Não disponibilize tests/ e fixtures/ em builds.

## Inicialização e dados

- scenes/loading.tscn inicia services/bootstrap.gd. As quatro etapas com pesos iguais são abertura/migração, manifesto, conteúdo e sincronização aplicável. O progresso de conteúdo conta itens validados. O roteador só libera Home após sucesso. Play abre Game e Voltar retorna à Home.
- localization/messages.json contém as três traduções e fallback en. O código de idioma pt seleciona pt-BR. A chave remota opcional play.en, play.pt-BR ou play.es substitui o botão correspondente.
- data/001.sql cria o esquema SQLite em transação. Aumentar user_version com migrações incrementais sem apagar perfis. user://demo_ e user://live_ isolam ambientes. A maior revisão confirmada é a ativa. O índice é um snapshot completo por revisão. Remoções saem do índice ativo, com histórico e objetos anteriores retidos para recuperação. Ainda não há coleta de arquivos órfãos.
- Cada objeto é gravado em .part, verificado e renomeado pelo hash. O próximo arranque revalida o arquivo e reaproveita objetos completos, inclusive de uma tentativa interrompida. Objetos incompletos reiniciam do zero. Sem manifesto válido, mesmo um cache íntegro não libera acesso.
- tests/start.gd usa bancos SQLite separados para simular mudanças, erro de rede, corrupção e interrupção. Verifica também navegação e deduplicação da fila. Não testa pagamentos nem sincronização com servidor.

## Publicar uma revisão

Use [fixtures/manifest.json](fixtures/manifest.json) como exemplo local. Em services/environment.gd configure BUCKET com o nome exato do bucket, sem gs://, e BUILD com o inteiro do pacote. Preencha store com os links oficiais reais nos formatos aceitos por services/manifest_service.gd. Strings vazias servem apenas para o exemplo. O cliente consulta manifest.json por HTTPS no host fixo do Firebase Storage, sem redirecionamentos. Não há SDK Firebase embutido. Valide o endpoint e as regras em homologação.

1. Publique o build nas duas lojas, confirme disponibilidade por região, só então ajuste min_build e max_build inclusivos. Mantenha links válidos mesmo para builds bloqueados.
2. Use schema_version 1, season_id estável e manifest_version inteiro crescente global, inclusive ao trocar de temporada. Nunca edite uma revisão publicada. Para reverter publique outra revisão maior. Liste todos os itens e declare IDs retirados em removals.
3. Publique primeiro os objetos imutáveis. Separe cada chave por idioma em text/{en,pt-BR,es}/nome_v1.txt. Use ui/nome_v1.png e catalog/nome_v1.json (objeto JSON) para imagens e catálogos. Nomes simples minúsculos, dígitos, hífen ou sublinhado. Mantenha id, aumente version ao alterar bytes, atualize path, size em bytes e sha256 hexadecimal minúsculo. Limites de 8 MiB por objeto e 1 MiB por manifesto.
4. Confirme os hashes com `shasum -a 256 arquivo`. Publique manifest.json por último com Cache-Control no-store. Teste instalação limpa, upgrade, modo avião, retomada e encaminhamento às lojas. Não distribua código, cenas, mecânicas ou mundo pelo Storage. Preços monetários vêm das lojas.

## Firebase e identidade

Em bucket dedicado, permita somente leitura pública dos objetos de distribuição necessários e negue listagem e escrita de clientes. Restrinja publicação via IAM ao processo autorizado. Nenhuma credencial administrativa no app. Se exigir acesso autenticado, implementar o transporte de tokens antes de habilitar. Consulte [downloads do Storage](https://firebase.google.com/docs/storage/web/download-files).

A identidade de produção permanece indefinida. Sem UID não existem operações aplicáveis. O adaptador local enfileira uma intenção por (uid, op), sem atribuir recompensas. Para integrar [Firestore via HTTPS](https://firebase.google.com/docs/firestore/use-rest-api), substitua identity.gd e sync_service.gd após aprovação da autenticação. Negue acesso por padrão, valide UID no backend, restrinja cada usuário aos próprios dados, valide campos e revisões. Aplique operação e recibo idempotente na mesma transação de servidor, com horário de servidor. Confirme antes de remover da fila. Apenas backend concede saldo, compras ou desbloqueios. Estado de partida fica fora desse fluxo.

## Exportação a validar

Instale templates 4.8 stable correspondentes. Em Projeto → Exportar crie presets Android e iOS. Inclua os recursos do projeto e adicione `data/*.sql,localization/*.json` aos filtros de arquivos não reconhecidos. Exclua tests/*, fixtures/* e tools/*. Use identificadores, certificados e números de build oficiais fornecidos pelo responsável.

- Android arm64-v8a com SDK e JDK configurados, permissão INTERNET, APK de teste e AAB assinado para loja. Confira libgdsqlite no pacote.
- iOS arm64 com Xcode, Team e provisioning válidos. Exporte o projeto Xcode, confira os XCFrameworks gdsqlite e godot-cpp e assine no Xcode.
- Em cada aparelho confira landscape, recortes, toque, idiomas, abertura SQLite, persistência após matar o processo, bloqueio offline mesmo após sucesso, retry, hash inválido e troca de temporada. Confirme que não aparece a marca de teste. Os binários arm64 foram identificados no pacote da extensão. APK debug instalado no Galaxy S10. SQLite, Home, Jogar e Voltar verificados. Firebase, release e iOS permanecem sem validação.

## Malha viária

A cidade nasce de um grafo. Primeiro vêm os cruzamentos e as ligações entre eles, depois as alturas, e só então o asfalto. Cada etapa é conferida antes da seguinte, e um erro para tudo:

```sh
tools/godot --headless -s tools/roads.gd                  # cerca de 20 s
tools/godot --headless -s tools/roads.gd -- --only-graph  # só o grafo, 1 s
tools/godot --headless -s tools/streets.gd -- --force     # sempre depois, ver "Contato entre mapa e trânsito"
```

| Etapa | Arquivo em world/roads | O que faz |
|---|---|---|
| Ruas | atlas.gd | A única tabela feita à mão: nome, categoria, pontos por onde passa, túneis e viadutos, limites de cada categoria |
| Grafo | planner.gd, network.gd | Acha os cruzamentos, divide as ruas em trechos e guarda nós e ligações |
| Alturas | dem.gd, relief.gd, altimetry.gd | Parte da elevação real e ajusta terreno e ruas juntos, dentro do limite de subida de cada categoria |
| Malha | paving.gd, tiling.gd | Uma única superfície contínua de pista, calçada e quadra, mais rampas, túneis e viadutos |
| Massas | massing.gd | Decide o que é prédio e o que fica aberto em cada quarteirão, e divide a massa em prédios que compartilham a parede |
| Volumes | volumes.gd | Casca contínua de colisão (separada do desenho), fileira fechada no lado de fora e horizonte |
| Arquitetura | fronts.gd, landmarks.gd | Desenho dos prédios: peças de fachada por região, lojas, toldos, letreiros, coberturas e os 18 marcos |
| Praças | gardens.gd | Caminhos, largo e canteiros. Grava gardens.png, que o chão lê, e diz a grounds.gd por onde as pessoas andam |
| Validação | validator.gd | RoadNetworkValidator: grafo, alturas, malha e, com o jogo aberto, a física |
| Arquivos | network.res, sectors/, horizon.res, paint.res | O que o jogo carrega: nada é calculado no celular |

Para mudar uma rua, altere atlas.gd e rode os comandos acima. Não edite os arquivos .res. Trânsito, pedestres, minimapa, áudio, rotas de trabalho e modo de inspeção leem o mesmo network.res.

Para refazer tudo depois de mexer em ruas, prédios ou praças, nesta ordem (cerca de 35 s):

```sh
tools/godot --headless -s tools/roads.gd
```

```sh
tools/godot --headless --import
```

```sh
tools/godot --headless -s tools/streets.gd -- --force
```

```sh
tools/godot --headless -s tools/gataki/paving.gd
```

```sh
tools/godot --headless -s tools/view.gd -- --force
```

```sh
tools/godot --headless --import
```

### Fachadas, marcos e praças

- **Peças** (art/fachadas/src): kit.py pinta 35 peças de 512 px com relevo, e paint.py é o pincel. Sem argumentos, grava as folhas do jogo em world/materials/facades (cerca de 1 min). Com `-- folha saida.png nomes...`, só uma prancha para olhar. A ordem de PIECES é a mesma da lista no começo de fronts.gd.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/fachadas/src/kit.py
```

- **Que peça vai onde:** as tabelas de cada região ficam no começo de world/roads/fronts.gd, com o peso de cada peça por altura do prédio. Tudo é sorteado com semente fixa, então a cidade sai sempre igual.
- **Estação da Luz** (world/luz): desenhada pelo próprio jogo, sobre um lote livre (OPEN_SITES, FORECOURTS e DRAWN em world/city_plan.gd): prédio com torre de 50 m, gare de 39 m de vão sobre três vias, linha a céu aberto, uma boca de túnel em cada ponta e um trem repetido nas três vias (train.gd). Os passageiros das plataformas, bancos e passarela (people.gd) são os mesmos personagens das ruas. O carro só chega até a calçada da frente.
- **Marcos** (art/marcos): um .json por marco, exportado dos modelos de art/sp02 por art/marcos/src/export.py. WHO, em world/roads/landmarks.gd, diz para onde cada um olha e a sua altura. Os de OPEN_SITES, em world/city_plan.gd, ficam direto no chão, e o carro anda entre os pilares: landmarks.gd junta as peças do modelo que estão na altura do carro e cria um colisor para cada grupo.
- **Detalhes:** toldos, letreiros e varandas são uma malha à parte por setor, desenhada até DETAILS (world/city.gd) vezes o LOD do perfil: 170 m no Médio.
- **Longe:** tools/roads.gd também grava tools/masses.res, os prédios com poucas faces que tools/view.gd usa na cidade distante. Não vai para o jogo.

- **Tamanho:** 2.000.000 m², um quadrado de 1.414,21 m de lado com limites em ±707,10678 m, 1 unidade por metro, X para leste, Z para sul. O ponto (0, 0) é o meio da Praça da Sé, e a Avenida Paulista é a margem sul. PLAYABLE_BOUNDS, em world/city_plan.gd, é a referência única.
- **Escala:** o norte foi girado 43° e as distâncias entre os lugares foram encurtadas. Ruas, calçadas, prédios e veículos continuam no tamanho de antes: o mapa diminuiu porque perdeu ruas e quarteirões, sem escala global.
- **Praça da Sé:** START_AREA reserva 80 × 76 m livres no centro para a largada circular dos dez carros. A suíte `map` confere a área, o centro, os 20 marcos prioritários, essa reserva e as saídas da praça.
- **Inspeção:** nas builds debug, abra a pausa, toque em Mapa e depois em Malha. Cada toque passa para o modo seguinte: a malha sobre a cidade, a colisão, a planta, a classificação das vias, o mapa de elevações e desligado. Na malha e na planta, verde é válido, vermelho é erro ou trecho desconectado, amarelo é revisão, azul é elevado, roxo é subterrâneo e as setas são mão única. A classificação dá uma cor a cada categoria e uma forma a cada tipo de nó. As elevações têm curvas de nível a cada 5 m e a marca das ladeiras com salto. De perto, nos cruzamentos, a linha branca é o lugar da faixa de pedestres, o ponto vermelho é a parada e o amarelo, o semáforo.
- **Dados da malha:** network.res guarda vias, nós e trechos com número próprio, mais a curvatura, as altitudes, as densidades previstas e, em cada chegada de rua a um cruzamento, os pontos de referência (`arms`). A lista completa está no começo de network.gd. As densidades, a parada e o semáforo são só dados: nada os usa ainda.
- **Ladeiras com salto:** a lista BROWS, em atlas.gd, diz quais ladeiras terminam em quebra no cruzamento de cima. São seis. Todas as outras são arredondadas.
- **Testes:** `tests/run.sh roads` confere o grafo e lança raios em toda a malha, e também estraga a rede de propósito para provar que cada defeito é encontrado. `roads_drive1`, `roads_drive2` e `roads_turns` dirigem o hatch por todas as ruas, pelo circuito periférico e por percursos sorteados. `roads_jumps` sobe e desce as seis ladeiras com salto, com os quatro veículos, com e sem nitro. `roads_edge` joga 16 carros com nitro contra a borda da cidade: ninguém pode sair.
- **Nível:** `tests/run.sh level level_steps` mede a cidade pronta, sem confiar no grafo nem no validador. Percorre cada rua em duas faixas e procura ruas sem saída, degraus a partir de 2 cm (ao longo e de través da pista, entre uma rua e outra, nas calçadas), objetos com um canto do pé acima ou abaixo do chão, copas atravessando um tabuleiro, pedestres e trânsito fora do nível e paredes que não chegam ao solo. **Pendência conhecida:** `level` reprova por 45 pontos de 89.952, nas pontas de três viadutos, onde o trânsito anda até 9 cm acima ou abaixo da pista. O tabuleiro inclina de lado e streets.res guarda só a altura do meio.
- **Quarteirões:** `tests/run.sh blocks blocks_scrape1 blocks_scrape2 blocks_scrape3 blocks_corners blocks_visits` procura aberturas não planejadas, frestas com menos de 5 m, buracos em fachadas e telhados e diferença entre o que se vê e o que se toca. Depois raspa o hatch em todas as fachadas e o enfia nos cantos internos: ele não pode parar nem ficar preso. `blocks_visits` dirige da rua até cada ponto turístico e volta, e empurra o carro para baixo do asfalto para ver se ele volta. Uma passagem aberta de propósito entra na lista PASSAGES, em atlas.gd.
- **Limites:** as tolerâncias ficam no começo de validator.gd e os limites de subida, em atlas.gd.

Ruas: © colaboradores do [OpenStreetMap](https://www.openstreetmap.org/copyright), licença ODbL. Elevação: Copernicus DEM, pela [Open-Meteo](https://open-meteo.com), licença CC BY 4.0. As duas atribuições precisam aparecer nos créditos do jogo.

## Mundo aberto · setores, níveis de detalhe e perfis gráficos

A cidade existe inteira, mas cada aparelho só guarda e desenha o que precisa. Nada disso muda a partida: veículos, pessoas, obstáculos, física e regras são iguais em todos os perfis.

| Técnica | Arquivo | O que faz |
|---|---|---|
| Setores | world/view/stream.gd | Guarda na memória os setores a 300 m de cada jogador e os completos até a distância do perfil. Só os que estão a 280 m entram na física, igual em todos os perfis. Pede com 4 s de antecedência o que está no caminho, em segundo plano, atende primeiro o que precisa ser sólido e solta um setor por vez depois de 70 m de folga |
| Cidade distante | world/view/distance.gd, distance.res, ground.png | Uma malha simplificada por setor, sempre na memória. Os prédios usam o mesmo material de perto e o chão vem pintado, com a cor média das texturas das ruas, em 1 px por metro. Aparece onde o setor completo não está ou já não faz diferença |
| Oclusão | distance.res | Ocludores feitos das paredes dos prédios e dos túneis, 60 cm para dentro. A engine descarta o que está atrás |
| Níveis de detalhe | world/view/ranges.tres | Distâncias por categoria: prédio, veículo, pessoa, animal, árvore, poste, objeto pequeno e pedaço. Nos veículos a troca é o LOD de malha da própria engine |
| Repetidos | world/view/scatter.gd | Postes, árvores e semáforos distantes em um MultiMesh por tipo e por setor. O lugar de quem tem corpo físico ou foi quebrado fica vazio |
| Materiais | world/materials/city_*.gdshader, props_textured.gdshader | Três materiais para ruas, prédios e objetos, compartilhados pela cidade inteira. Cada pixel lê só as texturas da sua superfície |
| Sombras | world/view/quality.gd, shades.gd | Sombra real até a distância do perfil. Além dela, cada veículo tem uma sombra simples |
| Simulação | world/tiers.gd | Trânsito completo até 40 m do jogador mais próximo, a cada 2 passos até 110 m e a cada 6 além disso. Pergunta só a distância, nunca o que está na tela |
| Destruição | world/ruins.gd | Registro do que foi quebrado: lugar, setor, estado e revisão. É o que os jogadores vão compartilhar pela rede |

**Sempre que o mapa mudar**, refaça a cidade distante por último, depois de roads.gd e streets.gd. O mesmo vale quando mudarem as texturas ou o shader das ruas (city_roads.gdshader), porque o chão distante é pintado com as cores deles. O jogo avisa no log quando o arquivo está velho:

```sh
tools/godot --headless -s tools/view.gd
tools/godot --headless --import   # sem isto, a vista de longe continua com o chão antigo
```

### Visual

world/scenery.gd põe por cima dos setores a luz e o céu, as calçadas de ondas, o guarda-corpo dos viadutos no lugar do muro (a colisão continua a mesma) e as árvores e palmeiras. O lugar das árvores fica em art/vegetacao/scenery.res, e o servidor usa o mesmo arquivo para os troncos. Depois de mudar o mapa ou a flora:

```sh
tools/godot --headless -s tools/scenery.gd
```

### Carrinhos de açaí e cachorro-quente

São 20 nas calçadas. Cada elemento é um objeto em art/carrinhos/*.glb, gerado por `art/carrinhos/src/carrinhos.py` (Blender). Parado, o carrinho é uma malha só; na batida, cada elemento voa sozinho (world/carrinhos/carts.gd e world/breakable_props.gd). Os lugares ficam em world/carrinhos/layout.gd: depois de mudar o mapa, rode `tools/godot --headless -s tools/carrinhos.gd`. O teste é `tools/godot --headless -s tests/carrinhos.gd`.

### Parque Ibirapuera

As três quadras do canto leste viraram uma só (a Rua do Lavapés e a Rua Conselheiro Furtado terminam antes dela). world/ibirapuera/layout.gd tem o plano (lago, alamedas, construções, árvores e portões) e park.gd desenha e põe as colisões: grade com 38 portões abertos, lago cercado (não há física de água), Oca, Auditório, marquise, obelisco, ponte decorativa, fonte, cisnes e ciclovia. O carro anda pelo parque todo; só não entra no lago.

### Praça e Catedral da Sé

A escadaria da catedral começa no nível da rua (AT_STREET em world/roads/landmarks.gd), e o terreno sobe para os fundos até quase o piso da igreja. Ela é o marco art/marcos/se.json, gerado por `python3 art/marcos/src/se.py` (depois, `tools/godot --headless -s tools/roads.gd`). A praça fica em world/se: layout.gd tem o lugar de cada palmeira, canteiro, árvore, poste, banco e carrinho; square.gd desenha tudo e cria os colisores; o piso rosa-lilás e a rosa dos ventos são do city_roads.gdshader. Mudou um lugar no layout? Rode tools/streets.gd (`-- --force`) e tools/flora.gd. `tools/flora.gd -- --replant` refaz os lugares da vegetação sem precisar do Blender.

### Perfis

O botão Gráficos, em Configurações, alterna entre Baixo, Médio, Alto e Ultra e guarda a escolha no aparelho. Cada perfil é um arquivo em world/view/profiles, editável no inspetor, e cada linha dele vale sozinha:

| | Baixo | Médio | Alto | Ultra |
|---|---|---|---|---|
| Resolução interna (parte de cada lado da tela) | 60% | 75% | 90% | 100% |
| Distância de desenho da cidade | 1000 m | 1300 m | 1600 m | 2400 m |
| Setor completo até | 260 m | 320 m | 400 m | 520 m |
| Multiplicador das distâncias de LOD | 0,7 | 0,85 | 1 | 1,3 |
| Maior textura | 512 px | 1024 px | 2048 px | 2048 px |
| Filtro anisotrópico | não | não | 2x | 4x |
| Sombra real até | só a sombra simples | 50 m | 80 m | 110 m |
| Mapa de sombra e divisões | – | 1024 px, 1, duras | 2048 px, 2, duras | 4096 px, 2, suaves |
| Reflexos | nenhum | nenhum | céu desfocado | céu mais nítido |
| Partículas | 40% | 70% | 100% | 100% |
| Decoração distante | 60% até 220 m | 80% até 300 m | 100% até 400 m | 100% até 560 m |
| Atmosfera | névoa simples | névoa simples | névoa com a cor do céu | névoa com a cor do céu e brilho do sol |

world/view/profile.gd explica cada campo. O alcance de veículos (215 m), pessoas (115 m) e obstáculos com corpo (100 m) não está nos perfis porque daria vantagem a quem vê mais longe. A suíte view_play joga a mesma partida no Baixo e no Ultra e compara a posição de cada veículo e pessoa.

### Ritmo de quadros e memória

world/view/pace.gd mantém 60 quadros por segundo ou, quando o aparelho não sustenta, 30 constantes. Os tempos estão no começo do arquivo. A física dá 60 passos por segundo, e um aparelho lento dá vários por imagem. O que não precisa de todos eles é feito uma vez por imagem, para a lentidão não se alimentar dela mesma: pedestres, som, veículos a mais de 30 m e a suspensão dos adversários. Destroços parados são examinados a cada 8 passos. Quando o iOS avisa que falta memória, stream.gd solta os setores que não são necessários. `tests/run.sh view_steady` confere os dois e também que uma partida depois da outra não deixa nada na memória.

### Diagnóstico

Em builds debug, o menu de pausa liga o contador de FPS, que aparece embaixo do minimapa. Um toque abre o painel com tempo de quadro (médio, 95% e pior), meta de quadros, travadas acima de 50 ms, CPU, GPU, chamadas, primitivas, objetos, setores, níveis de detalhe, memória com pico, corpos ativos, pares de colisão e sons. O segundo botão troca o perfil na hora, para comparar o mesmo lugar.

### Medir uma técnica

`tests/phone.sh bench` dirige sempre igual por nove lugares pesados (Paulista, centro estreito, cruzamento, túnel, viaduto, ponto alto, nitro, batidas em série e giro de câmera). BENCH escolhe lugares e variantes. Uma variante tira ou devolve uma técnica (a lista está em change(), em tests/bench.gd), e os nomes dos perfis também servem:

```sh
BENCH="paulista centro @base @unoccluded @whole @lodless @foursplits @low @ultra" tests/phone.sh bench
```

Sem o celular, a mesma medição roda no Mac, e só compara uma versão com a outra:

```sh
tools/godot --disable-vsync --resolution 1520x720 -s tests/bench.gd -- paulista centro @base
```

A frequência da GPU do S10 sobe e desce sozinha. Por isso compare a coluna mcycles, que é o trabalho de verdade, e repita @base no começo e no fim. A frequência só pode ser lida pelo cabo: phone.sh a copia para o jogo enquanto mede.

As suítes `view` (setores com nitro em tempo real), `view_look` (compara a imagem com e sem oclusão e procura buracos na cidade) e `view_play` (perfis, trânsito fora da vista, mesma partida em perfis diferentes, destruição e pedaços) conferem o resto.

## Fase 1 · direção arcade

| Parte | Arquivo |
|---|---|
| Fichas dos quatro veículos: carga, massa, velocidade, aceleração, freio, agilidade, medidas e cor | world/vehicles/*.tres (campos em world/vehicle.gd) |
| Controlador, igual para todos: direção, derrapagem, nitro, saltos, suspensão visual | world/car.gd |
| Como cada categoria do trânsito responde a uma batida | world/impacts/*.tres (campos em world/impact.gd) |
| Ponto e direção do contato | Blow, em world/traffic_body.gd |
| Batida entre jogadores: quem é arremessado e quanto | net/clash.gd; a reação do carro é `reel`, em world/car.gd |
| Vibração conforme o peso do que foi batido | `grip`, em world/tour.gd |
| Lascas, poeira e fumaça | world/sparks.gd |
| Garagem e escolha guardada no aparelho | scenes/garage.gd, services/preferences.gd |

`tests/run.sh vehicles impacts clash garage` mede as fichas em piso plano, bate cada veículo em cada alvo, bate jogador em jogador ao lado da mesma batida num NPC e sai de casa com os quatro. Para ver as tabelas, com outro veículo se quiser:

```sh
tools/godot --headless --fixed-fps 60 -s tests/vehicles.gd
```

```sh
tools/godot --headless --fixed-fps 60 -s tests/impacts.gd -- van
```

Ao entrar na pista, o carro acelera gradualmente até o limite. Segure Freio para desacelerar ou parar. Mantenha Freio por 0,5 s após parar para dar ré até 25,2 km/h. Solte para parar a ré e retomar a aceleração. Dirija pelas setas. Freio com uma seta acima de 8 m/s inicia a derrapagem. Nitro eleva a velocidade máxima em 30% por 5 segundos e recarrega nos 30 seguintes. Reiniciar reposiciona o carro. No teclado use ←, →, ↓, espaço, P e R. A rampa amarela fica na reta externa em z positivo, no sentido de x crescente, fora das rotas automáticas.

Protótipo em CharacterBody3D com uma cápsula deitada, aderência lateral variável e câmera de perseguição. O modelo visual é provisório. Execute `tools/godot --headless --fixed-fps 60 -s tests/drive.gd` para validar velocidade, freio, nitro, derrapagem, salto, aterrissagem e saída da barreira.

### Controles e configurações

A ordem dos botões nos dois layouts está em scenes/controls.gd, e o jogo e o desenho da tela de configurações (scenes/settings.gd) leem a mesma tabela. O toque é tratado em scenes/game.gd. As escolhas do jogador ficam em `user://preferences.cfg`, e os testes usam outro arquivo. `tests/run.sh controls` confere tudo com toques simulados.

### Tela da partida

scenes/game.gd monta a tela e trata os toques. Cada parte é um arquivo em scenes:

| Arquivo | Parte |
|---|---|
| edges.gd | Margem de 20 pixels, câmera, entalhe e faixa de gestos |
| minimap.gd e whereabouts.gd | Mapa e nome do lugar |
| clock.gd e ranking.gd | Tempo e classificação, lidos de net/client.gd e net/desk.gd |
| dash.gd e dash.gdshader | Velocidade e nitro |
| jobs.gd | Ofertas, serviço atual e seta |
| menu.gd | Pausa e ferramentas de desenvolvimento |

As ferramentas somem no export de lançamento e com `-- --production`. `tests/run.sh hud hud_public` confere posições em quatro telas, três idiomas e três recortes, os nomes de todas as ruas, o nitro, o ranking, o relógio e o menu.

### Minimapa

scenes/minimap.gd mostra, no canto superior esquerdo, só as ruas em volta do carro, em cinza-claro transparente dentro de um círculo de 150 m de raio. O mapa gira com a câmera, que segue o carro, e a seta mostra o quanto o carro está de lado numa derrapagem. As ruas vêm de world/roads/network.res, a mesma rede que constrói a cidade, então uma mudança no mapa aparece nele sem nenhum passo extra. Tamanho, alcance, cores e largura das ruas são as constantes do começo do arquivo. Na vista aérea ele some. Um N na borda aponta o norte. Um círculo marca a coleta e um losango, a entrega, presos à borda quando estão longe. Em rede, uma seta colorida mostra cada adversário.

A cidade inteira é desenhada uma vez numa textura de 1 px por metro, e minimap.gdshader recorta e gira o trecho. No Galaxy S10 a taxa foi a mesma com e sem ele. `tests/run.sh minimap` confere ruas, giro e posição na tela. Com janela, o teste também compara os pixels com as ruas da cidade:

```sh
tools/godot --windowed --resolution 1280x720 -s tests/minimap.gd
```

## Fase 2 · trânsito, colisões e objetos quebráveis

Jogar ativa até 60 veículos (motos, carros, vans, caminhões e ônibus, parte deles estacionada) nas ruas reais do mapa, túneis e viadutos inclusive. São menos onde as ruas em volta são calmas. Eles acompanham o jogador: quem fica para trás sai de cena fora da vista e volta mais à frente, também fora da vista. O passeio Rota oculta o trânsito para inspecionar a geometria. Os veículos são volumes de teste sem ocupantes.

- **Ruas** (world/streets.gd, streets.res): faixas por sentido, conversões, semáforos, calçadas, travessias e lugares para objetos, calculados a partir das tabelas do mapa e conferidos contra as paredes de verdade.
- **Trânsito** (world/flow.gd, signals.gd): cada veículo decide a cada 6 passos de física, a cada 18 além de 40 m do jogador e a cada 36 além de 110 m. Freia para o jogador, para destroços e para quem cruza, contorna obstáculo parado quando a faixa ao lado permite e só entra no cruzamento se houver espaço para sair. Quem espera demais por uma conversão escolhe outra. Ônibus e caminhões só fazem as conversões em que cabem, o que tools/streets.gd calcula e guarda.
- **Regiões** (world/roads/atlas.gd): DENSITIES e CROWDED dão o peso de cada tipo de via e as exceções, PACES e SLOW, a velocidade. SPACING em world/traffic.gd é quantos metros de faixa de avenida cabem a cada veículo. Depois de mudar os pesos ou as velocidades, refaça streets.res.
- **Colisões** (world/traffic_body.gd): o primeiro contato tira o veículo da faixa e o entrega à física. A partir daí ele é empurrado conforme a massa e nunca age como parede. Preso entre destroços que não cedem, o carro encosta com a força de quem anda a passo, o velocímetro mostra zero e a ré funciona. A 24 m/s, moto e carro quase não freiam o hatch, a van tira um quarto da velocidade e o caminhão, dois terços. Raspar não tira quase nada.
- **Objetos** (world/traffic.gd): cones, cavaletes, postes, árvores, carrinhos, semáforos, lixeiras, caixotes de feira, bancos, placas, vasos, orelhões e barracas de camelô ocupam os lugares calculados perto do jogador. São 7.659 no mapa, cerca de um a cada quatro metros de calçada. Cones e lixeiras se deslocam. Os demais trocam o modelo intacto por duas a quatro partes prontas. Acima de 45 partes ou de 4 quebras no mesmo passo, tombam inteiros. Além de 75 m, cada objeto vira um painel plano feito das mesmas caixas.
- **Retorno:** veículos após 5 s (1 s quando há mais de PILE deles por jogador) e objetos após 30 s fora da visão, sempre a mais de 40 m do jogador e com o lugar livre. Longe dali o lugar continua vazio, e o objeto só volta depois de 30 s sem jogador a menos de 60 m e fora da vista. Pedaços param de se mover após 20 s ou a mais de 120 m. Reiniciar recompõe tudo.
- **Quantidades:** VEHICLES e STOCK em world/traffic.gd, WALKERS, TALKS, STALLS, CATS, FLOCKS e as demais em world/crowd/crowd.gd. São as mesmas em todos os perfis gráficos, porque mudam a partida.
- **Camadas:** 1 cenário, 2 trânsito e objetos intactos, 4 jogador, 8 partes quebradas, 16 veículos batidos.

### Contato entre mapa e trânsito

Trânsito, objetos e pedestres não têm posições próprias. world/surveyor.gd lê a rede de world/roads/network.res, mede cada faixa e calçada contra a colisão da cidade e guarda o resultado em world/streets.res, porque medir tudo no celular demoraria demais. A altura vem do chão sólido (world/soil.gd), que só aceita a superfície do nível da rua: tabuleiros, muros e o fundo das valas não contam como chão. Túneis e viadutos têm a altura da pista guardada em streets.res, faixa por faixa. Postes, árvores e semáforos ficam na vertical, com o pé enterrado até o canto mais baixo; carrinhos, barreiras e cones acompanham a ladeira. Nada é colocado onde não há altura livre, e a calçada é fechada sob um tabuleiro baixo demais.

**Sempre que o mapa mudar**, refaça o arquivo:

```sh
tools/godot --headless -s tools/streets.gd -- --force
tests/run.sh streets flow flow_odd flow60 flow60_odd life life_east
```

A suíte streets reprova se o arquivo estiver velho em relação à rede, se alguma faixa, conversão ou calçada passar por dentro de uma parede ou se um trecho ficar sem saída. Onde algo sólido fecha a rua, o trânsito termina no cruzamento anterior.

### Testes e medição

Os testes rodam no celular ligado por USB, dentro do mesmo app em que se joga:

```sh
tools/godot --headless --export-debug "Android Local" build/trampo-debug.apk
adb install --no-streaming -r build/trampo-debug.apk
tests/phone.sh
```

`tests/phone.sh` roda uma suíte depois da outra. Passe nomes para rodar só algumas, como `tests/phone.sh chaos flow`, e use `VERBOSE=1` para ver cada verificação. `REAL=1` desenha a cidade em tempo real, para assistir a uma suíte ou medir o desempenho. `tests/phone.sh views` tira fotos da malha no próprio aparelho e as traz para build/views, fora do git. O script deixa no app o arquivo `user://tests.cfg`, que diz qual suíte abrir. O app apaga o arquivo assim que abre (tests/phone.gd), então na abertura seguinte é o jogo normal. As suítes de física andam em passos de 1/60 s tão rápido quanto o aparelho consegue e sem desenhar a cidade. Só o preset Android Local lê esse arquivo e leva a pasta tests/.

`tests/run.sh` roda as mesmas suítes no computador, todas ao mesmo tempo, com limite de 75 s por padrão. As simulações de partida local e de sala em rede têm limites maiores para incluir a coleta, a entrega e o resultado.

Builds debug imprimem uma linha `[perf]` a cada 5 s (`adb logcat -s godot:V`). `car`, `traffic` e `crowd` são milissegundos por passo da partida, e `x` é quantos passos cada quadro teve. O que serve só para ver ou ouvir deve rodar uma vez por quadro, em `_process`, porque um aparelho lento repete o passo 2 ou 3 vezes. No Galaxy S10, com trânsito, pedestres e texturas, o perfil Médio fica perto de 31 FPS e o Baixo, de 38, no percurso de `bench`. Jogando com o aparelho aquecido, o Médio ficou entre 23 e 26. Essas taxas são do mapa anterior, de 4 km² e com o dobro de veículos e pessoas, e precisam ser medidas de novo no aparelho. As medições completas estão na seção 20.5 do GDD. O modo auto_fps do Android travava o jogo em 30 e chegava a 20, por isso project.godot usa swappy_mode=0. Cada combinação nova de opções de material é outro shader e aumenta o tempo de entrada no jogo, hoje de 4 a 6 s no S10 na primeira vez, com o botão mostrando que carrega, e quase imediato ao voltar.

## Partida em rede

Com `MATCHES` vazio em `services/environment.gd`, **Jogar** inicia uma corrida local e **Partida em rede** permite digitar e salvar o endereço de um servidor. O preset **Android Teste** gera `build/trampo-teste.apk` em modo release com o pacote separado `com.alienssyndicate.trampo.teste`. Ele pode ficar instalado junto do aplicativo principal.

Para jogar na mesma rede Wi-Fi, execute na raiz do projeto no Mac e mantenha o servidor aberto.

```sh
ipconfig getifaddr en0
tools/run_match_server.sh
```

No celular, abra **Partida em rede**, digite o IP que o Mac mostrou e toque em **Conectar**. A porta padrão é UDP 7777. Ao usar outra porta, inclua-a no endereço, como `192.168.0.10:7778`.

O servidor abre uma sala por vez. O primeiro jogador inicia a espera de até 90 segundos. Dez jogadores podem começar imediatamente. Nos últimos 12 segundos entram adversários automáticos, que cedem a vaga se outra pessoa chegar. Ao vencer o prazo, a sala completa as dez vagas. Com uma pessoa, o telefone assume a simulação com os nove nomes da sala. Com duas ou mais, a partida continua no servidor. Para testar uma partida dedicada com um jogador, use `SOLO=0 tools/run_match_server.sh`. O script também aceita `FILL`, `PLAYERS`, `MINUTES` e `PORT`.

O servidor sorteia as posições antes do carregamento. O trânsito comum espera fora da área de largada, de 18 m atrás da última fila até 45 m à frente da primeira. A área é liberada seis segundos depois da largada. Os adversários usam a mesma lógica localmente e no servidor. Eles seguem faixas, reduzem nas curvas e só recebem ao parar para a coleta e para a entrega.

| Arquivo em net/ | O que faz |
|---|---|
| match.gd, grid.gd | Estados da partida, lugares guardados, sorteio e as dez posições de largada |
| server.gd, host.gd | O servidor: relógio, conferência de cada carro, trânsito, batidas e objetos |
| client.gd, guest.gd | O aparelho: conexão, relógio do servidor, adversários, correções e o trânsito que segue o servidor |
| desk.gd | Os serviços: pedidos do aparelho e respostas do servidor |
| wire.gd, link.gd | Formato das mensagens e a ligação ENet, que também simula conexão ruim nos testes |

- **Mudou uma mensagem?** Aumente VERSION em wire.gd. Versões diferentes não jogam juntas.
- Para usar um servidor fixo, configure `MATCHES` com o endereço do servidor de partidas antes da exportação. **Jogar** passará a conectar diretamente a ele.
- Rode `tests/run.sh match pilot market local room net net_again` para verificar salas, direção, missões e rede. A suíte `net` abre um servidor e dez jogos ao mesmo tempo, com atraso e perda, e compara o que cada um viu. Entre eles há um que perde a conexão, um que abre o menu e dois que trapaceiam, e quatro perseguem os outros para bater. `tools/godot --headless -s tests/net.gd -- look` põe um dos dez numa janela e guarda fotos em build/net.
- **Com o celular:** `tests/phone.sh net` põe o aparelho ligado por USB na partida, pelo Wi-Fi, contra nove jogos no computador. Os dois precisam estar na mesma rede. `tests/phone.sh net_long` joga uma partida inteira, de dez minutos; com `REAL=1` mostra também as medições.

## Fase 3 · pedestres e animais

Entre 230 e 270 pessoas e animais de 20 tipos vivem nas calçadas em volta do jogador nas regiões centrais, e perto de 140 no extremo leste. Eles o acompanham pela cidade. Mais 14 esperam para ser passageiros e clientes: 16 tipos de pessoa (adultos, jovens, adolescentes, crianças, idosos e cadeirante), dois de cachorro, gato e pombo. Não há bebês. Os personagens são originais. A referência visual serviu só para proporção, roupas estampadas e textura pintada.

- **Rotina** (world/crowd/walks.gd): calçadas das quadras reais com quatro faixas, espera na esquina e travessia no sinal aberto para eles. Uma pessoa em cada dez passeia com um cachorro.
- **Ruas novas:** quem fica para trás reaparece perto do caminho do jogador, sempre fora da vista. Ninguém anda onde uma parede do mapa fecha a calçada.
- **Praças, 25 de Março e lojas** (world/grounds.gd, world/crowd/doorways.gd): grounds.gd calcula, fora do jogo, os caminhos das praças, dos marcos com área aberta e da pista da Rua 25 de Março, as portas de loja e os lugares movimentados, e guarda tudo em world/streets.res. Mudou o mapa? Rode `tools/godot --headless -s tools/streets.gd -- --force`.
- **Gestos:** celular, sacola, compra na banca, pulo, tropeço e queda. ANTICS, em crowd.gd, diz com que frequência cada um acontece. Só longe de veículos em movimento.
- **Percepção e fuga** (world/crowd/crowd.gd): cada um prevê o corredor do veículo, inclusive em curva, e sai para o lado quando ele chega a cerca de 2 m (REACT). Quem não está no caminho não reage. Pombos levantam voo, também com batidas e buzinas por perto, e o gato se esconde. Quem decide isso é a simulação, e não o som. As pessoas reclamam em balões (scenes/shouts.gd), nos três idiomas.
- **Última barreira:** ninguém é atropelado nem arremessado. Se não der tempo de sair, o veículo atravessa a pessoa sem contato: não freia, não desvia e não perde velocidade. Vale para o jogador, o trânsito, os veículos batidos e cada pedaço quebrado.
- **Desenho** (world/crowd/cast.gd, living.gdshader): um único shader com ossos, paletas e estampas em texturas e luz de anime (uma linha entre claro e sombra), um MultiMesh por tipo e distância. Quem está longe do perigo é simulado em passos longos e desenhado como deslize contínuo.

### Pilotos de moto

Toda moto em movimento leva um adulto do elenco (world/rider.gd), sem crianças, animais nem quem usa bengala, vassoura ou cadeira. Na batida ele se separa da moto, voa, rola, fica um pouco no chão e levanta. É só visual: não colide e não muda a partida. A posição sentada vem das medidas de tools/vehicles/motos.py e a queda vem do Mixamo (dive-roll, fall-over e getting-up). O resultado é world/crowd/rider.res; rode de novo sempre que cast.res mudar, com o Python do Blender:

```sh
/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 -I art/gente/src/rider.py build/vroid/elenco build/rider
tools/godot --headless -s art/gente/src/rider_importer.gd -- build/rider
```

### Refazer os personagens

Os modelos são gerados por código em art/gente/src, com o Blender em segundo plano. Boa parte dos movimentos das pessoas vem do Mixamo: os FBX ficam em art/gente/mixamo, fora do git por causa da licença, capture.py os lê e mocap.py os põe no esqueleto. Sem essa pasta, a geração usa só os movimentos feitos por código. art/gente/pranchas mostra cada tipo de frente, lado e costas. A ordem é desenho e modelo (cast.py, figure.py, wardrobe.py, animals.py), esqueleto e animações (motion.py, instinct.py), gravação (act.py), empacotamento (pack.py) e importação no Godot (importer.gd). O resultado são world/crowd/cast.res e world/crowd/pages.png. O pack.py grava pages.png na pasta de saída: copie para world/crowd e rode `tools/godot --headless --import`, senão a pintura sai trocada. Os olhos, o nariz e a boca são pintados em paint_head, em figure.py.

Os cães, gatos e o pombo vêm da coleção "animal collection" do Tripo (art/gente/tripo/animals.glb), com a forma e a textura dela, presos aos esqueletos do jogo. São 5 cães e 6 gatos (world/crowd/cast.gd, KIN) e um pombo só; o golden e as outras poses de pombo não são usados. O gato preto e branco anda como um cão; os outros, desenhados sentados, deitados ou espreguiçando, mexem a cabeça, as orelhas, o rabo e as patas. Os pombos andam juntos e levantam voo quando o jogador chega a 7 m; nas praças há 5 bandos de 30 (crowd.gd, PLAZAS e PLAZA_BIRDS). Depois de refazer cast.res pelo pack.py, ponha os animais de volta:

```
/Applications/Blender.app/Contents/MacOS/Blender -b -P art/gente/src/tripo_animals.py -- art/gente/tripo/animals.glb /tmp/animals
tools/godot --headless -s art/gente/src/tripo_importer.gd -- /tmp/animals
tools/godot --headless --import
```

As pessoas são modelos do VRoid Studio (projetos editáveis em art/gente/vroid). Para mudar uma, abra o .vroid, salve e exporte como VRM 0.0 com Materials em "Default" e nome trampo_<tipo>.vrm em build/vroid/vrm. art/gente/src/vroid.py converte o modelo para o formato do elenco (19 ossos, três níveis de detalhe, cores das tabelas, rosto com o desenho original) e põe nele os acessórios do cast.py:

```sh
blender --background --python art/gente/src/vroid.py -- police build/vroid/vrm/trampo_police.vrm build/vroid/elenco
blender --background --python art/gente/src/act.py -- bake build/vroid/elenco police
```

Os animais continuam saindo do one.py. Depois de montar todos na mesma pasta, rode pack.py e importer.gd como acima. Licença: os modelos usam as peças do próprio VRoid Studio, exportados com uso comercial permitido e redistribuição proibida.

Quatro pessoas são misturas de peças soltas (`MIXES` em art/gente/src/modular.py: corpo, cabelo, parte de cima, de baixo e sapato): bigman, bigwoman, neighbor e neighborwoman. Gere do mesmo jeito, passando a pasta dos VRM no lugar do arquivo: `... --python art/gente/src/vroid.py -- bigman build/vroid/vrm build/vroid/elenco`. A folha de texturas do pack.py (6 x 4) está cheia: outro tipo pede uma grade maior.

### Testes da multidão

tests/life.gd dirige o jogo de verdade por quatro regiões do mapa (Paulista, centro velho, Sé e Baixada) e confere se há trânsito e pessoas o tempo todo, se nada aparece nem some à vista e se ninguém anda no asfalto ou dentro de paredes. `SEED=7` muda o sorteio.

tests/places.gd põe o carro parado em cinco lugares e confere quem usa as praças, a pista da 25 de Março e as lojas, se ninguém está dentro de uma parede e se os pés não deslizam. Confere também as árvores e os bancos da Praça da Sé, plantados por grounds.gd nos canteiros.

tests/crowd.gd tenta atropelar de todas as formas da seção 23.3 do GDD: calçada, nitro, ré, zigue-zague, encurralar contra a parede, travessias, salto, destroços, veículos arremessados e perseguição. Reprova se alguém reage cedo demais, se não reage ou se uma pessoa muda a trajetória do veículo. A verificação usa as caixas reais dos objetos, sem reaproveitar a conta do jogo. Passe partes para rodar só algumas, `SEED=7` para outro sorteio e `DETAIL=1` para ver cada contato:

```sh
SEED=7 DETAIL=1 tools/godot --headless --fixed-fps 60 -s tests/crowd.gd -- chase debris
```

No Galaxy S10, antes das praças e das lojas, a multidão custava cerca de 1,5 a 2,7 ms por passo de física e o trânsito, de 1,7 a 4 ms; esse custo ainda não foi medido de novo em separado. Em 29/12/2026, com elas, passaram no aparelho crowd, crowd_cross, crowd_push, crowd_wreck, life, life_east, places, places_more e work, e a partida em rede ficou em 29,7 FPS.

## Fase 4 · trabalhos

Três empresas: 69 leva pessoas, iFome leva comida e Mercado Aberto leva caixas. As regras estão nas seções 16.1 a 16.4 do GDD.

| Arquivo | O que faz |
|---|---|
| work/market.gd | Gera as ofertas, decide quem fica com cada uma, confirma coleta e entrega e soma o dinheiro. Roda no servidor ou, sozinho, no aparelho |
| net/desk.gd | O mesmo balcão visto pelo aparelho numa partida em rede: pergunta ao servidor e recebe as respostas |
| work/shift.gd | O lado do motorista: pessoas, sacolas, caixas, rota e parada |
| work/routes.gd | Caminho pelas ruas |
| work/job.gd | Um serviço: valor, prazo, gorjeta e desconto por atraso |
| scenes/jobs.gd, scenes/results.gd | Cartões, seta, tarefa e dinheiro na tela, e a tabela do fim. O que têm em comum está em scenes/sheet.gd |

- **Oferta:** cada cartão mostra serviço, carga, valor, distância, origem e destino. Um toque aceita, mesmo com outro dedo na direção. No teclado, E aceita a mais antiga. Cada oferta fica no mesmo lugar da tela até sumir.
- **Caminho:** a seta segue as ruas na mão certa e só por conversões que o trânsito também faz. Quem dirige pode cortar caminho, e a rota se refaz.
- **Coleta e entrega:** pare a até 10 m do ponto, no mesmo nível e sem parede no meio. O carro espera as pessoas ou as caixas, por no máximo 8 s, e o trânsito deixa espaço para as portas.
- **Pagamento e prazo:** R$ 100 por quilômetro da rota, para as três empresas. Há 60 s para buscar. A entrega tem 10 s + 1 s a cada 12 m: até metade do tempo rende 10% de gorjeta, o atraso desconta até 50% e em 150% do prazo o serviço expira. Não há multa. Os números ficam no começo de work/job.gd, e a tabela está na seção 16.5 do GDD.
- **Fim da partida:** scenes/results.gd mostra a classificação. O desempate está em `standings`, em work/market.gd.
- **Pessoas:** passageiros e clientes são da mesma multidão, com as mesmas proteções. Só aparecem e somem fora da vista. Crianças não viajam sozinhas.

`tests/run.sh market work work_rides work_meals work_shift` confere a disputa entre dez motoristas, ofertas, rotas, tela nos três idiomas, embarque, caixas, pagamento e um motorista automático que só segue a seta no trânsito de verdade. A disputa pela rede está na suíte `net`.

## Áudio · efeitos sonoros e ambiência

Os sons ficam em audio/banco. Desde 29/12/2026 são gravações do Freesound com licença CC0, listadas em audio/CREDITOS_FREESOUND.md. Antes eram sintetizados por código em art/som/src. Não há música de fundo nem chamada de rede. O áudio só observa o jogo, depois de cada passo de física, e usa um sorteio próprio, por isso ligar ou desligar o som não muda uma partida.

- **Núcleo** (audio/sound.gd, catalog.gd): emissores reaproveitados, prioridade, limite por som e por distância, variações que não se repetem em seguida, atenuação, Doppler e abafamento atrás de paredes. As regras de cada família ficam em catalog.gd.
- **Canais** (default_bus_layout.tres): Vehicles, Tires, Nitro, Collisions, Destruction, Pedestrians, Passengers, Animals, Emergency, Environment, Weather, Interface e Events, sob o Master. Street recebe o que soa dentro da rua e ganha o eco de túneis e viadutos. Uma tela de opções só precisa de `set_volume(canal, 0 a 1)`, `volume(canal)` e `apply(dicionário)`.
- **Carro do jogador** (driver.gd, motor.gd): motor por camadas com marchas, pneus conforme o piso, freada, derrapagem, guias, saltos, nitro, batidas e raspões.
- **Trânsito e objetos** (fleet.gd): motores dos sete veículos mais próximos, buzinas de quem é bloqueado, contorna o carro parado ou leva uma fina, capotagens montadas contato a contato e quebra em três momentos.
- **Cidade** (town.gd, ground.gd): camas sonoras por região com transição gradual e acontecimentos avulsos, inclusive com o carro parado.
- **Vida** (fauna.gd): passos, vozes, cachorros, gatos, pombos, pássaros e folhagem. Não existe som de atropelamento, ferimento ou morte.
- **Clima** (sky.gd): cinco níveis de chuva, gotas na lataria, poças, vento, trovões e a passagem por túneis.

### Prontos para chamar

O jogo ainda não tem estas mecânicas. Os sons esperam por elas. `stage` é `tour.stage` e `hub` é o nó de `Sound.wake(get_tree())`.

```gdscript
stage.sky.set_weather(chuva, vento, tempestade)        # de 0 a 1, na cidade toda
stage.sky.set_region("Avenida Paulista", chuva, vento, tempestade) # nomes em Town.REGIONS
stage.fleet.explode(lugar, "pequena")                  # "media" ou "intensa"
stage.fleet.destroy("lixeira", lugar, força)           # nomes em Fleet.MATTER
stage.town.call_siren(lugar, "ambulancia")             # "bombeiro" ou "policia"
stage.driver.honk(1)                                   # buzina do jogador: 0 curta, 1 média, 2 longa
hub.play("evento/embarque")                            # um arquivo de audio/banco/evento
```

O ciclo de trabalho já usa oferta, aceita, embarque, tempo, entrega, dinheiro e bonus de audio/banco/evento. Os outros dessa pasta seguem livres.

### Contato entre mapa e áudio

ground.gd descobre o piso pelas ruas, parques e lugares do mapa e aceita que qualquer tabela mude de nome ou deixe de existir. Ruas de pedra, terra e concreto são reconhecidas pelo nome, nas listas do começo do arquivo. Um corpo do cenário pode responder por si:

```gdscript
corpo.set_meta("piso", "paralelepipedo") # asfalto, calcada, paralelepipedo, concreto, terra ou grama
corpo.set_meta("som", "barreira")        # em que o carro bateu: parede ou barreira
```

### Refazer os sons

O sintetizador usa o numpy que vem no Blender. Sem argumentos refaz tudo. Com nomes, só aquelas famílias. **Atenção:** refazer os sons apaga as gravações do Freesound, que usam os mesmos nomes de arquivo.

```sh
/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 -I art/som/src/build.py motor pneu
```

Variações de um mesmo som terminam em _0, _1, _2. Para trocar um som sintetizado por uma gravação, mantenha o nome do arquivo.

### Testes do áudio

tests/audio.gd confere cada atividade da especificação dentro de uma partida, em tempo real. Passe partes para rodar só algumas: bank, ground, mixer, drive, tires, crash, roll, break, city, life, weather e pause.

```sh
tools/godot --headless -s tests/audio.gd -- crash roll
```

No Galaxy S10 a suíte inteira passou. A gravação da saída do próprio aparelho, dirigindo no mapa novo, ficou entre -15 e -16,5 LUFS, com pico de -0,8 dB e sem cortes. O áudio custa de 0,5 a 0,8 ms por passo de física e de 0,4 a 1,2 ms por quadro. A taxa ficou entre 28 e 41 FPS, com o mínimo na tempestade.

As suítes de física rodam em tests/arena.gd, uma pista própria que não muda com o mapa. A parte ground, tests/drive.gd, tests/life.gd, tests/flow.gd e tests/streets.gd usam o mapa de verdade.

## Uma partida só

A partida local (`net/local_match.gd`) usa nove adversários, dura até dez minutos e mostra a classificação e o resultado. O modo local direto dispensa a espera de rede. A seção [Partida em rede](#partida-em-rede) descreve a entrada de outros jogadores e o preenchimento de vagas.

O clima (world/weather.gd) sai do sorteio da largada, igual para todos. Os torcedores ficam espalhados pela multidão: cerca de um quarto das pessoas veste a camisa do Corinthians, do Palmeiras, do São Paulo, do Santos ou do Brasil, sorteada pelo número de cada uma (world/crowd/cast.gd, desenhada por living.gdshader).

As falas em português são um protótipo com vozes do macOS e não entram no git: rode `tools/voices.py` e depois `tools/godot --headless --import` antes de exportar.
