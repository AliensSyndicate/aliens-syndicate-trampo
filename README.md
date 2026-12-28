# TRAMPO · Start

Godot 4.8 stable, GDScript, Mobile, landscape 1280×720 com expansão e margens da área segura. Escopo da seção 25 do GDD 2.1. Game agora inclui o trecho experimental e o hatch da fase 1.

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
| Volumes | volumes.gd | Caixas provisórias no lugar dos prédios, fileira fechada no lado de fora e horizonte |
| Validação | validator.gd | RoadNetworkValidator: grafo, alturas, malha e, com o jogo aberto, a física |
| Arquivos | network.res, sectors/, horizon.res, paint.res | O que o jogo carrega: nada é calculado no celular |

Para mudar uma rua, altere atlas.gd e rode os comandos acima. Não edite os arquivos .res. Trânsito, pedestres, minimapa, áudio, rotas de trabalho e modo de inspeção leem o mesmo network.res.

- **Escala:** 2.000 × 2.000 m, 1 unidade por metro, X para leste, Z para sul, com a Avenida Paulista na margem sul. As distâncias reais foram reduzidas a 48% e o norte foi girado 43° para isso.
- **Inspeção:** nas builds debug, toque em Aérea e depois em Malha. Cada toque alterna entre a malha sobre a cidade, a colisão, a planta e desligado. Verde é válido, vermelho é erro, amarelo é revisão, azul é elevado e roxo é subterrâneo.
- **Testes:** `tests/phone.sh roads` confere o grafo e lança raios em toda a malha, e também estraga a rede de propósito para provar que cada defeito é encontrado. `roads_drive1`, `roads_drive2` e `roads_turns` dirigem o hatch por todas as ruas, pelo circuito periférico e por percursos sorteados. `roads_edge` joga 16 carros com nitro contra a borda da cidade: ninguém pode sair.
- **Nível:** `tests/phone.sh level level_steps` mede a cidade pronta, sem confiar no grafo nem no validador. Percorre cada rua em duas faixas e procura ruas sem saída, degraus a partir de 2 cm (ao longo e de través da pista, entre uma rua e outra, nas calçadas), objetos com um canto do pé acima ou abaixo do chão, copas atravessando um tabuleiro, pedestres e trânsito fora do nível e paredes que não chegam ao solo.
- **Limites:** as tolerâncias ficam no começo de validator.gd e os limites de subida, em atlas.gd.

Ruas: © colaboradores do [OpenStreetMap](https://www.openstreetmap.org/copyright), licença ODbL. Elevação: Copernicus DEM, pela [Open-Meteo](https://open-meteo.com), licença CC BY 4.0. As duas atribuições precisam aparecer nos créditos do jogo.

## Fase 1 · direção arcade

Ao entrar na pista, o hatch acelera gradualmente até o limite. Segure Freio à esquerda para desacelerar ou parar. Mantenha Freio por 0,5 s após parar para dar ré até 25,2 km/h. Solte para parar a ré e retomar a aceleração. As setas à direita controlam a direção. Freio com uma seta acima de 8 m/s inicia a derrapagem. Nitro eleva o limite de 24 para 31,2 m/s por 5 segundos e recarrega nos 30 seguintes. Reiniciar reposiciona o carro. No teclado use ←, →, ↓, espaço, P e R. A rampa amarela fica na reta externa em z positivo, no sentido de x crescente, fora das rotas automáticas.

Protótipo em CharacterBody3D com três esferas, aderência lateral variável e câmera de perseguição. O modelo visual é provisório. Execute `tools/godot --headless --fixed-fps 60 -s tests/drive.gd` para validar velocidade, freio, nitro, derrapagem, salto, aterrissagem e saída da barreira.

### Minimapa

scenes/minimap.gd mostra, no canto superior esquerdo, só as ruas em volta do carro, em cinza-claro transparente dentro de um círculo de 150 m de raio. O mapa gira com a câmera, que segue o carro, e a seta mostra o quanto o carro está de lado numa derrapagem. As ruas vêm de world/roads/network.res, a mesma rede que constrói a cidade, então uma mudança no mapa aparece nele sem nenhum passo extra. Tamanho, alcance, cores e largura das ruas são as constantes do começo do arquivo. Na vista aérea ele some. Durante um trabalho, um ponto na cor do serviço marca a coleta ou o destino, preso à borda quando está fora do alcance.

A cidade inteira é desenhada uma vez numa textura de 1 px por metro, e minimap.gdshader recorta e gira o trecho. No Galaxy S10 a taxa foi a mesma com e sem ele. `tests/run.sh minimap` confere ruas, giro e posição na tela. Com janela, o teste também compara os pixels com as ruas da cidade:

```sh
tools/godot --windowed --resolution 1280x720 -s tests/minimap.gd
```

## Fase 2 · trânsito, colisões e objetos quebráveis

Jogar ativa 40 veículos (motos, carros, vans e caminhões) nas ruas reais do mapa. Eles acompanham o jogador: quem fica para trás sai de cena fora da vista e volta mais à frente, também fora da vista. O passeio Rota oculta o trânsito para inspecionar a geometria. Os veículos são volumes de teste sem ocupantes.

- **Ruas** (world/streets.gd, streets.res): faixas por sentido, conversões, semáforos, calçadas, travessias e lugares para objetos, calculados a partir das tabelas do mapa e conferidos contra as paredes de verdade.
- **Trânsito** (world/flow.gd, signals.gd): cada veículo decide a cada 6 passos de física, ou a cada 12 além de 70 m do jogador. Freia para o jogador, para destroços e para quem cruza, contorna obstáculo parado quando a faixa ao lado permite e só entra no cruzamento se houver espaço para sair. Quem espera demais por uma conversão escolhe outra.
- **Colisões** (world/traffic_body.gd): o primeiro contato tira o veículo da faixa e o entrega à física. A partir daí ele é empurrado conforme a massa e nunca age como parede. Preso entre destroços que não cedem, o hatch encosta com a força de quem anda a passo, o velocímetro mostra zero e a ré funciona. A 24 m/s, no teste, moto e carro quase não freiam o hatch, a van tira cerca de um quarto da velocidade e o caminhão a derruba para perto de 5 m/s.
- **Objetos** (world/traffic.gd): cones, cavaletes, postes, árvores, carrinhos e semáforos ocupam os lugares calculados perto do jogador. Cones se deslocam. Os demais trocam o modelo intacto por três partes prontas. Acima de 45 partes ou de 4 quebras no mesmo passo, tombam inteiros. Além de 75 m, cada objeto vira um painel plano feito das mesmas caixas.
- **Retorno:** veículos após 5 s e objetos após 30 s fora da visão, sempre a mais de 40 m do jogador e com o lugar livre. Reiniciar recompõe tudo.
- **Camadas:** 1 cenário, 2 trânsito e objetos intactos, 4 jogador, 8 partes quebradas, 16 veículos batidos.

### Contato entre mapa e trânsito

Trânsito, objetos e pedestres não têm posições próprias. world/surveyor.gd lê a rede de world/roads/network.res, mede cada faixa e calçada contra a colisão da cidade e guarda o resultado em world/streets.res, porque medir tudo no celular demoraria demais. A altura vem do chão sólido (world/soil.gd), que só aceita a superfície do nível da rua: tabuleiros, muros e o fundo das valas não contam como chão. Postes, árvores e semáforos ficam na vertical, com o pé enterrado até o canto mais baixo; carrinhos, barreiras e cones acompanham a ladeira. Nada é colocado onde não há altura livre, e a calçada é fechada sob um tabuleiro baixo demais.

**Sempre que o mapa mudar**, refaça o arquivo:

```sh
tools/godot --headless -s tools/streets.gd -- --force
tests/run.sh streets flow flow60 flow60_odd life life_east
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

`tests/run.sh` roda as mesmas suítes no computador, todas ao mesmo tempo, com limite de 75 s cada.

Builds debug imprimem uma linha `[perf]` a cada 5 s (`adb logcat -s godot:V`). No Galaxy S10, dirigindo no mapa com trânsito e pedestres, ficou entre 30 e 35 FPS, com p95 de 37 a 50 ms e 21 a 24 ms de GPU, a mesma taxa do mapa anterior, e igual depois de uma hora de testes. A GPU gasta o mesmo com 60 ou 200 mil triângulos no quadro: a malha não é o gargalo. A cidade inteira ocupa 70 MB dos 449 MB do app, por isso os 100 setores ficam carregados. A pista de teste antiga fazia de 35 a 44. O que mais pesa é o desenho: com o carro parado, tirar a sombra ou o mapa poupou de 3 a 6 ms de GPU por quadro. Tirar da tela só as pessoas ou só os veículos não mudou a taxa. O modo auto_fps do Android travava o jogo em 30 e chegava a 20, por isso project.godot usa swappy_mode=0. Cada combinação nova de opções de material é outro shader e aumenta o tempo de entrada no jogo, hoje de cerca de 4 s no S10 na primeira vez, com o botão mostrando que carrega, e quase imediato ao voltar.

## Fase 3 · pedestres e animais

254 agentes de 20 tipos vivem nas calçadas em volta do jogador e o acompanham pela cidade, e mais 14 esperam para ser passageiros e clientes: 16 tipos de pessoa (adultos, jovens, adolescentes, crianças, idosos e cadeirante), dois de cachorro, gato e pombo. Não há bebês. Os personagens são originais. A referência visual serviu só para proporção, roupas estampadas e textura pintada.

- **Rotina** (world/crowd/walks.gd): calçadas das quadras reais com quatro faixas, espera na esquina e travessia no sinal aberto para eles. Uma pessoa em cada dez passeia com um cachorro.
- **Ruas novas:** quem fica para trás reaparece perto do caminho do jogador, sempre fora da vista. Ninguém anda onde uma parede do mapa fecha a calçada.
- **Percepção e fuga** (world/crowd/crowd.gd): cada um prevê o corredor do carro, inclusive em curva, escolhe um lugar seguro, antecipa o movimento e sai. Crianças, idosos, cadeirante e animais recebem mais margem. Pombos levantam voo e o gato se esconde. As pessoas reclamam em balões (scenes/shouts.gd), nos três idiomas.
- **Última barreira:** ninguém é atropelado nem arremessado. O que a previsão deixar passar se resolve no mesmo passo de física: a pessoa sai de lado, o destroço cede ou o veículo para. Vale para o jogador, o trânsito, os veículos batidos e cada pedaço quebrado.
- **Desenho** (world/crowd/cast.gd, living.gdshader): um único shader com ossos, paletas e estampas em texturas, um MultiMesh por tipo e distância. Quem está longe do perigo é simulado em passos longos e desenhado como deslize contínuo.

### Refazer os personagens

Tudo é gerado por código em art/gente/src, com o Blender em segundo plano. art/gente/pranchas mostra cada tipo de frente, lado e costas. A ordem é desenho e modelo (cast.py, figure.py, wardrobe.py, animals.py), esqueleto e animações (motion.py, instinct.py), gravação (act.py), empacotamento (pack.py) e importação no Godot (importer.gd). O resultado são world/crowd/cast.res e world/crowd/pages.png.

### Testes da multidão

tests/life.gd dirige o jogo de verdade por quatro regiões do mapa (Paulista, centro velho, Sé e Baixada) e confere se há trânsito e pessoas o tempo todo, se nada aparece nem some à vista, se ninguém anda no asfalto ou dentro de paredes e se ninguém é tocado. `SEED=7` muda o sorteio.

tests/crowd.gd tenta atropelar de todas as formas da seção 23.3 do GDD: calçada, nitro, ré, zigue-zague, encurralar contra a parede, travessias, salto, destroços, veículos arremessados e perseguição. Um único contato reprova. A verificação usa as caixas reais dos objetos, sem reaproveitar a conta do jogo. Passe partes para rodar só algumas, `SEED=7` para outro sorteio e `DETAIL=1` para ver cada contato:

```sh
SEED=7 DETAIL=1 tools/godot --headless --fixed-fps 60 -s tests/crowd.gd -- chase debris
```

No Galaxy S10 a multidão custa cerca de 1,5 a 2,7 ms por passo de física e o trânsito, de 1,7 a 4 ms. tests/life.gd também passou no aparelho.

## Fase 4 · trabalhos

O ciclo de trabalho funciona com o hatch (3 passageiros ou 2 sacolas) e dois serviços: Meia Nove leva pessoas e iFome leva comida. Lála, Mercado Aberto e a garagem com os quatro veículos ainda não existem.

- **Oferta** (work/shift.gd, scenes/jobs.gd): a primeira aparece uns 4 s depois de começar e as seguintes, uns 3 s depois de cada trabalho. O cartão mostra serviço, valor, distância, origem e destino por 12 s. Um toque aceita, mesmo com outro dedo na direção. No teclado, E.
- **Caminho** (work/routes.gd): a seta segue as ruas na mão certa e só por conversões que o trânsito também faz. Quem dirige pode cortar caminho, e a rota se refaz.
- **Coleta e entrega:** pare a até 10 m do ponto, no mesmo nível e sem parede no meio. O carro espera as pessoas entrarem ou saírem, por no máximo 8 s, e o trânsito deixa espaço para as portas.
- **Pagamento:** Meia Nove paga R$ 7 + R$ 0,022 por metro + R$ 2 por passageiro extra. iFome paga R$ 6 + R$ 0,02 por metro + R$ 3 por sacola extra. A rapidez soma até metade do valor, e o bônus diminui com o tempo desde a coleta. Atraso não cancela o trabalho.
- **Total:** vale só para a partida. Reiniciar ou sair zera, porque o saldo definitivo é do servidor (GDD 25.4).
- **Pessoas:** passageiros e clientes são da mesma multidão, com as mesmas proteções. Só aparecem e somem fora da vista. Crianças não viajam sozinhas.

Os valores são constantes no começo de work/shift.gd e na função offer. tests/work.gd confere ofertas, rotas, tela nos três idiomas, embarque, pagamento e um motorista automático que só segue a seta no trânsito de verdade.

## Áudio · efeitos sonoros e ambiência

Todos os sons são originais, sintetizados por código em art/som/src e guardados em audio/banco. Não há música de fundo nem chamada de rede. O áudio só observa o jogo, depois de cada passo de física, e usa um sorteio próprio, por isso ligar ou desligar o som não muda uma partida.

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

O sintetizador usa o numpy que vem no Blender. Sem argumentos refaz tudo. Com nomes, só aquelas famílias.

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
