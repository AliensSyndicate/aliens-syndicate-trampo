# TRAMPO
## Game Design Document (GDD) e especificação técnica

**Versão:** 3.0 | **Data:** 29/12/2026 | **Status:** fonte oficial de requisitos do TRAMPO.

Este documento define o TRAMPO: ação e direção arcade em Godot 4, numa versão condensada de São Paulo com 2 km² e a Praça da Sé no centro. Substitui integralmente a versão 2.1. Crazy Taxi: World Tour é a referência de jogabilidade, ritmo, leitura urbana, dirigibilidade e espetáculo físico. Ananta é a referência visual. Nenhum dos dois é uma especificação a ser copiada: o TRAMPO terá cidade, veículos, personagens, marcas, missões, interface e recursos audiovisuais próprios.

### Como ler este documento

- **Definido:** requisito informado pelo idealizador. Todo texto sem outra marca é definido.
- **Atividade NN:** requisito definido que ainda não está no jogo e entra na atividade indicada do roteiro (seção 22). Documentar não autoriza implementar: cada atividade depende de aprovação do idealizador.
- **Implementado:** já está no jogo, com a data.
- **Proposta:** sugestão técnica ou de design para implementar os requisitos. Não é decisão definitiva.
- **A validar:** informação ainda não confirmada; deve ser testada ou decidida antes de virar regra rígida.
- Faixas de desempenho, densidade e parâmetros de física indicadas como propostas não são medições de Crazy Taxi.

## 1. Ficha do projeto

| Campo | Definição |
|---|---|
| Nome | TRAMPO |
| Gênero | Ação e direção arcade em mundo urbano aberto |
| Ambientação | São Paulo condensada, do Centro e da Luz até a Avenida Paulista |
| Área jogável | 2 km², quadrado contínuo de 1.414,21 × 1.414,21 m |
| Centro geométrico | Praça da Sé, em X = 0 e Z = 0 |
| Plataforma | Android e iOS |
| Orientação | Horizontal (landscape) |
| Engine | Godot 4 (4.8 estável em uso) |
| Linguagem | GDScript |
| Modelagem | Blender, exportação glTF/GLB |
| Jogadores simultâneos | 10 |
| Duração da partida | 600 segundos, fixa |
| Vitória | Maior saldo de dinheiro ao fim da partida |
| Direção artística | Realismo urbano estilizado, com personagens anime 3D |
| Referência visual | Ananta |
| Referência de jogabilidade | Crazy Taxi: World Tour, com identidade brasileira própria |
| Dublagem | Português brasileiro, em qualquer idioma de interface |
| Idiomas da interface | Inglês (fallback), português brasileiro e espanhol; seleção automática pelo dispositivo |
| Período do dia | Sempre dia, com aparência de manhã |
| Clima | Ensolarado, nublado e chuvoso |
| Empresas de serviços | 3: iFome, 69 e Mercado Aberto |
| Progressão | Serviços, dinheiro e garagem; sem vantagens competitivas compráveis |

## 2. Visão e pilares

O jogador trabalha na cidade, disputando passageiros, comida e encomendas com outros nove motoristas. Não é um simulador de regras de trânsito, nem um jogo de corrida em circuito. É ação urbana com um veículo que é fácil de controlar e capaz de interagir de forma espetacular com uma cidade cheia de gente, tráfego e objetos.

1. **Cidade intensamente viva.** Carros, ônibus, caminhões, motocicletas, pedestres, comércio e atividade urbana. O trânsito é uma mecânica, não decoração.
2. **Caos reversível.** Colisões e destruição exageradas, com consequências visualmente divertidas e sem transformar a sessão numa punição constante.
3. **Carro favorecido.** O veículo do jogador tem vantagem física contra NPCs e elementos destrutíveis, proporcional à diferença de massa e ao impacto. O jogador não deve ficar permanentemente imobilizado.
4. **Pedestres protegidos.** Pessoas e animais nunca são atropelados, feridos nem lançados. Desviam quando o veículo chega perto; se não houver espaço ou tempo, o veículo os atravessa sem colisão.
5. **Direção acessível, domínio profundo.** Ações básicas são fáceis; conhecer atalhos, curvas, derrapagem, saltos e frenagem melhora resultados.
6. **São Paulo reconhecível.** Geografia condensada e ajustada para jogar, preservando a identidade arquitetônica e os pontos de referência em escala real.
7. **Escolha estratégica de veículo.** A capacidade de transporte e o comportamento do carro definem a natureza do trabalho, sem classes cosméticas que não afetam a partida.
8. **Disputa direta.** Todos veem as mesmas ofertas ao mesmo tempo. Vence quem aceita primeiro, dirige melhor e termina a partida com mais dinheiro.

## 3. Análise da referência Crazy Taxi: World Tour

### 3.1 O que se conhece publicamente

O título foi anunciado pela SEGA para 2027 e possui campanha, modo arcade, missões, personalização e multiplayer. A referência é analisada com base em prévias, entrevistas, capturas oficiais e testes públicos/fechados de 2026, não no código interno ou em medições do jogo final.

| Elemento observado ou divulgado | Interpretação para TRAMPO |
|---|---|
| Cidades densas, vias largas e passagens estreitas | Dar escolhas de percurso; uma cidade compacta deve oferecer mais decisões por minuto |
| Arquitetura inspirada em locais reconhecíveis | Preservar pontos de referência paulistanos e adaptar distâncias |
| Direção em câmera de perseguição e ação visual clara | Testar câmera mais elevada, adequada à tela mobile, mantendo visão da próxima curva |
| Colisões permissivas, derrapagens, arrancadas e saltos | Controle arcade projetado sob medida, com reação física visível |
| Rampas, ladeiras e provas de habilidade ativadas ao dirigir | Integrar manobras à topografia e ao circuito urbano |
| Passageiros, NPCs e tráfico rodoviário | Usar o fluxo de veículos e pessoas como parte do gameplay |
| Recompensas por jogar com estilo e cumprir objetivos | Pagar o serviço bem feito, sem penalizar a derrapagem, a exploração ou colisões com props |
| Competição online por passageiros | Disputa entre dez trabalhadores pelas mesmas ofertas, em três empresas |
| Variação de iluminação, fachadas, cores, materiais e detalhes | Almejar uma estética urbana estilizada, rica e legível no hardware mobile |

As capturas publicadas mostram fachadas detalhadas e distinguíveis, ruas com desníveis, iluminação externa direcional, superfícies com rugosidades diferentes, veículos estilizados, partículas de fumaça e faíscas. Elas não revelam contagem de triângulos, resolução real das texturas, motor, algoritmos de trânsito, configurações do solver ou método de iluminação da produção. Nenhuma dessas informações é presumida como fato.

Conforme entrevista de Kenji Kanno e da equipe, a referência privilegia a recompensa em vez do castigo e a sensação autêntica da cidade em vez de copiar a malha viária inteira. Essa filosofia fundamenta a adaptação para o TRAMPO.

### 3.2 O que NÃO copiar

Mapas e níveis das referências, personagens, veículos distintivos, interfaces, marcas, efeitos sonoros, músicas e outros recursos não serão reproduzidos. Usar as referências para avaliar sensação, resposta, ritmo, legibilidade, acabamento e desempenho, desenvolvendo conteúdo próprio.

### 3.3 Ananta como referência visual

Ananta orienta o acabamento da imagem: cidade contemporânea de aparência realista estilizada, habitada por personagens de estética anime 3D. No TRAMPO isso vale para proporção e expressão dos personagens, limpeza dos materiais, cor e luz de dia. A cidade continua sendo São Paulo e os personagens são originais. Nenhum número técnico daquele jogo é presumido aqui.

**Aplicado em 29/12/2026 (atividade 14):** fachadas e calçamento pintados com relevo limpo e poucas cores por peça, sol quente com sombra azulada, e pessoas com olhos grandes, nariz e boca simples e uma linha clara entre luz e sombra. Ver as seções 5.5, 5.6, 6.3 e 13.5.

## 4. Mapa de São Paulo

### 4.1 Macroestrutura definida

A área jogável tem exatamente 2.000.000 m², em um quadrado de 1.414,21356 m de lado. Cada unidade do Godot corresponde a um metro. X cresce para leste, Z para sul e Y para cima.

| Limite | Valor |
|---|---|
| X mínimo e máximo | -707,10678 e +707,10678 |
| Z mínimo e máximo | -707,10678 e +707,10678 |
| Centro geométrico | X = 0, Z = 0, no meio da Praça da Sé |

A Praça da Sé ocupa exatamente o centro nos dois eixos horizontais. A referência é o meio da praça, e não a Catedral, que fica na face sul.

A cidade é uma versão condensada, não uma miniatura. A área menor veio da eliminação de ruas, quarteirões e pontos secundários e da aproximação entre regiões. **Edifícios, monumentos, veículos, personagens, ruas, calçadas, faixas, árvores e objetos mantêm a escala original.** É proibido aplicar escala global ao mapa.

O recorte inclui:

- **Luz e Mercado Municipal**, ao norte, com ruas de comércio, entregas curtas e tráfego intenso.
- **Sé e Centro Histórico**, no meio, com praças, ladeiras, ruas antigas e cruzamentos.
- **República**, a oeste, com edifícios característicos, lojas e quarteirões de múltiplas rotas.
- **Vale do Anhangabaú e Praça da Bandeira**, região baixa, com viadutos, túnel e mudanças de nível.
- **Liberdade e Glicério**, a sudeste, e **Parque Dom Pedro II e Brás**, a leste.
- **Bixiga e Bela Vista**, na subida entre o Centro e a Paulista.
- **Avenida Nove de Julho**, eixo entre o Centro e a Paulista.
- **Avenida Paulista**, toda a margem sul, na crista elevada, com vias largas e trechos de alta velocidade.

A cidade deverá parecer contínua, sem telas de carregamento durante a partida.

### 4.1.1 Marcos

**Prioritários.** Nenhum pode ser retirado sem justificativa e aprovação do idealizador: Praça da Sé, Catedral da Sé, Avenida Paulista, MASP, Rua 25 de Março, Mercado Municipal, Impostômetro (painel funcional com valores fictícios), Vale do Anhangabaú, Viaduto do Chá, Theatro Municipal, Edifício Copan, Edifício Itália, Edifício Martinelli, Farol Santander (Edifício Altino Arantes), Praça da República, Mosteiro de São Bento, Pátio do Colégio, Liberdade, Avenida Nove de Julho e Estação da Luz.

**Também preservados:**

- Centro: Ladeira Porto Geral, Terminal Parque Dom Pedro II, Viaduto Santa Ifigênia, Largo São Francisco, Praça do Patriarca, Galeria do Rock e Praça Ramos de Azevedo.
- República e Bela Vista: Praça Roosevelt, Praça e Terminal Bandeira, esquina Ipiranga × São João, Rua Galvão Bueno, Rua Treze de Maio, Praça Dom Orione e Escadaria do Bixiga.
- Eixos: avenidas São João, Ipiranga, São Luís, Prestes Maia, Brigadeiro Luís Antônio, Vinte e Três de Maio e do Estado; ruas da Consolação, Augusta, São Bento, Boa Vista, Líbero Badaró, Cantareira, Direita, XV de Novembro, Vinte e Quatro de Maio e Florêncio de Abreu; Ligação Leste-Oeste.
- Paulista: Mirante 9 de Julho, Parque Trianon, Edifício da FIESP e Conjunto Nacional. Os três últimos ficam na face sul da avenida, do outro lado da pista, como parte da fachada que fecha o mapa. Túneis Nove de Julho e São João Paulo II.
- Luz: Pinacoteca.
- Metrô: Consolação, Brigadeiro, Sé, São Bento, República, Anhangabaú e Trianon-MASP; apenas os acessos externos.

**Regiões eliminadas na redução de 4 km² para 2 km²:** a oeste, Higienópolis, Santa Cecília, Vila Buarque, Campos Elíseos e o trecho do Bom Retiro junto à Luz; ao sul, Aclimação e Paraíso; e, entre o Centro e a Paulista, a faixa de quarteirões repetidos da Bela Vista e da Consolação. São 53 vias a menos e 82 quarteirões a menos. Nenhum dos 57 marcos do mapa anterior foi removido.

### 4.2 Princípios de level design, topografia e conectividade

- Preservar as silhuetas e referências mais reconhecíveis; reduzir distâncias sem reduzir a largura de vias, calçadas e veículos.
- Preservar, dentro do possível no mapa condensado, a posição relativa de bairros e pontos turísticos.
- **Topografia não plana:** a Avenida Paulista fica na crista elevada em relação ao Centro Histórico e ao Vale do Anhangabaú (região baixa), com transições graduais de altitude, ladeiras, vales, rampas, túneis (São João Paulo II e Nove de Julho) e viadutos (Viaduto do Chá, Santa Ifigênia e Ligação Leste-Oeste) integrados ao terreno e com gabarito livre mínimo de 6,5 m para veículos pesados. Seis ladeiras terminam em quebra e permitem salto natural (seção 14); as demais diferenças de altura são vencidas sem rampa artificial. Não nivelar a cidade para facilitar outra tarefa.
- Criar combinação variada de avenidas principais, avenidas secundárias, ruas comerciais, ruas estreitas, paralelas, transversais, diagonais (como a Avenida São Luís), curvas, ladeiras, rotatórias, alças de acesso e becos transitáveis com saída.
- **Continuidade e grafo viário obrigatório:** toda via possui entrada e saída funcionais (zero ruas sem saída, zero trechos isolados e zero vias apontando para fora do perímetro jogável). A malha é um grafo de cruzamentos e trechos em níveis, definido e aprovado antes de qualquer geometria, conforme a seção 4.4. A validação automatizada detecta segmentos desconectados, ruas sem saída, regiões isoladas, cruzamentos inválidos, sobreposições incorretas entre níveis, saída do perímetro e regiões dependentes de um único acesso.
- Cada eixo importante deve ter alternativas por rotas paralelas, curvas, praças ou atalhos.
- Pontos de serviço ficam perto das vias, com acesso legível e espaço para parar.
- Rampas e cruzamentos não podem ser meros objetos repetidos: devem conectar rotas e permitir decisões.
- Toda rota de mão única do trânsito pode ser atravessada pelo jogador se a geometria permitir. O GPS orienta, não exige obediência.
- Viadutos, túneis e ruas em níveis diferentes terão ligação em grafo explícito. Uma rua acima de outra não deve gerar uma conexão falsa.
- Evitar estacionamentos, interiores ou quarteirões acessíveis sem função no gameplay apenas para aumentar a área.

### 4.3 Limites naturais da cidade e continuidade cenográfica

O limite da área jogável é construído pela arquitetura urbana, sem paredes invisíveis como mecanismo principal:

- **Circuito periférico contínuo:** ruas e avenidas periféricas conectadas à malha interna formam um anel nos quatro lados do quadrado. A **Avenida Paulista** é toda a margem sul.
- **Lado externo fechado por arquitetura:** a calçada externa do anel termina exatamente no limite de ±707,10678 m. Ali começa uma sequência contínua de blocos arquitetônicos, com colisores estruturais indestrutíveis e altura suficiente para impedir ultrapassagens por colisões, rampas ou saltos. Esse lado não possui entradas de ruas, transversais, garagens acessíveis, becos ou aberturas transitáveis.
- **Lado interno conectado:** o lado voltado para o interior da cidade possui múltiplas conexões com a malha viária interna.
- **Área cenográfica não jogável:** além dos limites existe uma faixa externa que representa a continuidade visual de São Paulo (terreno e silhuetas urbanas distantes), sem falsas entradas ou caminhos aparentemente acessíveis. Ela não conta nos 2 km².

| Local de limite | Solução adotada | Tratamento técnico |
|---|---|---|
| Quatro margens periféricas (incluindo Av. Paulista) | Sequência contínua de blocos arquitetônicos provisórios no lado externo, com 28 m de profundidade | Colisor estrutural indestrutível, contínuo nos quatro lados, sem aberturas ou vias apontando para fora |
| Túneis e viadutos próximos às bordas | Integração completa à malha interna (ex.: Túnel Nove de Julho, que sai junto à Paulista) | Gabarito >= 6,5 m, acessos e saídas exclusivamente dentro da área jogável |
| Extensão além dos 2 km² | Área cenográfica não jogável (`ScenicHorizon`), até 1.300 m do centro | Malha visual distante sem colisão jogável nem falsas entradas |

Cones, cavaletes e fitas podem quebrar e voar, mas nunca são a única proteção da borda. Os blocos arquitetônicos do perímetro não podem ser destruídos e garantem que o jogador não caia no vazio nem ultrapasse os limites por salto ou colisão.

### 4.4 Metodologia da malha viária

**Adotada em 28/12/2026.** A geometria 3D é consequência de uma estrutura lógica já validada (*Graph-Based Procedural Road Generation*).

1. **Tabela de vias.** Única parte feita à mão: nome, categoria, pontos de passagem, mão única, túneis e viadutos. O traçado do Centro vem do OpenStreetMap, com distâncias reduzidas e girado para que a Avenida Paulista fique na margem sul. As ligações entre o Centro e a Paulista foram encurtadas com a retirada de quarteirões (seção 4.4.1).
2. **Grafo.** Vias com id, nome, categorias, trechos e extensão. Nós com id, posição, altitude, tipo e nível. Trechos com id, via, nós, nome, categoria, largura, faixas, sentido, pontos intermediários, curvatura, altitudes, inclinação, estrutura, superfície, limite de inclinação e densidades previstas de veículos e pedestres (dado para as atividades 12 e 13, ainda sem uso). Nenhuma geometria é gerada enquanto o grafo não for aprovado.
3. **Alturas.** Elevação pública real como ponto de partida, lida no lugar de origem de cada região. Terreno e vias são ajustados juntos, até que toda via respeite a inclinação de sua categoria e a altura livre de 6,5 m.
4. **Malha.** Uma única superfície contínua de pista, meio-fio, calçada e quadra, sem faces sobrepostas. Rampas, túneis e viadutos são peças próprias, ligadas ao grafo. Cada chegada de rua a um cruzamento guarda pontos de referência: as duas pontas da futura faixa de pedestres, a linha de parada, o lugar do semáforo e se os veículos entram por ali. São só posições, sem comportamento.
5. **Perímetro.** Anel contínuo de vias com fileira fechada de blocos provisórios do lado de fora.
6. **Validação.** O validador reprova a etapa e interrompe a geração em qualquer erro estrutural. A parte física lança raios sob as rodas em todas as faixas e percorre todas as vias com o veículo do jogo. Uma medição independente confere a cidade montada: nenhuma rua sem saída, nenhum degrau e nenhum objeto fora do nível do chão.

A geração é determinística e acontece antes da compilação. O jogo só carrega o resultado pronto, dividido em 64 setores. Trânsito, pedestres, navegação, minimapa e áudio leem o mesmo grafo: não existem dois mapas.

| Categoria | Faixas | Largura da pista | Inclinação máxima |
|---|---|---|---|
| Avenida principal e via periférica | 4 | 14 m | 6% |
| Avenida secundária | 4 | 12 m | 8% |
| Transversal | 2 | 9 m | 10% |
| Rua local e residencial | 2 | 7,5 a 8 m | 10% |
| Rua comercial e atalho | 2 | 7 m | 10% |
| Túnel e viaduto | 4 | 14 m | 8% |
| Exceções nomeadas na tabela de vias | | | até 15% |
| Topo das seis ladeiras com salto, nos últimos metros antes da quebra | | | até 24% |

**Malha de 29/12/2026**, a do mapa de 2 km². A coluna do meio é a malha anterior, de 28/12/2026:

| Medida | Mapa de 4 km² | Mapa de 2 km² |
|---|---|---|
| Vias | 164 | 112 |
| Cruzamentos e trechos | 285 e 485 | 171 e 289 |
| Extensão das vias | 59,7 km | 35,9 km |
| Quarteirões | 194 | 112 |
| Área média do quarteirão | 12.614 m² | 12.175 m² |
| Prédios provisórios | 4.139 | 3.392 (eram 2.287 antes da atividade 04) |
| Setores de 200 m | 100 | 64 |
| Componentes desconectados e ruas sem saída | nenhum | nenhum |
| Regiões com uma única ligação | nenhuma, nem com túneis e viadutos fechados | nenhuma, nem com túneis e viadutos fechados |
| Circuito periférico | contínuo, com 51 trechos | contínuo, com 41 trechos e 37 ligações para dentro |
| Rotas independentes entre duas regiões quaisquer | não medido | no mínimo 3 |
| Altitude relativa | Paulista a 46 m, Sé a 11 m, Anhangabaú a 1 m | Paulista a 46,6 m, Sé a 8,7 m, Anhangabaú a 1,1 m |

Níveis separados: túneis Nove de Julho e São João Paulo II; viadutos do Chá, Santa Ifigênia, Nove de Julho, Júlio de Mesquita Filho e Jaceguai.

Como o Centro e a Paulista ficaram mais próximos sem perder altura, a subida entre os dois é mais íngreme. Vias com exceção de inclinação: Avenida Vinte e Três de Maio, Rua Vergueiro e Radial Leste (7%), Avenida Brigadeiro Luís Antônio e Rua Otto de Alencar (8%), Avenida Rangel Pestana (7,5%), Rua da Consolação, Rua Amaral Gurgel, Viaduto e Túnel Nove de Julho (8,5%), Rua Augusta, Rua Pedroso e Rua São Joaquim (9%), Avenida São João, Viaduto Jaceguai e Rua Pires da Mota (10%), Túnel São João Paulo II (10,5%), Rua Galvão Bueno (11%), Ladeira General Carneiro (12%) e Ladeira Porto Geral (15%).

**Validação da atividade 03 (29/12/2026).** Feita primeiro no próprio Godot, no computador, e repetida no Galaxy S10 no mesmo dia, quando o aparelho voltou a estar disponível. No S10 passaram a conferência da malha, os percursos por todas as vias, as conversões, a borda e os saltos.

- **Grafo:** com túneis e viadutos separados, são 185 nós e 303 trechos, em um só componente, sem rua sem saída e sem trecho cuja falta isole uma região.
- **Circulação:** o hatch percorreu todas as vias de ponta a ponta, e também na volta as largas, os túneis e os viadutos (170 percursos, 57,1 km), além de 30 rotas sorteadas (43,0 km), sem ficar preso e sem bater em colisor invisível. O maior tranco fora das ladeiras com salto foi de 5,6 cm.
- **Borda:** 16 carros com nitro contra o perímetro, por 13,7 km, e nenhum saiu.
- **Cruzamentos:** 578 chegadas de rua com pontos de referência.
- **A rever, sem erro:** quatro curvas verticais ficaram com raio menor que a meta de 300 m: Túnel Nove de Julho (143 m), Viaduto Santa Ifigênia (107 m) e dois pontos do Viaduto Jaceguai (137 e 148 m). Nos percursos, não causaram voo nem impacto.
- **Outros veículos:** sedã, perua e van foram criados na atividade 06. A van repetiu todos os percursos, sem prender.

Mudanças de traçado são feitas na tabela de vias, seguidas de nova geração e validação. Editar a malha final à mão não é permitido, porque a próxima geração desfaz a edição. Arquivos e comandos estão no README, em "Malha viária".

### 4.5 Praça da Sé

É o centro do mapa e o ponto de partida de todas as partidas (seção 17.2). Uma área livre de 80 × 76 m, centrada em X = 0 e Z = 0, fica reservada para a largada circular dos dez veículos, sem edifício nem estrutura fixa, com inclinação de até 3%. As ruas em volta da praça levam a pelo menos nove saídas em direções diferentes, para não haver um único gargalo: Avenida da Liberdade, Rua Conselheiro Furtado, Rua Boa Vista, Rua XV de Novembro, Rua Direita, Rua Benjamin Constant, Rua Riachuelo, Avenida Rangel Pestana e Rua Tabatinguera.

A ambientação da praça (seção 5.6) deve conviver com a largada: nada indestrutível dentro da área reservada, e nenhum objeto sobre as posições dos veículos no início da partida.

### 4.6 Rua 25 de Março

**Atividades 12 e 13.** Regra especial e exclusiva desta rua:

- Os pedestres circulam pelas calçadas e também pela pista.
- Os veículos da inteligência artificial avançam lentamente, disputando espaço com a multidão.
- O objetivo é representar a característica comercial e movimentada da rua. O comportamento não se repete nas demais vias.
- A proteção contra atropelamentos (seção 13) vale integralmente.

**Situação (29/12/2026):** os veículos já andam ali a 2,6 m/s em média e no máximo a 3,3 m/s, e nenhuma outra rua tem essa velocidade. Desde a atividade 13 a multidão também usa a pista: no teste do computador, cerca de 60 pessoas passeiam ali em volta do jogador, entre calçadas, pista e lojas. Elas se afastam de quem se aproxima, como manda a seção 13.2, e em nenhuma outra rua se passeia no asfalto. Idosos, crianças, cadeirantes e quem leva cachorro ficam nas calçadas.

## 5. Modelagem e construção do cenário

### 5.1 Direção de arte

Realismo urbano estilizado, com Ananta como referência visual. Proporção de arquitetura próxima da realidade, detalhes seletivos, cores vivas controladas, silhuetas claras e aparência brasileira. Personagens com estética anime 3D (seção 13.5). A produção privilegia legibilidade, materiais e iluminação, não a quantidade de polígonos.

A Sé, o Mercado Municipal, viadutos, Copan, fachadas comerciais e o perfil de edifícios da Paulista servem como referências reais para ativos originais. Não é necessário modelar interiores. Marcas fictícias e nomes próprios do TRAMPO serão predominantes.

### 5.2 Sistema modular

Criar uma biblioteca combinável em Blender, exportada para Godot:

- Pavimento: reta, curva, cruzamento, faixa de pedestre, rotatória, rampa, ladeira, entrada de túnel e encontro com viaduto.
- Calçadas: trecho comum, esquina, rampa acessível, rebaixamento, piso tátil, praça e canteiro.
- Edifícios: térreo comercial, pavimentos repetíveis, fachadas, janelas, portas, marquises, coberturas e variações de altura.
- Infraestrutura: passarela, muro, pilares, guarda-corpo estrutural, postes, semáforos, ponto de ônibus e placas.
- Elementos vivos: bancas, lixeiras, carrinhos, barracas, árvores, vasos, cones, caixas, cavaletes, bancos e objetos urbanos.
- Marcos: peças únicas produzidas após aprovar o formato dos quarteirões.

Todo asset deve ter escala métrica, pivô correto, materiais padronizados, variações, collider separado e metadados de categoria física. Um modelo de janela não exige um nó separado para cada janela. Repetições serão instanciadas ou agrupadas por setor/material.

### 5.3 Três camadas de detalhe

1. Próxima: modelos com perfis e detalhes visíveis, materiais completos, colisores e interação quando aplicável.
2. Intermediária: geometria reduzida e materiais compartilhados. Poucos objetos pequenos ativos.
3. Distante: silhuetas, blocos consolidados, árvores simplificadas e fachadas sem física detalhada.

**Implementado (28/12/2026):** as três camadas existem, com distâncias por categoria em world/view/ranges.tres e por perfil gráfico. Ver a seção 20.5.

Usar LOD de malha, HLOD por grupo de quarteirão, instanciamento e ocultação por objetos opacos relevantes. Não unir a cidade inteira em uma única malha, pois isso prejudica o streaming, a ocultação e a manutenção. Evitar milhares de materiais quase idênticos.

### 5.4 Topografia e estradas

Primeiro congelar o blockout de vias, cruzamentos, inclinações, alturas e pontos de referência. Depois construir os assets ao redor das vias. A malha visual do asfalto e a malha de colisão precisam compartilhar as mesmas alturas, sem degraus invisíveis. O blockout de vias e alturas da atividade 03 está gerado e validado (seção 4.4) e fica congelado quando o idealizador o aprovar.

É proibido alterar automaticamente terreno, largura de rua, posição de edifícios aprovados ou toda a iluminação para acomodar um asset novo. Mudanças de topografia exigem revisão explícita. Importações de ativos não podem sobrescrever cenas já aprovadas.

### 5.5 Edifícios adjacentes e colisores

**Atividade 04.**

- Edifícios vizinhos compartilham o limite: o ponto final de uma fachada coincide com o ponto inicial da seguinte quando fazem parte de uma frente contínua. Sem frestas, buracos ou becos acidentais.
- Colisores estruturais simplificados e contínuos por trecho de quarteirão, independentes do detalhe visual da fachada.
- Nenhuma saliência ou quina física pequena capaz de prender o veículo. Ao raspar lateralmente numa fachada, o veículo continua seu deslocamento sempre que a geometria e o ângulo de impacto permitirem.
- As diferenças arquitetônicas visuais que dão identidade a cada edifício são mantidas.
- Atalhos e passagens entre prédios só existem quando planejados. Eles comunicam que são transitáveis com pedestres, árvores, bancos, postes, pombos, outros animais e demais elementos urbanos.

**Implementado em 29/12/2026.** Os prédios receberam a arquitetura na atividade 14, sem mudar a casca de colisão descrita aqui (ver "Arquitetura", abaixo).

- **Quarteirão fechado:** cada quarteirão é uma massa única, dividida em prédios que compartilham a parede. A frente fica 60 cm atrás da calçada. As esquinas são chanfradas e nenhuma reentrância estreita sobra na frente.
- **Colisor separado do desenho:** o que o carro toca é uma casca contínua por quarteirão, sem as divisões entre prédios, os recuos de altura e os detalhes da fachada. Desenho e colisor ficam a no máximo 1 cm um do outro na altura do carro.
- **Aberturas:** só existem as planejadas, que são praças, adros, marcos, acessos de túneis e viadutos e o Vale do Anhangabaú, aberto sob o Viaduto do Chá. Nenhuma tem menos de 5 m de largura. A escolha de atalhos entre prédios é do idealizador. Abrir os pontos turísticos ao carro, a pedido dele, criou duas passagens: da Avenida Paulista à Rua Antônio Carlos, pelo vão do MASP e pelo Mirante 9 de Julho, e da Rua Rui Barbosa à Rua São Carlos do Pinhal, pela Escadaria do Bixiga. Ele aprovou as duas em 29/12/2026.
- **Borda da cidade:** a fileira externa é um único colisor contínuo nos quatro lados.
- **Ajuste no hatch:** numa rua em subida, o motor de física parava o carro por completo ao raspar uma parede lisa. Isso foi desligado, e o carro preso num canto agora mostra a velocidade real. A física dos veículos continua sendo da atividade 06.

| Medida | Antes | Depois |
|---|---|---|
| Aberturas nas frentes dos quarteirões | 1.167 | 40, todas planejadas |
| Aberturas com menos de 5 m | 274 | 0 |
| Paradas do hatch raspando as fachadas | 239 em 56,9 km | 0 em 93,6 km |
| Triângulos na colisão dos prédios | 49.426 | 15.676 |
| Triângulos desenhados nos prédios | 49.426 | 59.125 |

O mesmo teste mediu as duas versões, no próprio Godot, no computador. O hatch também entrou em 126 cantos internos e saiu de todos. No Galaxy S10 passaram as mesmas verificações: entradas, vãos, degraus, objetos, cantos e o carro raspando nas três partes da cidade.

#### Arquitetura (atividade 14, 29/12/2026)

- **Prédios comuns:** 3.383, montados com um conjunto de 35 peças pintadas para o jogo: paredes, térreos, lojas, coberturas, letreiros, murais e pisos. Cada região tem a sua mistura: ecléticos, azulejos e art déco no Centro Histórico, painéis e varandas na República e na Consolação, vidro e granito na Paulista, sobrados no Bixiga e na Liberdade, galpões e lojas na 25 de Março e no Brás. Cor, peça, toldo, letreiro, varanda, caixa d'água e antena variam de prédio para prédio.
- **Lojas:** térreo comercial com vitrines, portas de enrolar, toldos e letreiros. Todos os nomes são fictícios.
- **Marcos:** 18, com modelo próprio: Catedral da Sé, Theatro Municipal, Mosteiro de São Bento, Terminal Parque Dom Pedro II, Mercado Municipal, Pátio do Colégio, Martinelli, Altino Arantes, Galeria do Rock, Copan, Edifício Itália, Terminal Bandeira, MASP, FIESP, Conjunto Nacional, Estação da Luz, Pinacoteca e Impostômetro. Os que são prédios ficam sobre um embasamento de 1 m, que coincide com a parede sólida.
- **Sem modelo próprio:** o torii da Liberdade, a igreja do Largo São Francisco e a do Patriarca, porque os seus lugares no mapa são praças abertas. A Escadaria do Bixiga é desenhada em degraus, sem modelo.

#### Pontos turísticos acessíveis de carro (pedido do idealizador, 29/12/2026)

As áreas turísticas têm que ser acessíveis de carro. A regra aplicada: numa praça ou num marco com área aberta, o carro entra e circula; num prédio, ele chega até a frente.

| Lugar | O que o carro faz |
|---|---|
| MASP | Entra pela Paulista, passa sob o vão livre, entre os quatro pilares, a escada e o elevador, e desce até o Mirante 9 de Julho. O piso acompanha a ladeira, que cai 7 m |
| Praça da Sé e demais praças | Entra por qualquer lado. Já era assim |
| Pátio do Colégio | Entra no largo em frente à igreja e dá a volta no monumento |
| Terminais Parque Dom Pedro II e Bandeira | Anda entre as plataformas. Pilares, bancos e guichês são sólidos |
| Escadaria do Bixiga | Sobe e desce os degraus, de uma rua à outra |
| Catedral, Theatro, Mosteiro, Mercado, Luz, Pinacoteca e os edifícios | Chega até a frente. O prédio é sólido |

Parque Trianon, FIESP e Conjunto Nacional ficam na fachada que fecha o mapa (seção 4.1.1): o carro chega só até a calçada em frente. O teste `blocks_visits` procura o caminho da rua até cada um dos outros 28 lugares e dirige até lá e de volta. Passou no computador e no Galaxy S10.

### 5.6 Praças e espaços públicos

**Atividades 13 e 15.** As praças são áreas urbanas vivas, e não vazios entre ruas. Elementos: árvores, bancos, carrinhos de vendedores, pombos, cachorros, gatos, pedestres, turistas, torcedores e elementos urbanos destrutíveis. Os NPCs circulam pelo interior das praças, e não somente pelas calçadas externas. A Praça da Sé concilia essa ambientação com a largada das partidas (seção 4.5).

**Calçamento (atividade 14, 29/12/2026):** as seis áreas verdes do mapa têm caminhos de placas de pedra, um largo central com mosaico de pedra portuguesa e canteiros de grama entre eles. Os dois mosaicos são desenhos próprios. Tudo fica no mesmo nível, então o carro passa por qualquer lugar, e as pessoas andam só pelos caminhos. Cada praça junta a mesma quantidade de gente de antes dos canteiros. Na Praça da Sé, o largo central tem 27 m de raio e nenhum canteiro, para caberem os dez veículos da largada.

**Ambientação (atividade 15, 29/12/2026):** nos canteiros das seis áreas verdes há 130 árvores, bancos voltados para os caminhos e carrinhos de ambulante, todos destrutíveis como os das calçadas. Ficam na grama, então não fecham os caminhos das pessoas nem a largada.

**Vegetação (30/12/2026):** o pacote principal de vegetação do TRAMPO é o **Stylized Nature MegaKit Standard, da Quaternius** (CC0, versão gratuita, https://quaternius.itch.io/stylized-nature-megakit). Não se misturam pacotes de vegetação de outro estilo. Onde este parágrafo difere dos anteriores, vale este.

- **Árvores finas (destrutíveis):** 5 modelos do kit, pré-cortados em três pedaços no Blender, nos mesmos lugares e com o mesmo colisor e a mesma quebra das antigas. A Praça da República é um bosque, com 249 delas nos canteiros.
- **Árvores grossas (indestrutíveis):** 2 modelos de tronco cinza e retorcido nas praças, e 353 árvores altas (cerca de 15 m) nas calçadas, no lugar de árvores finas. Têm uma camada de colisão própria e param o carro.
- **Arbustos, grama e flores:** só desenho, sem colisor. Canteiros no Vale do Anhangabaú, pé verde nas árvores de calçada e jardineira na Avenida Paulista. A Rua 25 de Março não recebe esses enfeites.
- **Árvore quebrada não volta** até o fim da partida (exceção à regeneração da seção 11). Longe de todos, os pedaços viram um desenho parado no mesmo lugar.
- **Vento e chuva:** o balanço é feito no shader, mais forte com chuva, e as superfícies escurecem e brilham quando molhadas. Folhas a poucos metros da câmera ficam ralas para não tapar a rua.
- **Feito por:** art/vegetacao/src/build.py (Blender), tools/flora.gd (lugares) e world/flora/. Depois de mudar o mapa, rodar tools/flora.gd de novo.

## 6. Texturas e materiais

### 6.1 Linguagem de materiais

A cidade não deve parecer um conjunto de cubos lisos ou um catálogo de fotografias. Asfalto, concreto, vidro, metal, cerâmica, tijolo, pintura e vegetação precisam reagir de maneira coerente à luz.

- Base color: tons consistentes, sem sombras de iluminação forte embutidas quando seria duplicada pela engine.
- Normal: detalhes de relevo fino, rachaduras, juntas e acabamento sem excesso de geometria.
- Roughness: diferenciação entre asfalto fosco, metal pintado, vidro, concreto e carroceria.
- Metallic: apenas materiais realmente metálicos.
- AO: sombreamento de cavidades moderado, especialmente fachadas, pneus e calçadas.
- Emissive: letreiros, pequenos efeitos e sinais onde necessário.

### 6.2 Método de produção

Usar materiais repetíveis, trim sheets, atlas de placas e comércio, variação por cor de instância, máscaras e decalques ou malhas finas para rachaduras, faixas e sujeira. Evitar uma textura exclusiva para cada prédio. Em fachadas repetidas, mudar cor, letreiro, marquise e composição sem multiplicar todo o conjunto.

Faixas iniciais propostas para teste, não limites finais: 256–512 px para props pequenos; 512–1024 px para fachadas repetíveis e veículos NPC; atlas de 1024–2048 px para kits, materiais compartilhados e carro principal. Textura especial maior somente se houver evidência visual e orçamento. Ativar mipmaps em materiais 3D e compressão de VRAM adequada a cada dispositivo; validar ASTC/ETC2 conforme o aparelho, sem presumir suporte universal.

Vidros de edifícios preferencialmente com reflexos aproximados e interiores escuros fictícios, em vez de transparência cara em centenas de janelas.

### 6.3 Materiais em uso

**TRAMPO Texture Library — aplicada em 01/01/2027 (inspirada em Horizon Chase 2).**

- **Biblioteca centralizada própria (`world/materials/trampo_library/`):** **58 materiais originais** distribuídos nas **15 categorias** do projeto (asfalto novo/antigo/desgastado/molhado, concreto/cimento/reboco, tijolos e blocos, calçadas e pedras portuguesas, fachadas, vidros/janelas, madeira, metais pintados e oxidados, pintura automotiva, pneus/borrachas, terra/grama/vegetação, plásticos, tecidos/roupas, alimentos/embalagens e sinalização/mobiliário urbano).
- **Direção artística aplicada:** aparência ilustrada e pintada à mão (*gouache* digital), detalhamento seletivo, **normal maps de baixa frequência** (sem ruído fotográfico), **ORM seletivo** e contraste figura-fundo entre pista cinza-ardósia aveludada, veículos vibrantes e fachadas quentes.
- **Produção híbrida (IA + Blender 5.3.1):** 11 *seeds* ilustradas geradas por IA (`art/trampo_texture_library/seeds/`) + síntese procedural estilizada e verificação *seamless* (`build_trampo_library.py`), arquivo mestre `art/trampo_texture_library/TRAMPO_Texture_Library.blend` e estudo artístico em `art/trampo_texture_library/ESTUDO_ARTISTICO_HC2.md`.
- **Otimização mobile (Godot 4.8 Forward Mobile, ETC2/ASTC + mipmaps):** resoluções padronizadas em `512`, `1024` e `2048 px`, **131 PNGs (24,22 MB em disco)** — redução de ~75% frente aos ~96 MB da biblioteca CC0 anterior — mais **2 atlases e 1 trim sheet compartilhados** (`trampo_atlas_props_urban` `2048×1024`, `trampo_trim_architecture` `2048×1024`, `trampo_atlas_ground_sp` `1024×1024`).
- **Integração em produção (sem alterar geometria, colisões, escala ou gameplay):**
  - Chão/ruas/calçadas/praças: `city_surface_materials.gd`, `texture_streamer.gd`, `city_roads.gdshader`, `world/gataki/paving.gdshader`, `world/gataki/roads.gd` e `street_style.gdshaderinc` (incluindo pedra portuguesa em ondas na Avenida Paulista e em arcos na Praça da Sé).
  - Fachadas (3.383 prédios e 18 marcos): `art/fachadas/src/paint.py` remapeado para a nova biblioteca e `world/materials/facades/cor.png` (8,6 MB) / `relevo.png` (1,8 MB) regenerados no Blender 5.3.1.
  - Veículos e props: `vehicle_materials.gd` e `props_textured.gdshader` conectados à nova biblioteca; `tools/flora.gd` atualizado.
- **Pessoas:** um material só, com sombreamento anime feito por conta própria no shader.
- **Validação no Mac (Godot 4.8, Metal 4.0 Forward Mobile, 1280×720):** **61,9 FPS**, `gpu 1,7 ms`, `render 2,1 ms`, `draws 168–275`, `tris ~190k`. **Pendente antes da distribuição:** a licença do pacote de veículos AWBMECREATIONS continua pendente de confirmação/substituição.

## 7. Iluminação, atmosfera, clima e efeitos

O jogo se passa sempre de dia, com aparência predominante de manhã. Não há partidas noturnas nem ciclo de dia e noite. A cidade deve ter contraste, sombras que dão profundidade e leitura instantânea do chão em qualquer clima.

- Luz direcional para o sol, sombras dinâmicas concentradas perto do jogador.
- Ambiente e céu para iluminar as áreas de sombra, sem preto absoluto.
- Verificar LightmapGI por setor para arquitetura estática e probes para veículos e personagens, considerando memória e transições de streaming. Como o clima muda durante a partida, a luz pré-calculada precisa servir às três condições.
- Reflexos aproximados por cubemaps/probes no veículo e em superfícies selecionadas.
- Sombras simplificadas sob veículos e pedestres, como fallback quando a qualidade dinâmica for reduzida. **Implementado:** a sombra real vai até a distância do perfil (0 a 110 m) e além dela cada veículo tem a sua mancha simples. Ver a seção 20.5.
- Névoa de distância sutil para dar profundidade ao skyline sem esconder a via.
- Fumaça de pneus, poeira, faíscas, estilhaços e rastros de nitro com duração e número limitados.

Godot Mobile é a primeira opção a validar no hardware real. Compatibility pode ser uma alternativa para aparelhos menos potentes, mas requer testes de materiais e iluminação. Não depender de efeitos exclusivos do Forward+ para a aparência principal do jogo.

### 7.1 Clima

**Implementado (29/12/2026).** Cada partida sorteia como começa e até duas mudanças, sempre um passo de cada vez (ensolarado, nublado, chuvoso), com transição de 40 s. O sorteio sai dos dados que todos os jogadores da partida já têm, então todos veem o mesmo céu. Mudam o céu, o sol e as sombras, a luz ambiente, a névoa, o asfalto molhado, a chuva que cai e o som. A aderência dos pneus não muda (seção 24, item 8).

**Atividade 16.** Três condições: ensolarado, nublado e chuvoso. A condição pode mudar gradualmente durante a mesma partida: uma partida pode começar ensolarada e terminar chuvosa.

As transições afetam progressivamente a iluminação, a cobertura de nuvens, a intensidade das sombras, a aparência do asfalto, a umidade das superfícies, as partículas de chuva e os efeitos sonoros.

- A leitura da pista, dos veículos, dos pedestres e da interface é preservada em todas as condições.
- O clima é o mesmo para todos os jogadores da partida, decidido pelo servidor.
- O áudio de chuva, vento e trovão já existe e espera por este sistema (seção 19).

## 8. Garagem, loja e seleção de veículo

### 8.1 Regra definida

Antes da partida, o usuário entra na loja/garagem e escolhe o veículo disponível com que deseja trabalhar. O veículo escolhido define as ofertas que podem ser feitas a ele e seu comportamento ao dirigir.

A posição do motorista nunca conta na capacidade de passageiros. Vagas de pessoas e de volumes são capacidades separadas. Os números expressam o máximo, não uma obrigação de levar todos.

| Veículo | Passageiros | Caixas/pacotes | Perfil esperado |
|---|---:|---:|---|
| Hatch | 3 | 2 | Leve, ágil, bom para ruas apertadas e trabalho pequeno |
| Sedã | 4 | 3 | Equilíbrio geral, bom para passageiros e volumes moderados |
| Perua | 4 | 4 | Versátil, boa para serviços com maior carga |
| Van | 1 | 10 | Pesada, grande capacidade de encomendas e menor agilidade |

Os quatro tipos estão confirmados. Não presumir quinto modelo até definição do idealizador. A posição individual dos passageiros no hatch e o desenho exato dos bancos serão detalhados na produção dos modelos; o sedã comporta um passageiro dianteiro e três traseiros.

### 8.2 Atributos de gameplay

| Atributo | Controle |
|---|---|
| Capacidade de passageiros | Inteiro por modelo, sem motorista |
| Capacidade de pacotes | Inteiro por modelo |
| Massa física | Maior para veículos mais pesados; influencia colisões, inclinação e saltos |
| Velocidade máxima | Individual por modelo |
| Aceleração | Individual por modelo |
| Agilidade | Curvatura, raio de giro e resposta ao controle |
| Frenagem | Curva coerente com o peso e a resposta arcade |
| Resistência a impactos | Diferença por massa e geometria sem dano destrutivo ao veículo do jogador |
| Dimensões | Afetam passagem por becos, distância de parada, colisões e perspectiva |
| Visual | Identidade própria, carroceria e detalhes diferenciados |

O hatch tende a se destacar na manobrabilidade, o sedã no equilíbrio, a perua na versatilidade e a van no volume. Isso é uma intenção de design, não uma tabela fechada de velocidades ou pesos. Não assumir que o sedã será sempre o carro mais rápido até os testes.

Todos compartilham os mesmos comandos e a mesma linguagem arcade. A dificuldade vem de escolhas, não de controles diferentes para cada carro. A van não pode ser tão lenta que deixe de ser divertida.

**Implementado na atividade 06 (29/12/2026).** Os quatro veículos existem e cada um é um arquivo editável em world/vehicles/. O controlador (world/car.gd) e os comandos são os mesmos para todos. Valores iniciais, medidos em piso plano no Godot:

| | Hatch | Sedã | Perua | Van |
|---|---:|---:|---:|---:|
| Massa | 1.000 kg | 1.200 kg | 1.350 kg | 1.900 kg |
| Velocidade máxima | 86 km/h | 92 km/h | 88 km/h | 79 km/h |
| Com nitro | 112 km/h | 119 km/h | 115 km/h | 103 km/h |
| Tempo até 90% da máxima | 2,7 s | 3,0 s | 3,1 s | 3,1 s |
| Distância para parar | 17 m | 20 m | 20 m | 20 m |
| Raio de giro a 29 km/h | 4,6 m | 4,9 m | 5,0 m | 5,7 m |
| Raio de giro na máxima | 23 m | 26 m | 26 m | 26 m |
| Largura × comprimento | 1,85 × 4,10 m | 1,85 × 4,65 m | 1,88 × 4,75 m | 2,00 × 5,20 m |

- **Garagem:** a Home abre uma tela com os quatro lado a lado, passageiros e caixas em destaque e quatro barras comparativas. A escolha fica guardada no aparelho. Os quatro estão liberados, porque a forma de desbloqueio continua a decidir (seção 24).
- **Modelos:** provisórios, feitos de caixas, como o resto do trânsito. A arte definitiva é da atividade 14.

### 8.3 Elegibilidade dos serviços

O servidor cruza os requisitos de passageiros e caixas de cada oferta com a capacidade do veículo e a mostra só aos jogadores elegíveis. Exemplo: um trabalho de quatro passageiros não aparece para hatch ou van; um trabalho de oito pacotes exige van entre os quatro modelos atuais; um trabalho de quatro caixas é possível com perua ou van. Se um serviço misturar passageiros e volumes, ambos os requisitos devem ser satisfeitos.

**Implementado (29/12/2026):** o servidor faz essa conta para cada oferta e cada jogador, e confere de novo no aceite.

Cada jogador tem um só serviço ativo por vez (seção 16.2). A troca de carro fica travada durante a partida e volta a ser possível na garagem. A forma de compra, desbloqueio ou empréstimo do veículo inicial permanece a decidir.

### 8.4 Equilíbrio econômico

Uma van pode receber trabalhos de maior quantidade, porém percorre trajetos mais lentamente e tem maior raio de giro. Hatch tende a completar serviços pequenos rapidamente. Sedã e perua devem ter nichos rentáveis. Avaliar faturamento por minuto em rotas comparáveis, não apenas valor por entrega. Nenhum veículo deve ser objetivamente superior em todos os serviços. Compras com dinheiro real, se existirem futuramente, não podem conferir vantagem competitiva.

## 9. Mecânica de direção arcade

### 9.1 Modelo escolhido

A condução precisa parecer física, sem exigir simulação de suspensão, pneus e motor em precisão automotiva. Recomendação: começar com controlador próprio sobre RigidBody3D, com detecção de solo por raios ou shapes, suspensão simplificada, forças controladas e correções suaves. Se experimentos demonstrarem que CharacterBody3D oferece maior previsibilidade, avaliar um controlador híbrido. Não vincular toda a jogabilidade a VehicleBody3D antes de validar a sensação: a documentação de Godot informa limitações conhecidas dessa classe.

Componentes do controlador:

- Aceleração e frenagem por curvas, não mudanças instantâneas de velocidade.
- Direção com ângulo ou velocidade angular reduzidos em alta velocidade.
- Força lateral de aderência calculada a partir da velocidade relativa ao carro.
- Deslizamento controlado quando o jogador solicita derrapagem.
- Suspenção visual e física simplificada, compressão em irregularidades e reação ao pouso.
- Centro de massa suficientemente baixo para estabilidade sem eliminar o balanço visual.
- Correção progressiva de inclinação e rolagem; evitar tombos acidentais constantes.
- Limite de velocidade terrestre por veículo e limites separados em salto/colisão.
- Detecção de solo e modo aéreo; o carro não recebe força de aceleração como se estivesse no chão.
- Assistência de recuperação nunca pode teletransportar o carro durante manobras normais.

**Implementado na atividade 06 (29/12/2026):**

- **Controlador:** CharacterBody3D com uma cápsula deitada. Foi mantido porque é previsível: 57 km de ruas por veículo testado, sem prender e sem bater em nada invisível. O carro do jogador nunca capota. Quem capota é o trânsito.
- **Aceleração e freio:** por curva. Puxa mais ao sair e freia mais perto de parar.
- **Suspensão:** quatro raios medem a rua sob as rodas. A carroceria inclina, afunda na freada e no pouso e balança no impacto. É só visual e não altera o movimento.
- **No ar:** o jogador ainda corrige um pouco a direção. Meio-fio não é rampa.

### 9.2 Controles mobile

Aceleração automática, direção manual, botão de freio e derrapagem com freio + direção. Quando praticamente parado, segurar o freio aciona a ré. Nitro com ativação manual.

O tocar e soltar deve responder imediatamente. Curva de input e suavização precisam ser mínimas; o jogador não deve sentir atraso para iniciar uma deriva. Não lotar a tela com marchas, acelerador, embreagem, mapa grande e menus.

**Atividade 07.** Três layouts, selecionáveis nas configurações:

| Layout | Grupo esquerdo | Grupo direito | Ordem da esquerda para a direita |
|---|---|---|---|
| 01, padrão | Virar à esquerda, freio | Freio, virar à direita | Virar à esquerda, freio, freio, virar à direita |
| 02, alternativo | Freio | Virar à esquerda, virar à direita | Freio, virar à esquerda, virar à direita |
| 03, invertido | Virar à esquerda, virar à direita | Freio | Virar à esquerda, virar à direita, freio |

A preferência é guardada no aparelho e restaurada nas próximas partidas.

**Implementado (29/12/2026):**

- **Configurações:** a Home abre uma tela com o desenho dos três layouts. A mesma tela tem o perfil gráfico, que antes ficava na Home, e a vibração.
- **Botões:** de 166 × 120 pixels de referência (quatro no layout 01, três no 02 e no 03), a 20 pixels da borda inferior.
- **Nitro (pedido do idealizador em 30/12/2026):** em nenhum layout tem botão no canto; a barra central de nitro e velocidade é o botão. No layout 01 o freio aparece nos dois polegares. Sobre a barra reta fica sempre a contagem em segundos: 5s com o nitro pronto, os 5 s de uso e os 30 s de recarga.
- **Um dedo, dois botões:** no layout 01, cada polegar tem uma seta e um freio. Tocar na divisa entre os dois aciona ambos, e assim um só polegar derrapa para aquele lado. Nenhum par com nitro faz isso, para não gastar nitro sem querer.
- **Vibração (pedido do idealizador em 29/12/2026):** toda batida vibra, conforme o tamanho do que foi atingido. Objeto grande vibra forte, objeto pequeno vibra fraco. Ligada por padrão, pode ser desligada. A tabela está na seção 18.6.
- **Testado com toques simulados:** ordem e lado dos botões em quatro formatos de tela e nos três idiomas, três dedos ao mesmo tempo, deslizar entre botões, pausa e resposta do carro. As mesmas verificações passaram no Galaxy S10. Conforto dos polegares e vibração precisam de uma pessoa com o aparelho na mão.

### 9.3 Nitro

Ativação manual, +30% de velocidade máxima durante 5 segundos e recarga completa em 30 segundos. A barra enche progressivamente na recarga e esvazia progressivamente no uso (seção 18.5). O ganho foi reavaliado com os quatro veículos na atividade 06 e mantido: a ordem entre eles não muda com nitro, e todos completam os saltos e os percursos. Nitro não torna o carro imune a barreiras estruturais nem altera a proteção de pedestres.

### 9.4 Derrapagem e frenagem

A derrapagem inicia com comando intencional em movimento e direção lateral. Reduzir aderência lateral, preservar controle do ângulo e tornar a recuperação explícita quando o jogador solta o freio. O carro não deve girar sozinho indefinidamente nem perder toda a velocidade. Frear bem para embarcar ou entregar é uma habilidade do jogo.

## 10. Física de colisões e vantagem do jogador

### 10.1 Princípio

A física segue regras reconhecíveis de velocidade relativa, massa, direção, ângulo e ponto de impacto. Depois aplica uma assimetria planejada: o trânsito NPC e objetos urbanos reagem com muito mais intensidade do que o veículo do jogador, desde que a interação permaneça visualmente coerente.

A vantagem é uma regra de colisão, não a alteração arbitrária da massa do jogador para todos os sistemas. O veículo do jogador deve parecer diferente ao bater em uma moto e em um caminhão.

### 10.2 Matriz de impacto

| Alvo | Impacto leve | Impacto em alta velocidade | Reação do jogador |
|---|---|---|---|
| Moto leve | Desloca e inclina | A moto, sem ocupante em risco, desliza ou voa com rotação | Tranco pequeno |
| Hatch/veículo leve | Sai da faixa, derrapa | Gira, levanta ou capota | Perda reduzida de velocidade |
| Carro de massa próxima | Desloca lateralmente, pode girar | Capotamento ou lançamento plausível em função de ponto e ângulo | Recuo moderado e controle preservado |
| Carro maior/perua | Guinada e deslocamento | Rotação, elevação e eventual capotamento | Tranco mais perceptível |
| Van/caminhão | Reage com peso e pouca rotação | Desloca, inclina ou gira conforme energia; não deve voar como um cone | Tranco forte, desaceleração perceptível |
| Ônibus/carga muito pesada | Resposta contida | Reação de massa elevada, colisão espetacular sem lançamento arbitrário | Pode reduzir bastante velocidade, sem dano permanente |
| Estrutura | Colisão sólida | Veículo desvia ou perde velocidade | Nunca atravessa prédio, muro ou limite |

Os resultados são graduais e condicionais: nem toda raspada produz capotamento, nem todo impacto frontal permite continuar a plena velocidade. Um choque lateral na roda ou fora do centro produz torque maior do que um toque no centro do para-choque. Uma batida leve não deve ativar a animação máxima. Para motos, bicicletas ou veículos abertos, o condutor humano deve escapar, desaparecer apenas fora de visão ou ser protegido por animação/estado antes da reação exagerada do veículo; não há atropelamento ou ferimento visível.

**Medido na atividade 06 (29/12/2026).** Cada impacto usa o ponto e a direção reais do contato. Os multiplicadores por categoria são arquivos editáveis em world/impacts/. Hatch a 86 km/h:

| Alvo | Batida cheia: velocidade que o jogador mantém | Velocidade do alvo | Raspada de 12 cm: jogador mantém | Raspada: o alvo sai do chão |
|---|---:|---:|---:|---|
| Moto | 98% | 27 m/s | 100% | Até 1,2 m |
| Carro | 89% | 24 m/s | 99% | Não |
| Van | 74% | 20 m/s | 100% | Não |
| Caminhão | 36% | 8,5 m/s | 99% | Não |
| Ônibus (atividade 12) | 35% | 8,3 m/s | 99% | Não |

- **Antes desta atividade,** a mesma raspada lançava o carro a quase 3 m de altura e tirava metade da velocidade de quem raspava num caminhão.
- **Massa do jogador:** a van perde menos velocidade do que o hatch e empurra mais. No caminhão, mantém 52%.
- **Ponto do impacto:** batida na roda faz o veículo girar. Batida lateral forte o faz rolar. A 22 km/h, nenhum veículo sai do chão.
- **Caminhão:** desloca e gira, mas nunca voa nem capota.

### 10.3 Resolução técnica proposta

1. Classificar as duas entidades, suas massas de gameplay, proteção, estado, velocidade e tipo de contato.
2. Calcular velocidade relativa ao longo da normal do contato, razão de massas e energia aparente disponível.
3. Aplicar impulso e torque ao NPC ou prop, considerando ponto de contato. Favorecer respostas visuais agressivas sem quebrar estabilidade da simulação.
4. Aplicar resposta reduzida e limitada ao jogador, em vez de repassar integralmente a reação do NPC.
5. Garantir que a resposta customizada não some duas vezes o impulso do solver do motor. Definir estratégia única de tratamento, sincronizar o evento no passo de física e evitar reprocessar o mesmo impacto.
6. Ativar CCD ou testes de colisão varridos para veículos rápidos e objetos críticos, e impedir atravessamento de paredes.
7. Disparar partículas, impacto sonoro, leve vibração e reação da câmera proporcionais à intensidade.
8. Recuperar controle, corrigir inclinação excessiva gradualmente e preservar as regras de borda.

**Retorno (atividade 06):** lascas, poeira do pouso, fumaça dos pneus e tremor da câmera, proporcionais à força. No máximo 72 partículas pequenas, todas com menos de 1 s de vida, em quantidade definida pelo perfil gráfico. A vibração do aparelho segue o tamanho do objeto (seção 18.6).

A massa física é parâmetro do modelo; multiplicadores por categoria são dados editáveis. Fixar valores depois de medir colisões, não antes. Nunca aplicar o multiplicador de vantagem a pedestres, animais, limites do mapa ou de forma injusta entre jogadores no multiplayer.

### 10.4 Danos e recuperação

O veículo do jogador não é destruído e não perde permanentemente a capacidade de entregar serviços por acidentes. Nenhum veículo apresenta dano visual ou mecânico; impactos são comunicados por movimento, som e partículas externas. Veículos NPC capotados ou deslocados entrarão em estado físico, repouso, recuperação/limpeza e retorno ao pool. Evitar reciclagem diante da câmera.

O multiplayer exige regra específica para jogador contra jogador, preferencialmente simétrica e limitada, para evitar vantagem por latência, mass hacking ou imobilização repetitiva. A massa e os atributos do veículo continuam relevantes; decisões sobre ataques intencionais a outros jogadores permanecem em aberto.

**Regra atual (pedido do idealizador em 29/12/2026).** A batida entre jogadores é igual à batida num veículo NPC, mas com a física do carro de jogador. Ela substitui a regra fraca da atividade 08, que limitava o empurrão a 9 m/s.

- **Quem é atingido é arremessado.** Recebe a mesma parcela da velocidade que um veículo NPC do mesmo peso receberia (seção 10.2).
- **Quem bate perde pouco.** Mantém cerca de 90% da velocidade contra um carro e 81% contra uma van.
- **De frente, os dois sentem.** Cada um conta como quem bate na proporção da velocidade que trouxe. Dois carros iguais, na mesma velocidade, param um ao outro.
- **Física de jogador.** O carro atingido desliza de lado, gira até cerca de 45° e pode sair um pouco do chão. Ele nunca capota nem vira destroço. Os pneus voltam a segurar em até 1,3 s, e a direção responde o tempo todo.
- **Som, faíscas, tremor e vibração** são os mesmos da batida num veículo NPC. Antes, a batida entre jogadores não tinha som.
- **Quem embarca passageiros** pode ser arremessado para longe do ponto. O embarque é interrompido e o carro precisa voltar.
- **Proteções:** os mesmos dois carros só voltam a se bater depois de 0,5 s. Depois de 1,2 s encostados, passam um pelo outro. O servidor confere a distância e a velocidade, e decide quem bateu em quem.
- **Sem punição nem recompensa** por bater em outro jogador. Isso continua a confirmar jogando.

| Batida a 24 m/s (86 km/h) em carro parado | Velocidade de quem foi atingido: jogador | A mesma batida em NPC |
|---|---:|---:|
| Hatch em hatch, por trás ou de lado | 23 m/s | 22 m/s |
| Van em sedã | 24 m/s | 26 m/s |
| Hatch em van | 14 m/s | 18 m/s |

**Carro abaixo do asfalto (29/12/2026).** Um veículo solto em cima do carro do jogador podia empurrá-lo através do chão. O carro que passa mais de 1 m abaixo do asfalto, sem piso embaixo, volta para cima dele no mesmo lugar. Antes ele caía até o limite inferior do mapa e, numa partida em rede, podia ficar preso ali até o fim.

## 11. Destruição ambiental

A sensação de quebra-quebra é requisito central. A maior parte dos objetos urbanos menores deve responder ao jogador, e não parecer presa ao chão.

| Classe | Exemplos | Resposta |
|---|---|---|
| Leve | Cones, caixas, lixo, pequenos cavaletes | Deslocar, quicar, voar |
| Média | Lixeira, vaso, carrinho de comida, banca portátil | Tombar, deslizar, desprender partes |
| Pesada destrutível | Postes de altura/forma selecionada, semáforos, árvores de rua selecionadas, estruturas leves | Dobrar, quebrar na base, cair ou separar em partes simplificadas |
| Frágil | Vidros e placas pequenas onde cabível | Trocar por estado quebrado, estilhaços visuais |
| Estrutural | Edifícios, pilares, muros de borda, guarda-corpos de segurança, grandes árvores não destrutíveis | Colisão permanente e sólida |

Nem tudo pode ter física ativa o tempo todo. O cenário estático é a base; objetos interativos tornam-se físicos quando atingidos. Construções permanentes não se destroem porque isso abriria buracos no mapa, quebraria rotas e invalidaria a lógica de navegação.

### 11.1 Implementação proposta

Ativos interativos possuem estado intacto, acionado, destroçado e recuperado. Modelo intacto estático com colisor simples; no impacto, trocar por conjuntos de peças previamente preparados, cada uma com colisor convexo ou primitivo e tempo de simulação limitado. Usar pool de destroços e partículas. Destruição pequena pode ser totalmente visual sem física de fragmentos.

Evitar geração de malha quebrada em tempo real no telefone, física de centenas de estilhaços ou folhas individuais. Uma árvore cai como tronco e copa simplificados; um poste pode dobrar/quebrar em pontos predefinidos; carrinho separa componentes grandes e partículas, sem modelar cada utensílio. Cortar ou desativar simulação quando sai do raio relevante, após repouso e fora da visão. Não apagar objetos enquanto o jogador observa. Regeneração dos props segue a regra autoritativa por setor definida abaixo; reciclagem do tráfego ocorre fora de vista.

### 11.1.1 Regras definitivas de representação e regeneração

Veículos, edifícios e asfalto não sofrem danos. Calçadas podem ter elementos superficiais quebráveis, sem alterar a geometria navegável. Cones, grades leves, postes, árvores finas, carrinhos de comida e decoração urbana são interativos. Árvores grossas, pilares e barreiras estruturais são indestrutíveis; a aparência deve comunicar resistência antes do impacto. Um impacto em estrutura sólida pode parar o veículo.

Cada prop destrutível tem três representações obrigatórias: impostor distante (imagem/billboard), modelo 3D intacto próximo e modelo 3D pré-fraturado idêntico ao intacto, com partes separadas (três como referência inicial, ajustável por asset). LOD intermediário é opcional. Trocar intacto por fraturado no mesmo transform, sem salto visual, aplicando impulso aos fragmentos. Cones podem simplesmente deslocar-se. Fragmentos repousam e deixam de consumir física ativa; não fraturar malhas em tempo real.

O servidor da partida mantém identificador, setor, estado e revisão de cada prop alterado. Todos os jogadores relevantes recebem o mesmo evento de quebra; fragmentos cosméticos são simulados localmente. Obstáculos que afetam a circulação têm estado físico coerente com a autoridade do servidor. Jogadores que chegam depois recebem o estado atual do setor. Regenerar somente após ausência de todos os jogadores na região e na margem de visibilidade durante intervalo configurável, inicialmente 30 segundos. Reiniciar a contagem se alguém retornar. Não restaurar diante de jogadores, nem sobre veículos; invalidar eventos antigos por revisão. A regeneração vale dentro da mesma partida; nova partida inicia com cenário intacto. Estado de destruição é temporário e não pertence ao Firebase/SQLite de perfil.

**Implementado (28/12/2026):** world/ruins.gd registra identificador, setor, estado e revisão de cada prop quebrado, ignora eventos com revisão antiga e entrega o estado de um setor a quem chega depois. O lugar fica vazio de perto e de longe, e o objeto só volta após 30 s sem nenhum jogador a menos de 60 m, fora da vista e com o lugar livre. Desde a atividade 08, o servidor mantém esse registro e o envia a todos. Quem quebra vê a quebra na hora, e os outros a recebem em seguida. Fragmentos: no máximo 45 ao mesmo tempo e 4 quebras por passo, repouso forçado após 20 s ou a mais de 120 m do jogador mais próximo, e desenho até 120 m.

### 11.2 Orçamento de caos

Limitar por frame os eventos de quebra, corpos em movimento e efeitos. Priorizar contato próximo ao jogador e à câmera, com secundários tratados visualmente. Colisão em cadeia continua válida dentro do orçamento. Ao atingir o teto, degradar fragmentos e efeitos, NÃO remover o tráfego principal ou reduzir automaticamente a vantagem do jogador; colisões continuam funcionais com representação mais simples.

## 12. Trânsito urbano

### 12.1 Requisito de densidade

Trânsito constante é obrigatório. São Paulo vazia descaracterizaria o TRAMPO. A cidade precisa ter carros particulares, utilitários, motos, ônibus, caminhões, veículos estacionados, filas, semáforos e mudanças de faixa. O jogador pode aproveitar espaços, contramão, calçadas livres e atalhos, mas sempre encontrará obstáculos interessantes.

Não basta criar veículos que andem aleatoriamente. A direção normal dos NPCs contrasta com o caos causado pelo jogador.

### 12.2 Sistema de vias para NPCs

- Grafo dirigido por faixa, com curvas suaves, sentidos de circulação, conexões de conversão, zonas de espera e pontos de spawn/saída.
- Semáforos, prioridade em cruzamentos e distâncias mínimas da fila.
- Variação de velocidade e intenção; veículos freiam e reagem aos obstáculos.
- Rotas consistentes sem teleportes ostensivos, com trocas de faixa controladas por disponibilidade de espaço.
- Veículos de emergência/eventos especiais ficam como expansão, não condição para lançar o núcleo.

Trânsito pode ser cinemático enquanto segue normalmente sua faixa, evitando simular suspensão de todos os carros. Perto do jogador, veículos controlados por IA mantêm colliders relevantes. Ao sofrer impacto, entram em estado físico temporário, com transição que preserva velocidade e orientação. O controlador de faixa fica desativado enquanto o veículo está capotando; ele não deve lutar contra a simulação física. Ao recuperar ou sair da área de interesse, é reciclado.

**Implementado (atividade 12, 29/12/2026):**

| Item | Regra |
|---|---|
| Faixas | Até três por sentido, conforme a largura e a pintura da via. A Avenida Paulista e a 23 de Maio têm três |
| Túneis e viadutos | O trânsito passa nos dois sentidos pelos dois túneis e pelos cinco viadutos, na altura da própria pista. Antes, nenhum veículo entrava neles |
| Ônibus | 1 em cada 20 veículos, com 10,4 m, em três pinturas. Preferem as vias largas |
| Veículos compridos | Ônibus e caminhões só fazem conversões em que não encostam em quem espera no cruzamento. O mapa de ruas guarda por quais faixas eles sempre têm saída |
| Estacionados | Até 8 dos 60 veículos, junto ao meio-fio, nas 88 vias com espaço ao lado da faixa. Nunca a menos de 15 m da esquina nem no ponto de um serviço |
| Velocidade | Cada via tem a sua (abaixo), e cada motorista anda de 14% mais devagar a 10% mais rápido (motos, até 20%), com limite de 12,5 m/s |

| Tipo de via | Velocidade |
|---|---:|
| Túnel | 12 m/s |
| Viaduto | 11 m/s |
| Avenida principal e via periférica | 10,5 m/s |
| Avenida secundária | 9,5 m/s |
| Transversal | 8,5 m/s |
| Rua local | 8 m/s |
| Residencial e atalho | 7 m/s |
| Rua comercial | 5 m/s |
| Rua 25 de Março | 2,8 m/s |

### 12.3 Densidade proporcional ao mapa

Com a área reduzida de 4 km² para 2 km², a quantidade total de veículos do trânsito e de pedestres é 50% da configuração anterior, o que mantém a densidade média por área. A redução não pode produzir uma cidade vazia.

Usar zonas de interesse da câmera e do jogador. Priorizar tráfego nas vias visíveis e conectadas, manter corredores livres de forma natural e preservar circulação fora da tela em simulação simplificada. O spawn deve ser fora do campo visual, respeitando espaço, direção, colisão e a projeção de movimento. Despawn nunca perto de uma colisão visível.

**Implementado (28/12/2026):** a simulação tem três níveis pela distância ao jogador mais próximo (world/tiers.gd). Até 40 m, todos os passos. Até 110 m, um passo em cada 2 e um terço das decisões. Além disso, um passo em cada 6 e um sexto das decisões. O nível nunca depende do que está na tela, para que todos os aparelhos e o servidor cheguem ao mesmo resultado.

**Implementado (29/12/2026):** quantidades globais reduzidas à metade. São iguais em todos os perfis gráficos, porque mudam a partida.

| Quantidade ativa | Mapa de 4 km² | Mapa de 2 km² |
|---|---|---|
| Veículos do trânsito | 120 | 60 |
| Pedestres caminhando | 270 | 135 |
| Grupos conversando | 44 | 22 |
| Barracas com vendedor e cliente | 14 | 7 |
| Carrinhos de ambulante | 8 | 4 |
| Garis | 8 | 4 |
| Cães soltos | 24 | 12 |
| Gatos | 12 | 6 |
| Bandos de pombos | 12 | 6 |
| Pessoas em volta do jogador (Paulista, centro, República, Sé) | 314, 413, 369, 415 | 157, 170, 170, 139 |
| Animais em volta do jogador (mesmos lugares) | 98, 182, 173, 186 | 71, 101, 100, 97 |
| Lugares de objetos no mapa inteiro | 11.270 | 7.659 (eram 7.846 antes da atividade 04) |

O trânsito e as pessoas acompanham o jogador em vez de se espalhar pelo mapa inteiro. Por isso a metade global também aparece como metade em volta do carro. Os 60 veículos são o máximo por jogador e incluem os estacionados. O ajuste dos veículos por região está na seção 12.3.1, e o das pessoas, na seção 13.4: os lugares movimentados recebem mais gente, dentro do mesmo total.

Em hardware limitado, simplificar geometria, frequência da IA e partículas antes de deixar São Paulo deserta.

### 12.3.1 Perfis regionais

**Atividades 12 e 13.** A densidade é distribuída conforme a característica de cada região, dentro do orçamento de desempenho:

| Região | Característica |
|---|---|
| Praça da Sé | Grande concentração de pedestres e turistas |
| Avenida Paulista | Grande concentração de pedestres e trânsito |
| Rua 25 de Março | Concentração excepcional de pedestres (seção 4.6) |
| Ruas transversais | Menor circulação |
| Ruas residenciais | Menor densidade de veículos e pessoas |
| Praças | Concentração de pessoas, animais e atividades |

**Veículos, implementado na atividade 12 (29/12/2026).** Cada tipo de via tem um peso, e a quantidade em volta do jogador depende das vias que estão a até 175 m dele: um veículo para cada 45 m de faixa de avenida, e menos nas vias calmas, até o máximo de 60.

| Lugar | Veículos em volta do jogador |
|---|---:|
| Avenida Paulista, República, Liberdade e 25 de Março | 60 |
| Glicério | 41 |
| Praça da Sé | 40 |
| Ruas residenciais do Brás | 25 |

Dois terços do mapa chegam aos 60. Medido em simulação de 100 s em cada um de 15 lugares, há de 15 a 22 veículos por quilômetro de faixa nas avenidas e de 2 a 8 nas ruas calmas.

### 12.4 Congestionamento divertido

Trânsito denso não significa bloquear todas as pistas indefinidamente. Garantir espaços para manobra, rotas alternativas e comportamento que gere oportunidades. Semáforos e veículos formam congestionamentos temporários distribuídos. Após batidas, liberar a circulação e impedir acúmulo de dezenas de carros capotados em um único cruzamento durante toda a partida.

**Implementado (atividade 12, 29/12/2026):** até dez veículos batidos por jogador ficam onde caíram enquanto alguém puder vê-los. Do décimo primeiro em diante, saem de cena depois de 1 s fora da vista e a mais de 14 m. No teste, vinte veículos amontoados atrás do carro voltaram a dez em 3 s. Quem espera demais por uma conversão escolhe outra: a maior espera medida foi de 47 s.

## 13. Pedestres e animais

### 13.1 Regra absoluta

Adultos, crianças, idosos, pessoas com deficiência, cadeirantes, policiais, torcedores e animais podem estar na cidade. Nenhum pode ser atropelado, sofrer ragdoll provocado por um veículo, ser arremessado, ferido ou render pontos por uma situação de perigo. Não existe mecânica de atropelamento. A regra é universal e vale para o jogador, o trânsito, os destroços e qualquer objeto arremessado numa colisão.

Não são permitidos:

- Atropelamentos físicos e danos aos NPCs.
- NPCs arremessados por veículos ou objetos.
- Sons de impacto corporal, sangue e reações de morte.
- Veículo parado ou desacelerado por colisão com pessoas ou animais.

### 13.2 Esquiva

Todos os NPCs e animais tentam desviar dos veículos.

1. Prever a região que o veículo vai varrer, incluindo largura, curva, ré, nitro e salto.
2. **A reação visível começa quando o veículo está a cerca de 2 metros**, considerando a trajetória de aproximação. Quem não está no caminho não reage. Não iniciar fugas antecipadas, a cinco ou dez metros.
3. Escolher um lugar seguro ao lado, considerando outros agentes e veículos.
4. Usar animação de surpresa e deslocamento coerentes com a mobilidade de cada um: cadeirantes manobram a cadeira, idosos se afastam no próprio ritmo. Animais fogem, não falam.
5. Depois da ameaça, retomar a atividade urbana e, quando adequado, reclamar (seção 19.2).

### 13.3 Última barreira

Se não houver espaço ou tempo para a esquiva, **o veículo atravessa o NPC sem colisão física**. O veículo não freia, não desvia sozinho e não perde velocidade; o NPC não é empurrado, não cai e não se machuca. O mesmo vale para destroços, postes e veículos lançados.

Categorias físicas e filtros de colisão separam seres vivos de tudo o que se move. A travessia é o último recurso: a esquiva continua sendo a resposta normal, e a multidão não deve parecer um conjunto de fantasmas.

**Situação (29/12/2026):** a regra da versão 2.1, com reação antecipada e veículo que cedia, saiu do jogo. A pessoa reage quando o veículo chega a cerca de 2 m e só se estiver no caminho dele. Se não der tempo, o veículo passa, e a condução fica igual à de uma rua vazia. O teste põe pessoas na frente do carro, já a 2,5 m. Até 22 km/h ele atravessou 1 de 24; entre 43 e 108 km/h, 15 de 58. A quantidade muda um pouco a cada sorteio.

### 13.4 Navegação

Os NPCs não ficam limitados às calçadas. Usam calçadas, faixas de pedestres, áreas internas de praças, caminhos de parques, rotas alternativas planejadas e áreas comerciais caminháveis. As travessias convencionais respeitam os semáforos. A Rua 25 de Março segue a regra própria da seção 4.6.

Agentes esperam para atravessar, conversam, carregam sacolas, usam cadeira de rodas, saem de lojas e passeiam com animais. Pedestres distantes podem ser aglomerados com atualização e animação reduzidas. Não eliminar multidão para resolver um problema de efeitos.

**Situação (29/12/2026):** além das calçadas e das faixas, as pessoas andam por dez praças (Sé, República, Roosevelt, Dom Orione, Liberdade, Patriarca, Ramos de Azevedo, Bandeira, Largo São Francisco e Vale do Anhangabaú) e pela pista da Rua 25 de Março. Há 2.283 portas de loja por onde elas entram e saem, as mais próximas desenhadas com a porta aberta. Os lugares movimentados recebem mais gente: Praça da Sé, 25 de Março e Avenida Paulista. As vagas de largada na Praça da Sé ficam livres de grupos parados. As praças são calçadas desde a atividade 14, e as pessoas andam pelos caminhos, fora dos canteiros (seção 5.6).

O comportamento de reclamação é humor urbano, não incentivo a perseguir pessoas. Não conceder bônus, multiplicadores, dinheiro ou conquistas por assustar pedestres.

### 13.5 Personagens

**Atividades 13, 14 e 15.** Estética anime 3D, coerente com a referência visual. Muitos tipos, idades e roupas, com personagens originais. Não há bebês.

**Situação (30/12/2026):** os 19 tipos de pessoa passaram a ser modelos criados no VRoid Studio, com os rostos, cabelos e roupas que a ferramenta oferece, sem fantasias. Pele, cabelo e cor das roupas continuam vindo das tabelas do jogo, e o esqueleto, as animações, os acessórios (bolsas, chapéus, óculos, bengala, vassoura, cadeira de rodas) e as regras não mudaram. Os animais continuam os feitos por código. Em 30/12/2026, no Galaxy S10, o FPS da Paulista, do Centro e da Sé ficou parecido com o do elenco anterior (duas medições de cada; de 24 a 31 FPS). As suítes de multidão têm falhas que mudam com o sorteio e, em 24 sorteios no Mac, não são mais frequentes com o elenco novo.

**Situação anterior (29/12/2026):** os 16 tipos de pessoa tinham o rosto no estilo anime: olhos altos com íris grande e brilho, nariz e boca simples, queixo fino e cabeça um pouco maior que a real. O corpo, o esqueleto e as animações não mudaram.

**Atividade 15 (29/12/2026):** há um policial a pé, de uniforme azul-escuro e boné, sem brasão nem nome de corporação; as crianças usam uniforme escolar branco com faixa azul-marinho e filete vermelho; e há torcedor e torcedora dos quatro clubes, **só com as cores, sem escudo, patrocínio ou letras**. Uniformes e camisas são provisórios até chegarem as artes do idealizador.

**Torcedores (31/12/2026):** a concentração de torcida numa praça foi retirada a pedido do idealizador. Torcedores dos quatro clubes e do Brasil, adultos e crianças, ficam sorteados pela multidão, com as camisas das artes dele, sem escudo, patrocínio ou letras.

| Grupo | Definição |
|---|---|
| Crianças | Sempre com uniforme escolar inspirado na rede municipal de São Paulo, com desenhos fornecidos pelo idealizador. Variam aparência, mochila, cabelo e calçado |
| Policiais | Caminham por ruas e praças, só como ambientação. Sem perseguição, prisão, nível de procurado, multa ou combate |
| Torcedores | Corinthians, Santos, São Paulo e Palmeiras, com camisas fornecidas pelo idealizador |
| Pessoas com celular | Presença significativa de NPCs que caminham usando o celular, com posturas e comportamentos variados |
| Animais | Cachorros, gatos e pombos. Pombos levantam voo quando um veículo se aproxima |

**Eventos de torcida.** Concentrações aleatórias de torcedores em espaços públicos. O sistema sorteia se o evento ocorre, o horário na partida, o local e a torcida. Cerca de 40 torcedores é a referência inicial, sujeita à validação de desempenho.

**Direitos.** Uniformes, escudos e marcas dos clubes precisam ter o direito de uso verificado antes da distribuição comercial.

### 13.6 Animações

**Atividade 13.** O [Mixamo](https://www.mixamo.com/) é uma das fontes de animações humanas, respeitando suas condições de licenciamento.

Preparar: parado, caminhando, correndo, pulando, usando celular, entrando e saindo do veículo, entregando e recolhendo objetos, gesticulando, reclamando, xingando, tropeçando, caindo e rolando no chão. **Quedas e rolamentos nunca são reação a um veículo.**

A velocidade de deslocamento acompanha a reprodução da animação, para que ninguém deslize pelo chão.

**Situação (29/12/2026):** todos os movimentos da lista existem. Foram feitos por código próprio, com o mesmo esqueleto dos personagens. Em 30/12/2026, parado, espera, conversa, andar, correr, celular, sacola, gestos de reclamação, entrega, embarque, pulo de alegria, tropeço e rolamento das pessoas passaram a vir do Mixamo, com comemoração, palmas, dança, discussão e boxe sem contato novos. Bengala, vassoura, cadeira de rodas, animais, susto e salto de esquiva continuam com o código próprio. Novos nesta atividade: usar o celular parado e andando, levar sacola, entregar e recolher, entrar e sair do veículo, pular, tropeçar, e cair rolando. Reclamar e xingar têm um gesto cada, com a fala nos balões. Ainda em 30/12/2026, entrar e sair do veículo passou a ser o movimento completo, pelo lado da porta, e há gente sentada nos bancos, que senta e levanta. A porta que abre fica para os veículos novos.

- Só quem combina com o movimento o faz: idosos, gari e cadeirante não tropeçam nem pulam, e só cinco tipos jovens caem e rolam.
- Tropeços e quedas são raros e só acontecem longe de qualquer veículo em movimento.
- Quem compra num carrinho ou numa banca troca a mercadoria com o vendedor.
- O teste mede os pés de todas as pessoas a cada passo, em cinco lugares da cidade, e não encontra deslizamento.

## 14. Rampas, saltos e verticalidade

Rampas e ladeiras fazem parte da arquitetura jogável: descidas do Centro, acessos de viaduto, conexões urbanas, estacionamentos simplificados e obras com estruturas próprias. Não haverá botão dedicado de salto no desenho inicial. O salto acontece quando o veículo alcança a borda em velocidade adequada.

- Modelar transições de inclinação progressivas, sem degrau invisível.
- Definir entrada, velocidade de compromisso, saída, trajetória e zona de pouso. Permitir rota alternativa pelo solo.
- Calcular velocidade vertical a partir da inclinação e da velocidade de saída, com assistência limitada para preservar uma trajetória satisfatória e evitar saltos imprevisíveis.
- Durante o voo, permitir controle aéreo modesto, sem transformar o carro num veículo voador.
- No pouso, detectar solo, amortecer, preservar a velocidade horizontal na medida do possível e tocar efeitos relevantes.
- Evitar criar rampas cuja aterrissagem atravessa a borda, termina em pedestres ou exige posição precisa impossível no touch.
- Distinguir rampas válidas de cones/props e de colisores de calçada. Um cone não deve catapultar o veículo como uma rampa.

**Ladeiras com salto (atividade 03, 29/12/2026).** Seis ladeiras terminam em quebra 18 m antes do meio do cruzamento de cima, e a zona de pouso é o próprio cruzamento, plano: Rua Itapeva, Rua Santo Antônio, Rua Frei Caneca, Rua Pamplona, Rua Junqueira Freire e Ladeira Porto Geral. O salto acontece na subida. Medido com o hatch e a física atual, sem alterá-la:

| Velocidade | Tempo no ar | Distância | Altura |
|---|---|---|---|
| 86 km/h | 0,50 a 0,53 s | 12 a 13 m | 0,6 a 0,7 m |
| 112 km/h, com nitro | 0,62 a 0,67 s | 19 a 21 m | 1,0 a 1,2 m |

**Revisto na atividade 06 (29/12/2026).** O carro decola onde a rua cai mais depressa do que ele, a partir de 43 km/h, subindo ou descendo. As seis ladeiras agora são saltos nos dois sentidos, para os quatro veículos:

| Sentido | Tempo no ar | Distância | Altura sobre a rua |
|---|---|---|---|
| Subindo | 0,45 a 0,68 s | 10 a 23 m | 0,6 a 1,6 m |
| Descendo | 0 a 0,65 s | até 22 m | até 1,4 m |

Nas 96 passagens testadas, o carro sempre termina na rua. Nas descidas, nenhum veículo perde velocidade. Sem nitro, a perua e a van descem a Rua Frei Caneca sem sair do chão.

Cada salto deve ser testado com hatch, sedã, perua, van, cargas diferentes e nitro. A massa maior pode produzir trajetória e impacto diferentes, mas todos os veículos devem ser capazes de usar os atalhos previstos para sua classe. O fato de uma van não caber em um beco pode ser intencional; ficar presa irreversivelmente não.

## 15. Câmera e navegação

Crazy Taxi: World Tour serve como referência de sensação de velocidade e visibilidade traseira do veículo. O TRAMPO precisa testar uma câmera em terceira pessoa elevada e inclinada, em comparação com uma câmera de perseguição mais próxima.

Proposta inicial: câmera de perseguição elevada, mostrando a zona à frente, lateral, aproximação de pedestres e próxima curva. A câmera acompanha com suavidade e previsão baseada em velocidade, mas não atrasa em mudanças importantes de direção. FOV aumenta moderadamente com nitro/velocidade. Ajustar altura em túneis, paredes, viadutos e durante saltos. Usar teste de colisão ou SpringArm3D e evitar câmera atravessando fachadas. Tremor de colisão curto e escalonado; opção de reduzir tremor, efeitos e vibração.

A seta de navegação trabalha junto com o minimapa (seção 18.2). Ela aponta para o destino por uma rota viável e não orienta através de barreiras ou edifícios. Para vias em níveis diferentes, separar distância planar de orientação real do percurso.

## 16. Serviços e economia

### 16.1 Empresas

Três empresas fictícias. Não há outras.

| Empresa | Atividade |
|---|---|
| iFome | Retirada e entrega de alimentos |
| 69 | Transporte de passageiros |
| Mercado Aberto | Retirada e entrega de produtos de marketplace |

O loop fundamental é explorar, receber oferta, aceitar antes dos outros, coletar ou embarcar, dirigir até o destino, parar, entregar e receber. A repetição deve ser rápida, sem abrir um menu completo em todos os passos.

**Implementado (29/12/2026):** as três empresas, com o mesmo peso no sorteio. O nome antigo "Meia Nove" virou 69, e não existe mais nenhuma outra. O iFome entrega de 1 a 4 sacolas. O Mercado Aberto entrega de 1 caixa até a capacidade do veículo, que chega a 10 na van. Os valores e prazos estão na seção 16.5.

### 16.2 Disputa pelos serviços

**Atividade 09.**

- Todos os serviços são gerados automaticamente pelo servidor. Nenhum é destinado de antemão a um jogador.
- Cada solicitação aparece ao mesmo tempo para todos os jogadores livres e elegíveis (seção 8.3).
- **O primeiro aceite válido recebido pelo servidor fica com o serviço.** A operação é atômica: dois jogadores nunca aceitam o mesmo serviço, mesmo com milissegundos de diferença.
- Após a confirmação, a oferta some para os demais, que seguem aguardando novas solicitações.
- Cada jogador tem apenas um serviço ativo. Enquanto o executa, não recebe notificações de ofertas.
- Ao concluir ou encerrar o serviço, volta automaticamente ao grupo de disponíveis.

**Implementado (29/12/2026).** Uma só regra decide tudo (work/market.gd). Na partida em rede ela roda no servidor. Quando se joga sozinho, roda no aparelho.

| Item | Valor inicial |
|---|---|
| Primeira oferta | 4 s depois da largada |
| Tempo para aceitar | 12 s |
| Ofertas ao mesmo tempo para cada jogador livre | 2 a 3. Uma, para quem joga sozinho |
| Intervalo entre ofertas | 3 s divididos pelo número de jogadores livres, com mínimo de 0,6 s |
| Distância até a coleta | 120 a 380 m do jogador perto de quem a oferta nasce, e a mais de 60 m de todos |
| Distância do percurso | 350 a 1.150 m pelas ruas |

- **Quem recebe:** todos os jogadores livres com capacidade, no mesmo passo do servidor. O lugar e o tamanho da carga são escolhidos a partir de um jogador com poucas ofertas, para que todo tipo de veículo tenha serviços do seu tamanho. Isso não reserva a oferta para ele.
- **Aceite:** os pedidos são atendidos na ordem em que chegam ao servidor. O serviço ganha dono e some para os demais no mesmo passo. Quem chegou tarde lê "Outro motorista foi mais rápido".
- **Coleta e entrega:** o servidor só confirma com o carro do dono parado, a até 10 m, no mesmo nível e sem parede no meio. Há 3 m de tolerância pelo atraso da conexão.
- **Conexão perdida:** o serviço continua com o dono e o prazo segue correndo.
- **Fim da partida:** ofertas e serviços em andamento são encerrados. O saldo fica.
- **Teste com dez jogadores:** todos pediram todas as ofertas, com 40 ms de atraso, variação e perda. Nenhum serviço teve dois donos, todos os atrasados foram avisados e todos viram os mesmos saldos. Uma oferta chega a todos com 24 ms de diferença, na mediana. Quem mentiu sobre coleta, entrega ou aceite não ganhou nada.
- **Com o Galaxy S10 entre os dez:** a mesma disputa, sem nenhum serviço com dois donos, a 29,8 quadros por segundo.
- **Trabalho para todos:** numa simulação de dez minutos com dez motoristas em ritmo comum, cada um fez de 5 a 7 serviços e ficou de 12 a 22 s sem nenhum.
- **Limitação:** passageiros e caixas aparecem só para o dono do serviço. As falas do Mercado Aberto ainda são só texto, porque a dublagem é da atividade 17.

**Lista de 100 missões (implementada em 30/12/2026).** Vale em toda partida e substitui, nela, o sorteio de ofertas descrito acima. Antes da contagem o jogo cria 100 trabalhos numerados, com tamanhos que cabem em algum veículo presente. Eles vão para a mesa na ordem, até 3 por jogador livre, com o número no card ("3 de 100"), e não expiram: quem aceita primeiro leva. Não há limite por jogador. Um jogador fictício também pega da lista (da mesa só depois de 8 s lá) e recebe o valor da corrida 40 a 75 s depois (a primeira, 20 a 60 s). Missão perdida por atraso não volta. O prazo para chegar à coleta cresce com a distância, com mínimo de 60 s. A partida acaba no que vier primeiro: os 10 minutos ou as 100 missões encerradas.

**Ajustes de 30/12/2026.** Na área de parada, um toque no freio para o carro na hora. Os quatro veículos ficaram 20% mais rápidos e freiam 20% mais forte, e os jogadores fictícios também andam 20% mais rápido. Na barra da corrida vai a seta dos adversários do minimapa. Há montes de sacos de lixo pretos (1 a 3 juntos) pelas calçadas, que se desfazem na batida. Ao longo dos viadutos e pontes, também por baixo e ao nível da rua, e em volta das bocas de túneis e passagens, fica uma faixa livre de 5 m antes dos prédios (só os pontos turísticos ficam). Na freada dentro da área de parada há marcas de pneu no chão, fumaça, som, vibração e o carro mergulha de frente. Os passageiros contornam o carro e os objetos quando o caminho está bloqueado. A troca para o modelo detalhado acontece mais longe do carro.

**Viatura de polícia (30/12/2026).** As viaturas do trânsito são o Hyundai Creta 2025/2026, modelado para o jogo nas medidas oficiais (`tools/creta/creta.py`, saída em `art/police/`), com três níveis de detalhe, rodas separadas que giram, as dianteiras esterçam, e giroflex vermelho e azul piscando. Relatório em `tools/creta/RELATORIO.md`.

### 16.3 Dados de uma oferta

Identificador, empresa, origem, destino, quantidade de passageiros e de caixas, valor, prazo, limite de expiração, regras específicas, estado, veículos elegíveis, dono e partida. A distância é a da rota viária, não a linha reta. Coleta e entrega precisam ser acessíveis a partir da área jogável.

### 16.4 Embarque e entrega

Raio de interação de aproximadamente 10 metros com o veículo parado. Validar a tolerância por dimensão do veículo, altura da via, colisão, entrada do passageiro e legibilidade da área. Não aceitar entregas estando em viaduto acima do ponto nem através de uma parede. Embarque e desembarque são animações curtas, com proteção de pedestres e estado de transição do carro.

### 16.5 Pagamento

**Atividade 10.** O dinheiro virtual acumulado é a pontuação da partida.

- **Base:** R$ 100 virtuais por quilômetro da rota viária de referência. A distância que o jogador realmente percorre não aumenta o pagamento.
- **Prazo para buscar:** 60 s a partir do aceite. Quem não chega perde o serviço, sem outra consequência.
- **Prazo de entrega:** começa na coleta. São 10 s + 1 s para cada 12 m da rota de referência. Um percurso de 600 m tem 60 s.
- **Limite definitivo:** 150% do prazo. Um serviço de 60 segundos expira aos 90.
- **Tolerância:** quem já está parado no ponto quando o tempo acaba tem mais 10 s para terminar.

| Situação | Pagamento |
|---|---|
| Entrega em até metade do prazo | Valor integral + 10% de gorjeta |
| Entrega no prazo | Valor integral |
| Entrega atrasada | Desconto de 1% do valor para cada 1% do prazo excedido, até 50% |
| Serviço expirado (150% do prazo) | Nenhum pagamento |

**Decidido pelo idealizador em 29/12/2026:** não há multa. O atraso só diminui o que aquele serviço pagaria, e o dinheiro já ganho nunca é perdido. Isso substitui a multa de 50% que constava aqui. A gorjeta premia quem entrega muito antes do prazo; "metade do prazo" é o valor inicial dessa ideia, a confirmar jogando.

O ranking usa o saldo, com pagamentos, descontos e gorjetas. Não há outra fonte de dinheiro na partida: destruir objetos, fazer manobras ou assustar pessoas não rende nada.

**Implementado (29/12/2026).** A conta fica em work/job.gd e roda no servidor.

- **Na tela:** o cartão mostra a distância até a coleta, em vermelho acima de 700 m. A tarefa mostra o relógio, uma marca no ponto em que a gorjeta acaba e, no atraso, quanto já foi descontado.
- **Medição do ritmo:** em 89 viagens do motorista automático, a entrega levou perto de 5 s + 1 s para cada 24 m. Com o prazo atual, metade das viagens ganhou gorjeta e nenhuma atrasou.
- **Simulação de seis partidas com dez motoristas:** média por jogador de R$ 500 no hatch, R$ 589 no sedã, R$ 533 na perua e R$ 422 na van. De 406 serviços, 9 atrasaram e 18 foram perdidos, quase todos por coletas longe demais para 60 s. O equilíbrio da van fica para a atividade 18.

## 17. Partida e multiplayer

### 17.1 Regras da partida

**Um jogo só (decidido em 29/12/2026).** Não há um modo de partida em rede separado: jogar é entrar numa partida. O botão "Partida em rede" saiu da tela inicial.

**Partida simulada (implementada em 29/12/2026).** Enquanto não há servidor em produção, "Jogar" abre a tela da sala (papel de parede em tela cheia, trocado a cada sala, com as imagens de scenes/wallpapers; no centro só os jogadores entrando; sem relógio), onde os jogadores entram um a um, e depois a partida no próprio aparelho com a mesma forma da partida em rede: contagem, dez minutos, classificação, tela de resultado e, 12 s depois, outra partida. Os nove adversários têm nomes sorteados de uma lista de 50 jogadores fictícios (net/names.gd), andam de carro pelas ruas, recebem por serviços e podem ser abalroados. Eles pegam missões da mesma lista de 100 (seção 16). Com o endereço de um servidor configurado, "Jogar" vai para a partida em rede.

**No servidor (implementado em 29/12/2026):** se a sala não encher em 30 s de espera (`fill=` na linha de comando), os lugares que sobram vão para jogadores fictícios, que o próprio servidor dirige, paga e deixa serem abalroados. Os aparelhos recebem o nome deles. O protocolo passou à versão 6.

- Dez jogadores e duração fixa de dez minutos (600 segundos), com relógio do servidor.
- Vence quem tiver o maior saldo de dinheiro ao fim da partida.
- **Desempate (decidido em 29/12/2026):** mais serviços concluídos. Se ainda houver empate, quem chegou primeiro àquele saldo.
- Um serviço que não foi entregue até o fim do relógio não paga nada.
- **Tela de resultado:** ao fim, todos veem a mesma tabela, com posição, serviços concluídos e saldo dos dez, e o vencedor em destaque.
- A troca de veículo é feita na garagem, fora da partida.

### 17.2 Largada

**Atividade 08.** Todos os veículos começam na Praça da Sé, na área reservada da seção 4.5.

- Dez posições em círculo, com os veículos de costas para o centro e a frente apontada para fora.
- A distribuição dos jogadores entre as posições é sorteada a cada partida.
- Os veículos nunca se sobrepõem, inclusive com o maior modelo em todas as posições.
- A praça oferece saídas em várias direções, sem gargalo obrigatório.

**Implementado (29/12/2026).** Dez posições num círculo de 17 m de raio. Com dez vans, a menor distância entre duas é de 6,7 m. O terreno tem inclinação de até 1,8% sob os carros, nenhum objeto fica sobre as posições nem logo à frente delas, e de todas se sai da praça em 4 s. O sorteio é do servidor.

### 17.3 Arquitetura

Capacidade para dez jogadores é meta de produto, a validar em desempenho e rede. Começar com uma arena reduzida antes de usar todo o mapa.

Servidor dedicado autoritativo sobre serviços, relógio, dinheiro, aceite de oferta, clima, sorteios e estados críticos de colisão. Clientes usam predição/reconciliação para carro próprio e interpolação de remotos. A rede não deve sincronizar cada fragmento, pessoa ou prop decorativo. Separar entidades que afetam gameplay das que são puramente visuais. NPCs de tráfego relevantes precisam de autoridade consistente e eventos de colisão; reação decorativa pode ser reproduzida localmente com base em evento validado.

- Oferta compartilhada é aceita atomicamente pelo servidor; apenas um jogador obtém a reserva.
- Validar capacidade do veículo, posição, estado e conclusão.
- Proteger contra replay de pagamento, velocidade/teleporte anormais e spam de notificações.
- Replicação por relevância espacial, com prioridades para veículos próximos.
- Objetos destruídos que representam obstáculos importantes possuem estado único de partida.
- Trânsito e multidão precisam permanecer coerentes sem replicar tudo a alta frequência.
- Pausar o jogo num aparelho não interrompe a partida dos outros.
- Testar latência, perda de pacotes, reconexão, jogadores distantes e choques simultâneos.
- Vantagem física existe contra NPCs; choque jogador contra jogador tem política separada e justa.
- Firebase atende dados persistentes do usuário e do jogo, mas não deve ser usado como loop de física em tempo real. Avaliar ENet do Godot com backend de sessão adequado.

**Implementado (29/12/2026).** Servidor dedicado, feito do mesmo projeto e sem tela, com ENet. Um servidor cuida de uma partida por vez e começa outra em seguida.

| Assunto | Quem decide | Como |
|---|---|---|
| Relógio, estados, sorteio da largada | Servidor | Espera, preparação, contagem de 5 s, corrida de 600 s e fim de 12 s |
| Carro do jogador | O próprio aparelho, conferido pelo servidor | O carro responde na hora. O servidor recebe a posição 20 vezes por segundo e confere velocidade, distância, nitro, altura e paredes. O que não é possível é desfeito. Túneis e viadutos valem como pista desde a atividade 12: antes, quem passava mais de 4 m abaixo da rua era devolvido por engano |
| Carros dos adversários | Cada aparelho, com aviso ao servidor | Vistos 110 ms no passado, entre duas posições recebidas |
| Trânsito e semáforos | Servidor | Ele diz a faixa, a distância e a próxima conversão. O aparelho move o veículo pela mesma faixa até a notícia seguinte |
| Veículos batidos | Servidor | Quem bate vê o efeito na hora. O servidor confere, aplica a batida e envia a posição do destroço |
| Objetos quebrados | Servidor | Registro da seção 11. Quem entra ou volta recebe tudo o que está quebrado |
| Pedestres, partículas, pedaços e som | Cada aparelho | Não mudam o resultado e não passam pela rede |

- **Estados:** a partida começa com dez jogadores, reais ou fictícios. Quem demora mais de 40 s para carregar entra com ela em andamento. Depois do início, ninguém novo entra.
- **Conexão perdida:** o aparelho tenta voltar por 45 s, e o lugar fica guardado até o fim da partida. Quem escolhe sair não volta.
- **Pausa:** o menu freia só o carro de quem o abriu. O mesmo acontece quando o jogo perde o foco.
- **Correção feita na atividade 09:** um carro que subia num destroço podia ganhar a velocidade dele a cada passo e saltar de 24 para 140 m/s. Isso não acontece mais, e um teste próprio vigia o caso.
- **Quebra sem confirmação:** o que só um aparelho viu quebrar, por ter perdido a conexão, volta ao lugar em 2 s.
- **Privacidade:** pela rede vão só o número do jogador e o veículo.
- **Serviços:** gerados, disputados e pagos pelo servidor (seção 16.2). O saldo, a classificação e o desempate também são dele.
- **Batidas entre jogadores:** o carro de cada um responde na hora. O servidor recebe o ponto e a velocidade, confere e avisa o outro. Até a notícia chegar, o aparelho de quem bateu já mostra o outro carro sendo arremessado. Num teste de 44 s com quatro robôs perseguindo os demais houve de 50 a 130 batidas, sentidas pelos dois lados, e nenhum jogador honesto foi corrigido.

**Medido com dez jogadores ao mesmo tempo,** um servidor e dez jogos num Mac M4 Pro, com 40 ms de atraso em cada sentido, variação de 15 ms e 2% de perda:

| Medida | Resultado |
|---|---|
| Diferença entre onde um carro estava e onde os outros o viram | 6 cm na metade dos casos, até 25 cm em 95% |
| Diferença dos veículos do trânsito | 7 cm na metade, até 45 cm em 95% |
| Objetos quebrados | Os mesmos para todos |
| Dados recebidos por aparelho | 8 a 11 KB por segundo, perto de 6 MB por partida |
| Custo no servidor | 1,8 ms por passo, dos 16,7 ms disponíveis. Com os serviços da atividade 09, 2,1 ms |
| Jogadores honestos corrigidos | Nenhum. Um salto de 70 m e uma velocidade de 80 m/s foram desfeitos |

**Com o Galaxy S10 entre os dez,** pelo Wi-Fi, contra nove jogos no computador: 29,7 a 29,9 quadros por segundo no Médio, que é o limite de 30 desse perfil, 4 a 12 ms de atraso e nenhuma correção na versão final.

**Partida inteira de dez minutos (29/12/2026),** com o S10 no Médio contra nove robôs, quatro deles perseguindo os outros o tempo todo. Foram duas: a primeira ao fim da atividade 11 e a segunda com o trânsito da atividade 12:

| Medida | Resultado |
|---|---|
| Quadros por segundo no S10 | 28,9 em média na primeira e 29,8 na segunda. Na primeira, 29 ou mais em quatro de cada cinco medições de 5 s, e a pior ficou em 15 |
| Memória do jogo no S10 | 164 MB no começo, 184 MB no máximo, sem crescimento contínuo (medida só na primeira) |
| Bateria no fim | 39,1 °C (medida só na primeira) |
| Batidas entre jogadores | 1.611 e 1.101, sentidas pelos dois lados |
| Serviços | 102 e 106 pagos, nenhum com dois donos, mesmo saldo e mesmo vencedor nos dez aparelhos |
| Posições corrigidas em jogador honesto | Nenhuma no S10. Duas recusas isoladas em robôs do computador |
| Dados recebidos por aparelho | 8,5 a 9,4 KB por segundo, perto de 5,5 MB por partida, dentro do limite de 16 KB por segundo do teste. Na primeira eram 14,5 a 18,4: o servidor mandava os veículos batidos e já parados com a mesma frequência dos que ainda rolavam. Agora quem está parado é mandado mais devagar |

**Limites conhecidos:**

- Os pedestres são de cada aparelho. O trânsito do servidor não para por causa deles.
- Só jogadores numa mesma rede foram testados. Falta internet móvel, iOS e uma partida inteira com mais de um aparelho de verdade.
- O endereço do servidor é digitado, e só nas versões de desenvolvimento. Falta decidir onde ele será hospedado (seção 24).

## 18. Interface e feedback

**Atividade 11**, exceto o que está marcado como implementado.

### 18.1 Tela

- Modo imersivo: o jogo ocupa toda a tela, inclusive as áreas da barra de status e da barra de navegação. O cenário preenche toda a superfície disponível.
- Margem padrão de 20 pixels de referência, medida a partir das bordas da tela completa e adaptada à resolução.
- Elementos interativos respeitam os recortes físicos da tela e as áreas de gestos do sistema.
- **Implementado (29/12/2026):** os textos também desviam da câmera e do entalhe. O minimapa só desvia se o recorte cobrir o seu miolo. No Android, os botões dos polegares ficam fora da faixa lateral de 24 dp, onde o sistema espera o gesto de voltar. No Galaxy S10 isso dá 42 pixels de referência em cada lado. No iOS, as medidas vêm da área segura e ainda não foram vistas num aparelho.
- Prioridade visual: a estrada, o próximo cruzamento e os riscos próximos.

| Posição | Elemento |
|---|---|
| Superior esquerda | Minimapa e, abaixo dele, o nome do lugar |
| Superior central | Cronômetro, com o botão de pausa à direita |
| Superior direita | Ranking |
| Inferior central | Velocidade e nitro |
| Inferior esquerda e direita | Controles (seção 9.2) |

### 18.2 Minimapa

Circular, gira com a direção do veículo e representa a malha viária do jogo, sem edifícios, em cinza-claro com transparência. Mostra:

- O próprio jogador, na referência central.
- Um indicador N, que gira para apontar sempre o norte.
- Pontos de coleta e de entrega.
- Setas para os adversários.

Não mostra veículos do trânsito, pedestres, animais nem objetos decorativos.

Abaixo do minimapa, do lado de fora, aparece o nome do lugar atual, como Avenida Paulista, Praça da Sé, Rua 25 de Março, Praça da República ou Vale do Anhangabaú. A troca de nome usa um fade curto, sem deslocamento nem efeito exagerado.

**Implementado (28 e 29/12/2026):**

- **Adversários:** seta na cor do jogador, a mesma do ranking. A até 130 m, mostra a posição e a direção do carro. Mais longe, fica menor, na borda, e aponta para o lado em que ele está.
- **Serviços:** círculo para a coleta e losango para a entrega, na cor do aplicativo (69 e Mercado Aberto em amarelo, iFome em vermelho; a mesma cor vale para a seta de navegação e a zona de parada: disco translúcido de cor lisa, sem borda, e uma parede baixa que esmaece para cima; sobre o centro, um losango na cor do aplicativo com a etiqueta "Iniciar corrida" ou "Finalizar corrida" e a instrução numa faixa preta; o símbolo é um hexágono arredondado, e as mensagens de corrida finalizada ou perdida usam o mesmo conjunto). As ofertas ainda não aceitas aparecem como anéis no lugar da coleta.
- **Nome do lugar:** a rua em que o carro está, ou a praça, quando ele está dentro dela. Distingue viaduto, rua e túnel no mesmo ponto. Só troca depois de 0,55 s no lugar novo, para não piscar nos cruzamentos. Ruas conhecidas por número aparecem assim: Rua 25 de Março, Avenida 23 de Maio, Rua 24 de Maio.

### 18.3 Ranking

Lista compacta com os dez jogadores, ordenada pelo saldo. Cada linha mostra somente posição, avatar, nome e dinheiro. Não usar painéis grandes que comprometam a visão da cidade. Os avatares vêm inicialmente da conta Google ou Apple, quando disponíveis, e depois podem ser personalizados (seção 25.6).

**Implementado (29/12/2026):** dez linhas no canto superior direito, com 3% da tela. A ordem é a do servidor, com o desempate da seção 17.1. A linha do próprio jogador é dourada e pisca quando entra dinheiro. Quem perdeu a conexão fica apagado. **Falta:** nome e avatar reais, que dependem das contas. Por enquanto, “Jogador 1” a “Jogador 10” e um círculo com a cor e o número de cada um.

### 18.4 Cronômetro e pausa

O cronômetro conta de 10:00 até 00:00, sincronizado pelo servidor. O botão de pausa fica à direita dele, antes da área do ranking. O menu oferece Continuar, Configurações e Sair da partida, e não interrompe a partida dos outros jogadores.

Nas versões de desenvolvimento, o menu tem também ferramentas de diagnóstico: mapa, rotas, áreas, setores, limites e contador de FPS. Elas não aparecem na versão pública.

**Implementado (29/12/2026):** cronômetro sincronizado, vermelho nos últimos 30 segundos. O botão de pausa aceita qualquer dedo, mesmo com outro no volante. O botão Voltar do Android abre e fecha o menu, em vez de fechar o jogo. As configurações abrem dentro da partida e valem na hora. No jogo sozinho não há cronômetro, porque essa partida não tem fim.

### 18.5 Velocímetro e nitro

Dois grupos lado a lado, no centro inferior: a velocidade em número e duas barras horizontais segmentadas. O número fica centralizado verticalmente em relação às barras.

- **Barra superior, velocidade:** segmentos individuais de estética retrô, na progressão verde, amarelo e vermelho.
- **Barra inferior, nitro:** azul. Enche em 30 segundos e esvazia em 5 segundos de uso, sempre progressivamente.

**Implementado (29/12/2026):** 24 segmentos em cada barra, e o último aceso se enche aos poucos. A barra de velocidade cheia é a máxima do veículo com nitro. Sem nitro ela para no fim do amarelo, então o vermelho só aparece com nitro.

### 18.6 Ofertas e feedback

Ofertas são aceitas sem navegar por telas complexas. Evitar notificação grande sobre pedestres ou direção. A garagem apresenta quatro veículos de forma comparável, com passageiros e pacotes em destaque, além de atributos relativos. Não esconder a capacidade em texto secundário. Caso o smartphone virtual retorne no projeto, somente parado para menus detalhados, com notificações pequenas durante direção.

Feedback de colisões: intensidade visual legível, som distinto por material, pequena vibração opcional, partículas contidas, testemunhas reagindo. Nenhum efeito pode ocultar a via durante vários segundos. Reservar efeitos máximos aos impactos realmente fortes.

**Vibração nas colisões (29/12/2026).** A duração e a força dependem do peso do que foi atingido. A velocidade muda a força em até 25%, para que uma lixeira nunca pareça um ônibus.

| O que foi atingido | Duração | Força em alta velocidade |
|---|---:|---:|
| Cone | 25 ms | 20% |
| Lixeira | 38 ms | 30% |
| Banco ou vaso | 61 a 63 ms | 47% a 49% |
| Poste ou árvore | 76 a 81 ms | 59% a 62% |
| Moto | 78 ms | 61% |
| Carro, inclusive de outro jogador | 105 ms | 81% |
| Van | 115 ms | 89% |
| Caminhão, prédio ou muro | 130 ms | 100% |

- Raspar a menos de 2 m/s não vibra. Pousos fortes vibram conforme a altura.
- Durante 0,25 s depois de uma vibração, só uma batida mais forte vibra de novo.
- Falta uma pessoa confirmar a intensidade com o aparelho na mão.

## 19. Áudio e dublagem

O som é importante para a sensação de velocidade e caos. Ambientação rica, com áudio espacial 3D, variações aleatórias para evitar repetição e intensidade proporcional aos acontecimentos.

| Família | Sons |
|---|---|
| Veículo | Motor, aceleração, frenagem, derrapagem, pneus, pneus no asfalto molhado, ativação e uso do nitro |
| Impactos | Colisões, capotamentos, vidro, madeira, plástico e metal, objetos arremessados e destruição de objetos urbanos |
| Clima | Chuva, vento e trovões |
| Animais | Pássaros, pombos levantando voo, cachorros e gatos |
| Cidade | Trânsito, comércio, conversas, passos, corridas e movimentação dos NPCs |
| Serviços | Entrada e saída do veículo, coleta, entrega, notificação, conclusão, atraso e expiração |

Priorizar sons próximos e usar atenuação e mixagem por importância, com limite de fontes simultâneas. Criar identidade sonora original para o jogo, com trilha própria ou material licenciado; não reproduzir músicas ou áudio das referências. O motor da van pode soar mais pesado que o hatch sem implicar mudanças na regra de direção. Disponibilizar volume independente e opção de desligar vibração. Não existe som de atropelamento, ferimento ou morte.

**Implementado (28/12/2026):** biblioteca original sintetizada, motores, pneus, batidas, quebra, regiões da cidade, clima e animais. Ver o README, em "Áudio". A atividade 17 completa o que falta, com dublagem.

**Alterado em 29/12/2026:** os 590 sons do banco passaram a ser gravações do Freesound com licença CC0. A lista, com autor e link de cada uma, está em audio/CREDITOS_FREESOUND.md.

### 19.1 Dublagem

**Protótipo (29/12/2026).** As falas dos pedestres e passageiros em português são geradas pelas vozes do macOS (tools/voices.py) e tocam no lugar de onde a pessoa está. São **provisórias**: a licença dessas vozes não permite distribuição comercial, por isso os arquivos ficam fora do git. A dublagem final depende da escolha do serviço de vozes (seção 24, item 11).

**Atividade 17.** Toda a dublagem dos NPCs é em português brasileiro, qualquer que seja o idioma da interface.

- Avaliar o ElevenLabs para gerar as vozes, com perfis, idades, entonações, personalidades e emoções diferentes.
- A versão gratuita pode ser usada para prototipagem. Para distribuição comercial, verificar e respeitar a licença do plano utilizado.

### 19.2 Reações dos pedestres

Várias versões de frases, como: "Aprende a dirigir!", "Idiota!", "Aqui não é pista!", "Tá maluco?", "Olha por onde anda!", "Vai com calma!", "Comprou a carteira?" e "Tá achando que é piloto?".

Quando o jogador passa perto de uma multidão, só um ou dois NPCs sorteados falam. Os demais reagem com animação. Evitar sobreposição de diálogos e repetição seguida da mesma frase.

### 19.3 Reações dos passageiros

**Implementado (29/12/2026).** Quem vai no carro comenta a velocidade alta e as batidas, o atraso (só quando o prazo está acabando) e, na chegada, a gorjeta ou o atraso, nos três idiomas.

Durante o transporte, os passageiros reagem ao comportamento do motorista e ao andamento do serviço. As falas seguem o contexto real: ninguém reclama de demora numa viagem adiantada.

| Situação | Exemplos |
|---|---|
| Velocidade excessiva | "Calma, eu quero chegar vivo!", "Nossa Senhora!", "Aqui não é autódromo!", "Cuidado com esse carro!" |
| Demora | "Vai demorar muito?", "Não tem um caminho mais rápido?", "Estou ficando atrasado!", "Vamos, motorista!" |
| Satisfação | "Agora sim!", "Você dirige bem!", "Chegamos rapidinho!", "Valeu pela corrida!" |
| Insatisfação | "Nunca mais!", "Demorou demais!", "Que viagem foi essa?", "Finalmente chegamos!" |

## 20. Arquitetura técnica em Godot

### 20.1 Sistemas separados

| Sistema | Responsabilidade |
|---|---|
| World/Chunk Manager | Carregar, ativar e desativar setores |
| Road Graph | Faixas, interseções, níveis, caminhos e limites |
| Vehicle Controller | Direção, piso, frenagem, derrapagem, nitro e recuperação |
| Vehicle Definition | Capacidades, massa, velocidade, dimensões e atributos de cada tipo |
| Collision Resolver | Classificação, impulso, vantagem, recuperação e evento de impacto |
| Destruction Manager | Ativação de props, fragmentos, pools, efeitos e persistência de estado |
| Traffic Manager | Spawn, rotas, semáforos, densidade, estado de colisão e reciclagem |
| Crowd Manager | Pedestres, animais, rotas, proteção e reações |
| Job Manager | Ofertas, elegibilidade, etapas e pagamentos |
| Garage/Shop | Escolha, desbloqueio e visualização de veículo |
| Camera Controller | Seguimento, visão, anticolisão e feedback |
| Audio/VFX Manager | Orçamento e reprodução de efeitos |
| Session/Network Manager | Autoridade, partidas, sincronização e validação |
| UI/HUD | Tarefas, dinheiro, rota, garagem e controles |

Definições de veículos, objetos destrutíveis, zonas e missões devem ser Resources ou dados editáveis, sem números espalhados pela lógica. Usar unidades métricas e convenção de eixos/pivôs uniforme. Separar modelo visual, colisor e comportamento.

### 20.2 Streaming

O mapa de 2 km² usa uma grade de 8 × 8 setores de 200 m de lado, um arquivo por setor, gerados conforme a seção 4.4. A grade vai de -800 a +800 m nos dois eixos: cobre o quadrado jogável e a fileira de blocos que o fecha. Manter a continuidade de viadutos e segmentos de rota entre setores. Carregar recursos em background e instanciar em lotes; processamento de scene tree e recursos GPU respeita as restrições da engine. Antecipar o carregamento pela velocidade do veículo, não apenas pelo raio fixo. Com nitro, o jogador precisa ter estrada carregada antes de chegar nela.

**Implementado (28/12/2026):** ver a seção 20.5.

Evitar carregar todos os interiores e props. O grafo de ruas e os dados essenciais de serviço podem ficar leves e disponíveis separadamente das malhas. Em multiplayer, a área ativa considera jogadores distantes e a arquitetura do servidor.

### 20.3 Renderização e simulação

- Primeiro validar Godot Mobile e depois definir fallback Compatibility.
- LOD de malha, HLOD, frustum culling, occlusion culling onde prédios realmente ocultam outros objetos, World Streaming e Simulation LOD.
- MultiMesh por regiões para elementos repetidos, texture atlases, trim sheets e compressão de texturas.
- Renderização, física, inteligência artificial e carregamento de recursos são sistemas separados. **Um objeto fora da vista não tem, por isso, a simulação interrompida.** Objetos distantes usam representações simplificadas conforme a importância visual e funcional.
- Colisores primitivos/convexos para corpos dinâmicos, colisores estáticos simplificados para cenário; evitar collider côncavo complexo em corpos móveis.
- Física de alta frequência para veículo próprio, corpos relevantes e testes de segurança; IA de trânsito e multidão distante em frequência reduzida.
- Object pooling para carros, efeitos e fragmentos, com reset completo de estado.
- Controle de memória, dados de animação, luzes, sombras, pixels transparentes, draw calls, texturas e fontes sonoras simultâneas.
- Usar Fixed Timestep e interpolação visual adequados. Ajustar solver, CCD, substeps e limites segundo evidências dos testes.
- Registrar métricas de tempo de CPU/GPU, frame time, uso de memória e quantidade de corpos ativos.
- O desempenho em dispositivos móveis tem prioridade em qualquer decisão.

### 20.4 Desempenho

Meta proposta: 60 FPS nos dispositivos de teste definidos como alvo, com perfil de 30 FPS estáveis quando necessário e sem mudanças nas regras de jogo. Um frame a 60 FPS tem aproximadamente 16,7 ms; a 30 FPS, 33,3 ms. Avaliar percentis e travadas, não somente média.

Orçamento final de RAM/VRAM, polígonos, draw calls e NPCs depende dos aparelhos alvo ainda não escolhidos. Rodar sessões completas de dez minutos sob calor, com trânsito e destruição repetida. Testar pico de destruição, salto, mudança de setor, cruzamentos e congestão com todos os efeitos. Ajustar custo visual antes de sacrificar o pilar de densidade. Não aprovar aparência apenas pelo editor em desktop.

### 20.5 Renderização do mundo aberto: decisões, parâmetros e medições

**Definido e implementado em 28/12/2026.** A cidade inteira existe como mundo jogável, e cada aparelho processa e desenha só o que precisa.

#### Decisões técnicas

| Tema | Decisão | Motivo |
|---|---|---|
| Setores | 200 m, os mesmos 64 arquivos do mapa. Na memória a 300 m de cada jogador, chão sólido a 280 m, visual completo até a distância do perfil, 4 s de antecedência na direção do movimento e 70 m de folga para soltar | O trânsito vive até 215 m e precisa de chão. Com nitro são 31 m/s, ou 125 m de antecedência |
| Entrada de um setor | Leitura em segundo plano e encaixe em dois passos, primeiro o chão e depois os prédios. Quem precisa ser sólido passa na frente. A forma de colisão vai direto no corpo físico, sem CollisionShape3D | Tudo no mesmo passo causava engasgo, e o nó de colisão sozinho custava até 13 ms por setor |
| Física igual em todos os perfis | Um perfil que vê mais longe tem mais setores na memória, mas nunca mais corpos na física | Com corpos a mais, a mesma partida se separava por 1 cm depois de 11 s |
| Cidade distante | Uma malha por setor, sempre na memória, com o material dos prédios próximos, o chão pintado com a cor média das texturas das ruas e as paredes sem divisão por andar além de 800 m | Sempre há cidade para ver, mesmo se a leitura atrasar |
| Troca entre perto e longe | Faixas de visibilidade da engine com a mesma caixa nas duas versões | Uma termina exatamente onde a outra começa. O renderizador Mobile não faz transição gradual, então há margem de 10 m contra oscilação |
| Corte pela câmera | Só o da engine. O trânsito, os props e a cidade são objetos separados por setor | Não há verificação própria por quadro. A exceção é a multidão, desenhada em lotes por modelo, que já fazia a sua |
| Oclusão | Ocludores nativos das paredes, dos túneis e das estruturas permanentes, 60 cm para dentro. Props, veículos e vegetação não escondem nada | A margem evita sumir com algo ainda visível na borda |
| LOD de veículos | LOD de malha nativo com 4 níveis do mesmo sólido. Rodas de 12 e 6 lados, quadradas e nenhuma | Mesma silhueta em todos os níveis |
| LOD de pessoas e animais | 3 níveis com o mesmo esqueleto. Um quarto nível por redução automática foi testado e recusado | Deformava a silhueta e a multidão pesa pouco no quadro |
| Props | Modelo até 75 m, cartão até 100 m e modelo leve em MultiMesh por setor além disso | Além de 100 m não têm corpo físico |
| Simulação | Três níveis por distância. Regras como “fora da vista” usam o campo da câmera, nunca o que a engine desenhou | O resultado não pode mudar com o perfil ou com a oclusão |

**Acrescentado na atividade 05 (29/12/2026):**

| Tema | Decisão | Motivo |
|---|---|---|
| Ritmo de quadros | 60 quadros por segundo, ou 30 constantes quando o aparelho não sustenta 60. Volta a tentar 60 depois de 60 s, e o prazo dobra a cada falha, até 480 s. Vale para todos os perfis | A partida tem 60 passos por segundo. Com 60 ou 30 quadros, cada quadro mostra sempre o mesmo número de passos. Entre os dois valores, a imagem treme mesmo com média maior. Telas de 90 e 120 Hz ficam em 60, porque não haveria nada novo para mostrar |
| Falta de memória | Quando o sistema avisa, o jogo solta na hora os setores que não são necessários e, até o fim da partida, mostra setores completos só até 260 m. O chão sólido não muda | O sistema fecha o jogo que não devolve memória. A engine só entrega esse aviso no iOS |
| Corpos em espera | Cada veículo ou objeto guardado tem um lugar próprio sob a cidade | Todos no mesmo ponto criavam 9.453 pares de colisão ao abrir a partida |

**Acrescentado com as partidas em rede (29/12/2026):**

| Tema | Decisão | Motivo |
|---|---|---|
| Uma vez por quadro, e não por passo | Pedestres, som, veículos do trânsito a mais de 30 m e a suspensão, as rodas e as luzes dos adversários | Um aparelho lento dá vários passos por quadro. O trabalho repetido o deixava mais lento ainda, e partidas seguidas de dez jogadores caíam para 5 a 19 quadros por segundo no S10. Depois da mudança, cinco partidas seguidas ficaram entre 27,4 e 29,9 |
| Destroços parados | Examinados a cada 8 passos | Não se movem até alguém bater neles |

#### Parâmetros configuráveis

| Onde | O que controla |
|---|---|
| world/view/profiles/*.tres | Um arquivo por perfil. Resolução interna, distância de desenho, distância do setor completo, multiplicador de LOD, tamanho de textura, filtro anisotrópico, sombras (distância, tamanho, divisões, suavidade), reflexos, partículas, densidade e alcance da decoração, atmosfera e oclusão |
| world/view/ranges.tres | Distâncias de LOD por categoria |
| world/view/stream.gd | Raio do chão, folga, antecedência, ritmo de carga e alcance com pouca memória |
| world/view/pace.gd | Ritmo de quadros: metas, o que conta como atraso e prazos |
| world/tiers.gd | Distâncias e ritmo dos níveis de simulação e limites dos fragmentos |
| world/traffic.gd | Prazo e distância de regeneração |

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

Alcance de veículos (215 m), pessoas (115 m) e obstáculos com corpo (100 m) é regra da partida e não muda com o perfil. A suíte view_play compara a mesma partida no Baixo e no Ultra.

#### Medições

**Atividade 05, mapa de 2 km² (29/12/2026).** A tabela foi medida no Godot, num Mac (M4 Pro), e serve para comparar antes e depois. Os números do celular vêm logo a seguir.

| Medida | Antes | Depois |
|---|---|---|
| Pares de colisão ao abrir a partida | 9.453 | 0 no primeiro passo, 362 a partir do segundo |
| Memória RAM ao abrir a partida | 167 MB | 130 MB |
| Memória RAM na segunda partida seguida | 197 MB | 160 MB |
| Diferença entre um quadro e o seguinte, com carga simulada de celular lento | 4,3 ms, a 44 FPS | 1,2 ms, a 30 FPS |
| Setores na memória no Ultra, após aviso de falta de memória | 12 | 9 |

- **Custo por quadro no Médio,** média dos nove lugares: 175 chamadas de desenho e 84 mil triângulos. O maior é o cruzamento da Ipiranga, com 233 e 99 mil.
- **Oclusão na cidade nova:** em 64 vistas no Alto, tira 19% dos triângulos, sem apagar nada visível.
- **Setores com nitro:** nenhuma espera por chão. O encaixe mais lento levou 0,5 ms.
- **Partidas seguidas:** da segunda à quarta, a memória e o número de objetos não crescem.
- **Sessão longa:** partida de dez minutos em rede no S10, com 28,9 quadros por segundo em média e, com o trânsito da atividade 12, 29,8 (seção 17.3).
- **Pendente:** aviso de falta de memória e qualquer medição no iOS.

No Galaxy S10, com `tests/phone.sh bench`, começando com o aparelho a 33 °C e sem limite de quadros. O carro faz o mesmo percurso em nove lugares, com trânsito e pedestres:

| Medida no S10 | Médio | Baixo |
|---|---|---|
| Quadros por segundo nos oito lugares da rua | 29,1 a 31,6 | 35,2 a 38,6 |
| Quadros por segundo no alto, sem trânsito | 38,1 | 40,3 |
| Quadro mais lento em cada 20 | 54 a 62 ms | 45 a 50 ms |
| GPU por quadro | 22 a 24 ms | 16 a 18 ms |
| CPU por quadro | 19 a 23 ms | 17 a 18 ms |
| Memória RAM do jogo | 159 a 169 MB | 162 a 169 MB |
| Esperas por setor ainda não carregado | 0 | 0 |

A partida abre em 7,3 s. O S10 sustenta os 30 quadros do Médio, no limite, e não chega aos 60 em nenhum perfil. Oclusão, ruínas, detritos, ritmo de quadros e perfis também passaram no aparelho.

**Atividade 14, com a arquitetura, os marcos e os pontos turísticos abertos (29/12/2026).** Mesmo aparelho, mesmo percurso, perfil Médio. Entre uma passada e outra, o mesmo lugar varia até 5 quadros por segundo, então diferenças menores que isso não dizem nada:

| Lugar, no S10 | Quadros por segundo | GPU por quadro | CPU por quadro |
|---|---|---|---|
| Em frente ao MASP | 28,8 | 23,3 ms | 18,6 ms |
| Paulista | 30,8 a 33,6 | 21,3 a 23,1 ms | 17,1 a 18,6 ms |
| Centro estreito | 29,2 a 32,8 | 22,0 a 24,3 ms | 17,9 a 19,8 ms |
| Cruzamento da Ipiranga | 29,6 a 30,8 | 23,6 a 24,8 ms | 19,0 a 19,7 ms |
| Viaduto do Chá | 26,8 a 34,1 | 21,6 a 26,7 ms | 15,8 a 22,1 ms |
| Nove de Julho com nitro | 29,1 a 29,8 | 24,5 a 25,0 ms | 18,7 a 19,2 ms |
| Giro na São João | 30,3 | 23,9 ms | 18,3 ms |
| No alto, sem trânsito | 36,6 | 20,7 ms | 11,3 ms |

- Os 30 quadros do Médio foram mantidos, no limite, como na atividade 05. A GPU fica cerca de 1 ms acima.
- **Desenho:** de 390 a 430 chamadas e de 145 a 220 mil triângulos por quadro. Cerca de 250 das chamadas são da interface.
- **Testado sem ganho mensurável:** tirar o relevo das fachadas, os toldos e letreiros, a interface ou aproximar a cidade simplificada. Nada disso foi cortado.
- **Memória:** RAM de 160 a 170 MB e vídeo de 198 a 208 MB. O jogo abre em 4,7 s, e em 9,5 s na primeira vez depois de instalado.
- **Falta medir:** túnel, trânsito parado e os outros perfis com a arquitetura.

> As medições daqui em diante foram feitas no mapa anterior, de 4 km², e com a densidade daquele dia. Valem como comparação entre técnicas. Os valores absolutos do mapa de 2 km² são os da tabela acima.

Todas no Galaxy S10 (SM-G973F, Mali-G76, Android 12) por USB, em 28/12/2026, com `tests/phone.sh bench`. O carro faz sempre o mesmo percurso, com trânsito e pedestres. A base oscila cerca de 2 FPS entre uma passada e outra, então diferenças menores que isso não contam. “Ciclos” são milhões de ciclos de GPU por quadro. É a medida mais firme, porque o aparelho muda a frequência sozinho.

**Perfis**, média dos nove lugares críticos:

| Perfil | FPS | Quadro p95 | GPU | CPU | Ciclos | Chamadas | Triângulos |
|---|---|---|---|---|---|---|---|
| Baixo | 38 | 43 ms | 13,6 ms | 17,7 ms | 2,5 | 105 | 48 mil |
| Médio (padrão) | 31 | 53 ms | 21,2 ms | 21,0 ms | 3,8 | 130 | 67 mil |
| Alto | 27 | 65 ms | 26,4 ms | 24,1 ms | 6,5 | 135 | 85 mil |
| Ultra | 31 | 55 ms | 24,6 ms | 20,8 ms | 9,2 | 151 | 99 mil |

O Ultra fez mais quadros que o Alto porque, com mais carga, o S10 dobrou a frequência da GPU (397 contra 180 MHz no Médio). Gasta 2,4 vezes mais trabalho por quadro que o Médio e deve esquentar mais. Uma sessão longa sob calor ainda não foi medida.

**Médio por lugar:** Paulista 32 FPS, centro estreito 31, cruzamento 30, túnel 31, viaduto 32, ponto alto 35, nitro 30, batidas em série 30, giro de câmera 31.

**Antes e depois**, média dos nove lugares:

| | Antes deste trabalho, sem texturas | Depois, no Médio, já com texturas |
|---|---|---|
| FPS | 30 | 31 |
| Quadro p95 | 59 ms | 53 ms |
| Triângulos | 156 mil | 67 mil |
| Chamadas de desenho | 160 | 130 |
| Memória RAM | 189 MB | 156 a 168 MB |
| Entrada no jogo logo após instalar | 4,6 s | 4,0 s, e 5,8 s com a luz e o asfalto finais |

As texturas da cidade entraram no mesmo dia e custam cerca de 1 milhão de ciclos por quadro. Antes delas, o Médio fazia de 34 a 38 FPS na Paulista.

**Cada técnica no Médio** (Paulista, centro e ponto alto), comparando o jogo com e sem ela:

| Técnica | Sem | Com | Leitura |
|---|---|---|---|
| Oclusão | 162 chamadas, 90 mil triângulos, 4,3 ciclos | 119, 65 mil, 4,05 | Poupa cerca de 6% da GPU, sem custo de CPU que se consiga medir. Ligada em todos os perfis |
| Cidade distante simplificada | 128 chamadas, 91 mil triângulos | 119, 65 mil | Poupa triângulos e memória, quase nada de GPU |
| LOD de malha | 68 mil triângulos | 65 mil | Ganho pequeno: os modelos ainda são simples. Vai pesar com os modelos finais |
| Uma divisão de sombra, no lugar de quatro | 92 mil triângulos, 4,3 ciclos | 65 mil, 4,05 | Vale a pena |
| Sombra real | 3,1 ciclos, 35 FPS | 4,05 ciclos, 30 a 32 FPS | É o recurso visual mais caro, junto com as texturas |
| Resolução interna de 75%, no lugar de 100% | 5,6 ciclos | 4,05 | O ajuste que mais alivia a GPU |
| Reflexo do céu | 3,9 ciclos | 4,5 | Só no Alto e no Ultra |
| Texturas da cidade | 3,0 ciclos, 36 FPS | 3,9, 33 FPS | Ler só as texturas de cada superfície poupou 12% da GPU, com a mesma imagem |
| Níveis de simulação do trânsito | 32 FPS | 33 FPS | Dentro da margem de erro |
| Decoração em MultiMesh | 111 chamadas | 119 chamadas | Desenhar os objetos distantes custa 8 chamadas e nenhum tempo mensurável |
| Névoa | 3,7 ciclos | 3,9 ciclos | Quase de graça |

Fila de 3 quadros e outros modos de sincronização com a tela não mudaram nada. Uma linha de execução só para o desenho piorou o p95 de 54 para 60 ms e não foi adotada.

**Setores**, com nitro a 31 m/s em tempo real, quatro percursos: nenhuma espera por chão. O encaixe mais lento de uma parte de setor levou 6,8 ms, e o do chão caiu de 13 para 1,3 ms.

**Processador: física, trânsito e pedestres.** Com menos de 60 quadros por segundo, cada quadro repete o passo da partida 2 ou 3 vezes, então tudo o que está dentro do passo pesa em dobro. Medido no computador na mesma viagem, com 2,5 passos por quadro, em milésimos de ms por quadro:

| Lugar | Antes, média | Depois, média | Antes, p95 | Depois, p95 |
|---|---|---|---|---|
| Paulista | 2380 | 1900 | 3520 | 2620 |
| Centro estreito | 3270 | 2300 | 5040 | 3370 |
| Cruzamento | 2170 | 1800 | 2910 | 2400 |
| Viaduto | 2390 | 1960 | 3510 | 2960 |

O que mudou, sem mudar nenhuma regra:

- **Carro do jogador:** uma cápsula deitada no lugar de três esferas com o mesmo contorno. A engine compara cada forma com cada triângulo em volta. O movimento custava 440 µs por passo no centro estreito e passou a 175 µs. Repetindo movimentos gravados em oito lugares, a posição muda 0,3 mm em média, e em 80 ruas o carro percorre a mesma distância sem tranco. A cápsula encontra um pouco mais o falso teto que a engine às vezes vê na emenda de dois triângulos (3 vezes em 33 mil passos, contra nenhuma), e a correção que já existia no carro resolve.
- **Veículo parado** não refaz posição nem apoio no chão, e a lista de quebrados só é refeita quando algo quebra ou é consertado.
- **Uma vez por quadro, e não por passo:** manchas de sombra, rótulos da cidade e acompanhamento das vozes no som.
- **Buscas menores:** objetos e grupos de pessoas são filtrados antes de ordenar, e a altura do chão é lida com uma consulta a menos.
- **Idioma do aparelho:** perguntado uma vez por segundo, e não a cada texto de cada quadro.

A mesma viagem, com colisões, dá a mesma posição de todos os veículos e pessoas ao centímetro em 76 momentos comparados, antes e depois. A exceção é a cápsula, comparada à parte.

#### Triplo de veículos, pessoas e objetos

> Situação de 28/12/2026. Em 29/12/2026 as quantidades de veículos e pessoas foram reduzidas à metade (seção 12.3).

Depois desse ganho, a densidade triplicou. Sem compensação, o custo por quadro quase dobraria. O que o trouxe de volta:

- **Longe, em turnos:** o veículo distante anda e decide de vez em quando, com o tempo acumulado, e se apoia no chão por um ponto em vez de dois.
- **Pessoas distantes** dão passos de 0,67 s, desenhados como deslize contínuo.
- **Busca por quadrados do mapa:** cada pessoa e cada veículo só procura quem está por perto, em vez de percorrer todos.
- **Desenho:** quem está atrás da câmera ou de lado sai da conta antes de qualquer cálculo.

Tempo por quadro no computador, em microssegundos, no ritmo do celular (2,5 passos por quadro):

| Lugar | Antes do ganho, densidade antiga | Agora, com o triplo |
|---|---|---|
| Paulista | 2.500 | 3.140 |
| Centro estreito | 3.420 | 3.680 |
| Cruzamento | 2.280 | 2.870 |
| Viaduto | 2.480 | 2.840 |

Em média, 18% a mais do que a versão com um terço da densidade.

No S10, no mesmo aparelho e na mesma hora, com o percurso de medição (`tests/phone.sh bench`):

| Perfil Médio | Densidade antiga | Triplo |
|---|---|---|
| FPS, média dos cinco lugares | 30,3 | 29,7 |
| Paulista | 30,4 | 31,1 |
| Centro estreito | 29,9 | 30,2 |
| Cruzamento da Ipiranga | 29,5 | 27,5 |
| Viaduto do Chá | 31,4 | 28,9 |
| Paulista com nitro | 30,4 | 31,0 |
| Quadro, p95 | 57,4 ms | 56,7 ms |
| CPU por quadro | 20,3 ms | 21,7 ms |
| Chamadas de desenho | 139 | 203 |

No perfil Baixo, o triplo dá 34,9 FPS em média, de 33,6 a 36,4 conforme o lugar.

O calor pesa mais que a densidade. Depois de quase três horas de testes seguidos, com a bateria a 41 °C, o Baixo caiu para 24 FPS na Paulista com nitro. Dois minutos de descanso o levaram de volta a 36.

O trânsito denso revelou um defeito antigo: um veículo capotado sobre o hatch o empurrava através do asfalto, e o carro voltava ao ponto de partida. Agora a rua segura o carro e o veículo é lançado para fora.

Revelou também que os bandos de pombos fugiam conforme o som das buzinas, que segue os quadros desenhados: a mesma partida podia dar resultados diferentes em dois aparelhos. A simulação passou a decidir quando batidas e buzinas espantam os bandos. O som só acompanha.

#### Limitações

- **O ganho do processador e a densidade triplicada foram medidos juntos no S10**, não um de cada vez. Se um aparelho mais fraco não aguentar, as quantidades são constantes no topo de world/traffic.gd e world/crowd/crowd.gd.
- **A meta de 60 FPS não foi atingida no S10.** No percurso de medição, o Médio fica perto de 30 FPS e o Baixo, de 37. A CPU gasta cerca de 21 ms por quadro, com dois passos de física em cada um, e limita tanto quanto a GPU. O jogo é exportado com o modelo de depuração da engine, em que os scripts rodam mais devagar. Quanto se ganha com o modelo de lançamento ainda não foi medido.
- A engine testa a oclusão numa imagem de baixa resolução e pode perder uma fresta muito pequena. No mapa anterior isso apagava um prédio distante na Rua São Bento. Na cidade nova, a verificação `view_look` não encontra nenhum caso.
- Só um Android foi medido. Não há aparelho iOS nem preset de exportação para ele.
- A física da engine não repete capotagens com exatidão. Por isso, em rede, o servidor envia a posição dos destroços (seção 17.3).
- Não há iluminação pré-calculada.
- A cidade distante é um arquivo gerado. Precisa ser refeita com `tools/view.gd` quando mudarem o mapa, as texturas ou o shader das ruas. O jogo avisa no log.
- A luz e o asfalto finais entraram depois da medição dos perfis. Uma medição curta na Paulista e no centro, já com o asfalto final, deu de 29 a 31 FPS no Médio e 37 no Baixo. Jogando normalmente na Paulista, na versão final e com o aparelho já aquecido por horas de teste, o Médio ficou entre 23 e 26 FPS, com quedas a 17. A diferença para o percurso de medição ainda não foi explicada.

## 21. Pipeline de produção e uso de IA

1. Definir o grafo viário, níveis, rotas e pontos de referência, e só depois gerar o blockout (seção 4.4). Congelar a versão aprovada.
2. Produzir um corredor completo de teste, com iluminação, poucas fachadas modulares, quatro veículos funcionais e uma pequena variedade de objetos destrutíveis.
3. Validar dirigibilidade, colisão, tráfego e pedestrian safety antes de ornamentar a cidade inteira.
4. Desenvolver kit de materiais e assets, produzir variações sob especificação de escala/pivô/materiais. Usar IA para conceito, referências, propostas de variação, scripts de automação e testes; revisar retopologia, UV, escala e colisores de modelos gerados.
5. Importar pelo pipeline glTF/GLB, com validação de UVs, nomes, transformações, texturas, LOD e collider. Salvar fonte Blender e export separado.
6. Criar bibliotecas de cenas editáveis e setores. As alterações de IA em assets/código devem ser pequenas, verificáveis e sem sobrescrever arquivos aprovados indiscriminadamente.
7. Usar controle de versão, commits por sistema e testes regressivos. Não modificar topografia, formato do mapa, largura das ruas ou posição de assets aprovados sem solicitação explícita.
8. Expandir por quarteirões depois de aprovar diversão e desempenho do recorte inicial.

## 22. Roteiro oficial de desenvolvimento

Substitui as fases da versão 2.1. Cada atividade só começa com aprovação expressa do idealizador.

| Atividade | Descrição | Seções | Situação |
|---|---|---|---|
| 01 | Atualização integral do GDD | todas | Concluída em 29/12/2026 |
| 02 | Redimensionamento do mapa | 4, 12.3, 20.2 | Executada em 29/12/2026, em validação |
| 03 | Malha viária e topografia | 4.2, 4.4, 5.4, 14 | Executada em 29/12/2026 e validada no computador e no Galaxy S10. Aguarda a aprovação do idealizador |
| 04 | Estrutura dos quarteirões e colisões | 5.5 | Executada em 29/12/2026 e validada no computador e no Galaxy S10. Não concluída: falta a aprovação do idealizador |
| 05 | Desempenho e arquitetura de renderização | 20 | Executada em 29/12/2026 e medida no Galaxy S10, com 30 FPS no Médio. Não concluída: a partida de dez minutos no S10 já foi medida, e falta o iOS |
| 06 | Física dos veículos e nitro | 8, 9, 10, 11 | Executada em 29/12/2026 e validada no computador e no Galaxy S10. Não concluída: falta o idealizador dirigir e aprovar as sensações |
| 07 | Layouts de controle | 9.2, 18.1 | Executada em 29/12/2026 e validada no computador e no Galaxy S10, com toques simulados. Não concluída: falta uma pessoa confirmar o conforto dos polegares e a vibração |
| 08 | Multiplayer e largada circular | 4.5, 10.4, 17 | Executada em 29/12/2026. Validada com dez jogadores, um deles no Galaxy S10. Batida entre jogadores igual à dos veículos do trânsito desde o mesmo dia (seção 10.4). Partida de dez minutos validada. Não concluída: faltam mais aparelhos, internet móvel e a hospedagem do servidor |
| 09 | Sistema competitivo de serviços | 16.1 a 16.4 | Executada em 29/12/2026. Disputa validada com dez jogadores automáticos, um deles no Galaxy S10. Não concluída: falta uma partida com pessoas para aprovar a quantidade e o ritmo das ofertas |
| 10 | Economia, pontuação e regras da partida | 16.5, 17.1 | Executada em 29/12/2026 e validada numa partida inteira de dez minutos com dez jogadores automáticos, um deles no Galaxy S10. Não concluída: falta o idealizador aprovar a gorjeta (metade do prazo) e o desconto proporcional, que são interpretações do que ele pediu |
| 11 | Interface e HUD | 18 | Executada em 29/12/2026 e validada no computador, em quatro formatos de tela, três idiomas e três tipos de recorte, e aberta no Galaxy S10. Não concluída: ranking com dez jogadores já visto no aparelho. Faltam nome e avatar das contas e a aprovação do idealizador |
| 12 | Trânsito e semáforos | 12, 4.6 | Executada em 29/12/2026 e validada no computador e no Galaxy S10, inclusive numa partida de dez minutos. Não concluída: falta a aprovação do idealizador |
| 13 | NPCs, navegação e animações | 13, 4.6 | Executada em 29/12/2026 e validada no computador e no Galaxy S10: esquiva a cerca de 2 m, veículo que passa sem contato, praças, 25 de Março, lojas e todos os movimentos da seção 13.6. No S10 passaram as dez suítes de pessoas, animais, trabalhos e rede, com 29,7 FPS na partida em rede. Não concluída: falta a aprovação do idealizador |
| 14 | Identidade visual, texturas e materiais | 5, 6 | Executada em 29/12/2026: fachadas, lojas, 18 marcos, calçadas, praças, luz, rostos anime e pontos turísticos abertos ao carro. Validada no computador e no Galaxy S10, com cerca de 30 FPS no perfil Médio (seção 20.5). Pendências: `level` reprova por 45 pontos de viaduto, anteriores a esta atividade, e a licença dos 7 modelos `awbme_*` não está confirmada. **Concluída:** aprovada pelo idealizador em 29/12/2026 |
| 15 | Ambientação, vegetação, animais e torcedores | 5.6, 13.5 | Implementada em 29/12/2026 com uniformes e camisas provisórios, sem escudos. Aguarda as artes e a aprovação |
| 16 | Sistema climático | 7.1 | Implementada em 29/12/2026. Aguarda aprovação |
| 17 | Áudio e dublagem | 19 | Implementada com vozes provisórias em 29/12/2026. A dublagem final depende da licença de vozes |
| 18 | Testes finais e balanceamento | 23 | Rodada no computador e no S10 em 30/12/2026. Não concluída: quatro conjuntos falham no S10, falta medir chuva e torcida, o iOS e o equilíbrio jogado por pessoas |

A estrutura viária e geográfica antecede a modelagem definitiva dos monumentos e o detalhamento da cidade. Se a física ou o controle não forem divertidos num único cruzamento, não será a Avenida Paulista inteira que resolverá o problema.

## 23. Critérios de aceitação e testes

### Rodada final de 29/12/2026 (atividade 18)

| Verificação | Resultado |
|---|---|
| Computador, bateria completa (62 conjuntos) | 61 passaram. `market` falhou uma vez (um motorista ficou 129 s sem serviço, limite de 120) e passou nas quatro repetições: o resultado varia de uma rodada para outra |
| Corrigido na rodada | 58 bancos e carrinhos das praças flutuavam 10 a 14 cm; a visão distante estava desatualizada; 45 pontos do trânsito ficavam até 9 cm fora do piso em dois viadutos inclinados de lado |
| Partida simulada inteira, no computador | Sem erros. Adversários com 8 ou 9 serviços e R$ 454 a 672, nenhum parado por 10 s ou mais, torcida de 36, os três climas, memória de 209 para 211 MB |
| Galaxy S10 (30/12/2026) | Rodaram os 29 conjuntos que faltavam: 24 passaram de primeira e `places` na repetição. Falham: `life` (uma pessoa parada 2,9 s dentro de um objeto) e `audio_crash`, `audio_break` e `audio_sky` (os três já falhavam no aparelho em 28/12). A partida de dez minutos em rede passou |
| Desempenho no S10 | 29 a 30 quadros por segundo no início da partida e cerca de 27 no 1º minuto. O resto da medição caiu na tela de pausa e não vale. Chuva e torcida continuam sem medida |
| iOS | O jogo não roda no simulador (tentado em 30/12/2026, iPhone 17 Pro, iOS 26.5): o Godot 4.8 oficial só traz a biblioteca de simulador para Intel; adaptada a de iPhone, o app compila e fecha ao abrir nos três modos de desenho. Precisa de um iPhone para testar |

### 23.0 Mapa

- A área jogável tem 2.000.000 m², em formato quadrado, com a Praça da Sé no centro geométrico.
- Todos os marcos prioritários existem, em escala original e fora das pistas.
- A Paulista é mais alta que o Centro Histórico, e este é mais alto que o Vale do Anhangabaú.
- Nenhuma rua sem saída, nenhuma abertura para fora e nenhuma referência às dimensões antigas.
- Pelo menos duas rotas independentes entre quaisquer duas regiões.
- Túneis, viadutos e cruzamentos percorridos por veículo, sem buraco, degrau ou colisão invisível.
- O jogador não atravessa as bordas, nem por nitro, destroços ou salto.

### 23.1 Veículos e colisões

- As capacidades e filtros da garagem correspondem exatamente à ficha: hatch 3/2, sedã 4/3, perua 4/4, van 1/10, sem contar motorista.
- Entrar com cada veículo e verificar ofertas válidas e inválidas.
- Um veículo leve NPC reage mais fortemente do que um caminhão em impacto comparável.
- Um sedã NPC pode capotar ao ser atingido em ângulo e velocidade suficientes; raspada leve não causa lançamento extremo.
- Um caminhão produz tranco forte e não é arremessado como um objeto pequeno. O carro do jogador não é destruído.
- Testar batidas frontais, traseiras, laterais, em ângulo, com nitro, em cadeia e próximo à borda.
- Raspar numa fachada não prende o veículo. Jogador não prende em fragmento pequeno nem fica sem controle por período excessivo.
- Motor de física não produz impulsos infinitos, atravessamento de estruturas ou jitter contínuo.

### 23.2 Destruição e mundo

- Cones, bancas, carrinhos, postes destrutíveis e árvores selecionadas respondem a batidas; partes caem com aparência coerente.
- Prédios, pilares e barreiras que fecham o mapa nunca são destruídos.
- A mesma destruição vista por jogadores distintos não cria bloqueios contraditórios de gameplay.
- Destroços não acumulam indefinidamente; objetos não surgem/desaparecem perto da câmera.
- Rotas e eventos continuam válidos após caos ambiental temporário.

### 23.3 Pedestres

- Testar o carro próprio e NPCs em velocidade baixa, alta e nitro, reta, ré, curva, salto, colisão em cadeia e vários veículos.
- Nenhum agente humano ou animal registra impulso, ferimento, queda ou lançamento, e nenhum veículo perde velocidade ao passar por um deles.
- A reação visível começa a cerca de 2 metros e só para quem está na trajetória. Ninguém foge a cinco ou dez metros.
- Pessoas se deslocam de maneira coerente com sua mobilidade. Cadeirantes mantêm sua representação; animais fogem.
- Ninguém desliza: pés e deslocamento andam juntos.
- Não há incentivo financeiro por assustar ou perseguir seres vivos.
- Multidão não desaparece para esconder uma falha.

### 23.4 Trânsito e desempenho

- Cruzamento com fila, troca de semáforo, motos, ônibus/caminhões e vários choques não fica permanentemente bloqueado.
- Há trânsito ativo suficiente no Mercado Municipal, República, Nove de Julho e Paulista para definir a experiência.
- Testar 10 minutos de partida sem crescimento contínuo de memória, sem travadas recorrentes de streaming e sem redução do trânsito a ruas vazias.
- Comparar densidades, resolução, LOD e sombras no Android e iOS reais. Medir média, percentis e picos de frame time.
- Rampas funcionam com os quatro veículos, especialmente van mais pesada. GPS entende ruas em níveis diferentes.

### 23.5 Serviços, economia e partida

- Dez aceites simultâneos da mesma oferta resultam em um único dono; os outros nove voltam a aguardar.
- Quem tem serviço ativo não recebe ofertas e volta a receber ao encerrá-lo.
- Antecipado, no prazo, atrasado e expirado pagam exatamente a tabela da seção 16.5, inclusive no limite de 50% e em 150% do prazo.
- Uma rota mais longa que a de referência não aumenta o pagamento.
- O ranking reflete o saldo líquido, e o cronômetro é o mesmo em todos os aparelhos.
- Dez veículos do maior modelo largam na Praça da Sé sem se tocar e saem por direções diferentes.

### 23.6 Interface, clima e som

- A interface respeita recortes, gestos e a margem de 20 pixels nos aparelhos testados, com o cenário em toda a tela.
- O layout de controle escolhido continua valendo depois de fechar o jogo.
- As ferramentas de diagnóstico não aparecem na versão pública.
- O clima muda sem salto visível, é igual para todos e não prejudica a leitura da pista.
- No máximo dois pedestres falam por passagem, e os passageiros só comentam o que está acontecendo.

## 24. Decisões a validar

1. Renderizador de produção, modelos de aparelhos Android/iOS e metas medidas de memória/frame time.
2. Câmera final: perseguição mais baixa ou versão elevada, com demonstração lado a lado.
3. Velocidades máximas, massas, curvas de aceleração, frenagem e agilidade dos quatro veículos: valores iniciais definidos na atividade 06 (seção 8.2), a confirmar jogando no aparelho.
4. Preço/desbloqueio do veículo inicial e demais carros.
5. Fórmula do prazo e prazo de busca (seção 16.5), quantidade e recorrência de ofertas (seção 16.2): valores iniciais definidos, a confirmar jogando.
6. Resolvida em 29/12/2026: não há multa, o saldo nunca diminui, e o desempate está na seção 17.1.
7. Colisões entre jogadores: iguais às dos veículos NPC, por pedido do idealizador em 29/12/2026 (seção 10.4). Falta confirmar jogando se perseguir e bater de propósito precisa de algum limite. Ausência de danos nos veículos já definida.
8. Frequência das mudanças de clima e efeito da chuva sobre a aderência dos pneus.
9. Hospedagem do servidor da partida: provedor, região, custo e quantas partidas ao mesmo tempo. O desenho da autoridade e a capacidade para dez jogadores foram definidos na atividade 08 (seção 17.3).
10. Densidade de cada região (seção 12.3.1), depois de medida no aparelho.
11. Direito de uso de uniformes, escudos e marcas de clubes, e licença do serviço de vozes.
12. Resolvida em 29/12/2026: a sala é completada com jogadores fictícios (seção 17.1), depois de 30 s de espera. Falta confirmar o tempo.

## 25. Fundação Start, conteúdo remoto e persistência

### 25.1 Plataforma e fluxo inicial

Godot 4 e Blender instalados localmente no Mac; Git para versionamento. Android e iOS exclusivamente em landscape. Inglês como fallback; detectar idioma do dispositivo e selecionar inglês, português brasileiro ou espanhol pelo código de idioma, com recursos en, pt-BR e es (variante regional espanhola a validar). Todos os textos externalizados, inclusive erros de inicialização; traduções mínimas embarcadas para funcionar antes da rede.

A etapa Start tem três telas: Loading, Home e Game (entrada no mapa). Outras telas, como garagem, configurações e entrada com conta, são incorporadas nas atividades correspondentes. Loading é sempre a primeira cena, inclusive após reinício. Home só é liberada após validação do manifesto e conclusão das atualizações obrigatórias.

### 25.2 Manifesto e compatibilidade

Manifesto JSON publicado no Firebase Storage; consulta obrigatória a cada abertura. Proposta de contrato: schema_version, manifest_version, season_id, plataformas com versão/build mínimo e intervalo compatível, URL oficial da loja, catálogo de itens com id estável, versão, caminho Storage, tamanho e SHA-256, e lista de remoções. O manifesto referencia conteúdo remoto, não precisa incorporar todos os binários. Separar textos por chave/idioma ou pequenos arquivos independentes para atualizar somente o necessário; imagens de interface e catálogos/preços não jogáveis também são remotos. Não baixar novamente conteúdo idêntico. Preços reais de compras in-app vêm da loja; economia e compras devem ser validadas pelo backend, não confiadas ao cache.

Mapa, modelos e texturas do mundo jogável, veículos jogáveis, física, scripts e mecânicas são distribuídos exclusivamente em builds pelas lojas Android/iOS. Não baixar código executável, cenas jogáveis ou alterações de regras de gameplay pelo manifesto. Temporadas coordenam build compatível e revisão de conteúdo; publicar build e confirmar disponibilidade antes de exigir sua versão. Se houver incompatibilidade, bloquear Home e encaminhar à loja oficial. Não ativar temporada parcialmente incompatível.

### 25.3 Atualização incremental obrigatória

1. Abrir SQLite, aplicar migrações e recuperar a última revisão íntegra.
2. Consultar manifesto remoto; validar formato, origem e compatibilidade do build.
3. Comparar IDs, versões e hashes com índice local; baixar apenas itens ausentes/alterados, aplicar remoções explícitas e preservar os demais.
4. Baixar em staging, validar tamanho/hash, persistir arquivos e metadados; ativar revisão de forma atômica somente após sucesso integral. Preservar revisão anterior para recuperação, sem permitir acesso com atualização obrigatória pendente.
5. Sincronizar dados persistentes aplicáveis; liberar Home somente após requisitos obrigatórios concluídos.

Falha de rede, manifesto inválido, falta de espaço ou download incompleto mantêm Loading com mensagem localizada e opção de tentar novamente. Política inicial estrita: sem verificar manifesto remoto não prosseguir. Não mostrar progresso fictício. Retomar downloads quando possível e não baixar novamente itens já validados. Se apenas uma chave textual mudou, atualizar somente essa unidade e os metadados necessários. Primeira instalação baixa somente conteúdo necessário e ausente.

### 25.4 SQLite e Firebase

SQLite é o banco local escolhido; Godot não inclui SQLite nativamente. Selecionar e testar extensão/plugin compatível com Android arm64 e iOS arm64, incluindo exportação, migrações e licenciamento. Firebase também requer integração validada (SDK/plugin ou backend HTTPS); não presumir SDK oficial Godot. Proposta: Firestore para perfil, progresso, garagem, preferências sincronizáveis e dados persistentes; Storage para manifesto e assets remotos. SQLite guarda dados estruturados, catálogo, índice de conteúdo, revisões e fila de sincronização; arquivos de imagem podem ficar em user:// com referências no banco, evitando blobs desnecessários. Não armazenar segredos ou credenciais administrativas no cliente.

Sincronização por identificador estável de usuário, revisões, operações idempotentes e timestamps de servidor. Backend autoritativo para saldo, compras, desbloqueios e recompensas; não resolver saldo por last-write-wins. Preferências simples podem usar revisão mais recente. Separar dados por usuário; migrações não podem apagar progresso. Enquanto a autenticação da seção 25.6 não for implementada, manter o contrato de identidade e o adaptador de teste, sem fingir sincronização de conta. Física, tráfego, destruição e posição em partida pertencem ao servidor multiplayer, não ao Firebase/SQLite persistente.

### 25.5 Critérios de aceite Start

- Loading inicia sempre; en/pt/es selecionados corretamente e idiomas não suportados caem em inglês.
- Manifesto igual: nenhum asset é baixado; texto alterado: somente unidade alterada; imagem alterada: somente imagem alterada; remoção: somente item indicado.
- Build incompatível, rede indisponível ou checksum incorreto: Home bloqueada, mensagem e retry adequados; atualização interrompida não corrompe cache.
- Reinício mantém SQLite e conteúdo validado; sincronização não duplica recompensas nem mistura usuários.
- Home abre Game de teste em landscape; exportação Android/iOS e integrações reais devem ser verificadas nos dispositivos antes de declarar prontidão.

### 25.6 Autenticação e avatar

Autenticação futura com **Google** e **Apple**. O avatar vem inicialmente da conta, quando disponível, e pode ser personalizado pelo jogador. A arquitetura existente de persistência local, SQLite, Firebase, manifesto de atualização e distribuição de conteúdo é preservada.

Ainda não há atividade autorizada para implementar a autenticação.

## 26. Referências consultadas

As seguintes fontes sustentam a análise pública da referência e as propostas de Godot. Não constituem autorização para uso dos recursos originais do jogo.

- SEGA, anúncio de Crazy Taxi: World Tour: https://sega.co.jp/en/release/260608_1.html
- Página do jogo na Steam, mecânicas e modos anunciados: https://store.steampowered.com/app/2924540
- SEGA, revelação do mapa do Brasil: https://sega.prezly.com/crazy-taxi-world-tour-races-to-brazil-with-new-map-reveal
- SEGA, teste multiplayer fechado: https://sega.prezly.com/segar-announces-multiplayer-closed-network-test-for-crazy-taxi-world-tour
- Entrevista com a equipe sobre liberdade, recompensas e mapas: https://automaton-media.com/en/interviews/what-are-the-indispensable-elements-crazy-taxi-world-tour-inherits-developers-talk-about-the-importance-of-music-balancing-freedom-map-design/
- Prévia sobre técnicas de direção e desafios contextuais: https://www.videogameschronicle.com/features/crazy-taxi-world-tour-feels-like-the-offspring-of-the-original-crazy-taxi-and-forza-horizon-in-the-best-way/
- Prévia sobre saltos em rampas e ladeiras: https://nintendoworldreport.com/preview/76870/crazy-taxi-world-tour-preview
- Impressões de controle e colisões no teste de rede: https://www.pushsquare.com/previews/crazy-taxi-world-tours-beta-test-transported-me-back-to-a-bygone-era-of-online-multiplayer
- Godot, VehicleBody3D: https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html
- Godot, renderizadores: https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html
- Godot, LightmapGI: https://docs.godotengine.org/en/stable/classes/class_lightmapgi.html
- Godot, pós-processamento: https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html
- Godot, occlusion culling: https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html
- Godot, MultiMesh: https://docs.godotengine.org/en/stable/classes/class_multimesh.html
- Godot, carregamento em background: https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
- Godot, Navegação: https://docs.godotengine.org/en/stable/classes/class_navigationagent3d.html
- Godot, multiplayer: https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html
- Mixamo, animações humanas: https://www.mixamo.com/
- ElevenLabs, geração de vozes: https://elevenlabs.io/

**Fim da versão 3.0.**
