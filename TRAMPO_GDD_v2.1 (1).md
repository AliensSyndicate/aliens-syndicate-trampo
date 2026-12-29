# TRAMPO
## Game Design Document (GDD) e especificação técnica inicial

**Versão:** 2.1 | **Data:** 27/12/2026 | **Status:** base de desenvolvimento, sujeita à validação dos itens marcados como propostas.

Este documento consolida a retomada do TRAMPO em Godot, agora ambientado em uma versão condensada do Centro de São Paulo. Crazy Taxi: World Tour é uma referência de gênero, ritmo, leitura urbana, dirigibilidade e espetáculo físico, não uma especificação a ser copiada. O TRAMPO terá cidade, veículos, personagens, marcas, missões, interface e recursos audiovisuais próprios.

### Como ler este documento

- **Definido:** requisito informado pelo idealizador ou estabelecido anteriormente e mantido nesta retomada.
- **Proposta:** sugestão técnica ou de design para implementar os requisitos. Não é decisão definitiva.
- **A validar:** informação ainda não confirmada; deve ser testada ou decidida antes de virar regra rígida.
- Números de capacidade, área, duração de partida e nitro têm origem nas definições do projeto. Faixas de desempenho, densidade e parâmetros de física indicadas como propostas não são medições de Crazy Taxi.

## 1. Ficha do projeto

| Campo | Definição |
|---|---|
| Nome | TRAMPO |
| Gênero | Ação e direção arcade em mundo urbano aberto |
| Ambientação | São Paulo, Centro e eixo da Avenida Nove de Julho até a Paulista |
| Área jogável | 4 km², quadrado contínuo de 2.000 × 2.000 m |
| Plataforma | Android e iOS |
| Orientação | Horizontal |
| Engine | Godot 4, versão estável a fixar no início do projeto |
| Linguagem | GDScript, como proposta inicial |
| Modelagem | Blender, exportação glTF/GLB |
| Idiomas | Inglês (fallback), português e espanhol; seleção automática pelo dispositivo |
| Multiplayer | Até 10 jogadores por partida, 10 minutos, conforme desenho anterior; validar desempenho |
| Progressão | Serviços, dinheiro e garagem; evitar vantagens competitivas compráveis |
| Referência | Crazy Taxi: World Tour, com identidade brasileira própria |

## 2. Visão e pilares

O jogador trabalha na cidade, disputando passageiros, encomendas e outros serviços de transporte. Não é um simulador de regras de trânsito, nem um jogo de corrida em circuito. É ação urbana com um veículo que é fácil de controlar e capaz de interagir de forma espetacular com uma cidade cheia de gente, tráfego e objetos.

1. **Cidade intensamente viva.** Muito carro, ônibus, caminhão, motocicleta, pedestres, comércio e atividade urbana. O trânsito é uma mecânica, não decoração.
2. **Caos reversível.** Colisões e destruição exageradas, com consequências visualmente divertidas e sem transformar a sessão numa punição constante.
3. **Carro favorecido.** O veículo do jogador tem vantagem física contra NPCs e elementos destrutíveis, proporcional à diferença de massa e ao impacto. O jogador não deve ficar permanentemente imobilizado.
4. **Pedestres protegidos.** Pessoas e animais nunca são atropelados, feridos nem lançados pelo veículo. Reagem antes de haver contato, esquivando-se e expressando indignação.
5. **Direção acessível, domínio profundo.** Ações básicas são fáceis; conhecer atalhos, curvas, derrapagem, saltos e frenagem melhora resultados.
6. **São Paulo reconhecível.** Geografia condensada e ajustada para jogar, preservando a identidade arquitetônica e os pontos de referência.
7. **Escolha estratégica de veículo.** A capacidade de transporte e o comportamento do carro definem a natureza do trabalho, sem classes cosméticas que não afetam a partida.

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
| Recompensas por jogar com estilo e cumprir objetivos | Pontuar eficiência e manobras sem penalizar a derrapagem, a exploração ou colisões com props |
| Competição online por passageiros | Desenvolver uma disputa original entre trabalhadores e entre diferentes serviços |
| Variação de iluminação, fachadas, cores, materiais e detalhes | Almejar uma estética urbana estilizada, rica e legível no hardware mobile |

As capturas publicadas mostram fachadas detalhadas e distinguíveis, ruas com desníveis, iluminação externa direcional, superfícies com rugosidades diferentes, veículos estilizados, partículas de fumaça e faíscas. Elas não revelam contagem de triângulos, resolução real das texturas, motor, algoritmos de trânsito, configurações do solver ou método de iluminação da produção. Nenhuma dessas informações é presumida como fato.

Conforme entrevista de Kenji Kanno e da equipe, a referência privilegia a recompensa em vez do castigo e a sensação autêntica da cidade em vez de copiar a malha viária inteira. Essa filosofia fundamenta a adaptação para o TRAMPO.

### 3.2 O que NÃO copiar

Mapas e níveis da referência, personagens, veículos distintivos, interfaces, marcas, efeitos sonoros, músicas e outros recursos não serão reproduzidos. Usar a referência para avaliar sensação, resposta, ritmo, legibilidade e desempenho, desenvolvendo conteúdo próprio.

## 4. Mapa de São Paulo

### 4.1 Macroestrutura definida

Área de 4 km², em um quadrado de 2.000 × 2.000 m. Cada unidade do Godot corresponde a um metro. As distâncias entre pontos de referência são condensadas. O recorte incluirá:

- Mercado Municipal e entorno comercial, com ruas estreitas, entregas curtas e tráfego intenso.
- Sé e Centro Histórico, praças, ladeiras, ruas antigas e cruzamentos.
- República e entorno, edifícios característicos, lojas, quarteirões e vias com múltiplas rotas.
- Praça da Bandeira, ligações viárias, viadutos e mudanças de nível.
- Avenida Nove de Julho, eixo estruturador entre Centro e Paulista.
- Avenida Paulista, dinâmica de vias largas, pontos de embarque e trechos de alta velocidade.

A cidade deverá parecer contínua, sem telas de carregamento durante a partida. A geometria final do recorte e a posição exata de interligações ainda serão decididas no blockout.

### 4.1.1 Marcos aprovados

- Centro: Impostômetro (Rua Boa Vista, painel funcional com valores fictícios), Rua 25 de Março, Ladeira Porto Geral, Praça da Sé, Catedral da Sé, Viaduto do Chá, Vale do Anhangabaú, Theatro Municipal, Mosteiro São Bento, Terminal Parque Dom Pedro II, Mercado Municipal, Pátio do Colégio, Martinelli, Altino Arantes, Viaduto Santa Ifigênia, Largo São Francisco, Praça do Patriarca, Galeria do Rock e Praça Ramos de Azevedo.
- República e Bela Vista: Praça da República, Copan, Edifício Itália, Praça Roosevelt, Praça e Terminal Bandeira, esquina Ipiranga/São João, Praça da Liberdade, Bixiga e Praça Dom Orione.
- Eixos: avenidas Nove de Julho, Paulista, São João, Ipiranga, Brigadeiro Luís Antônio (correção de Faria Lima), Prestes Maia e São Luís; ruas da Consolação, Augusta, São Bento, Boa Vista, Líbero Badaró, Cantareira, Direita, XV de Novembro, 24 de Maio, Santa Ifigênia, Treze de Maio e Galvão Bueno; Ligação Leste-Oeste.
- Paulista: MASP, Mirante 9 de Julho, Parque Trianon, FIESP e Conjunto Nacional; túnel da Nove de Julho e túnel São João Paulo II (Anhangabaú/Prestes Maia).
- Metrô: Consolação, Brigadeiro, Sé, São Bento, República, Anhangabaú e Trianon-MASP; apenas acessos externos necessários.
- Luz inclui reservas obrigatórias para a Estação da Luz e a Pinacoteca dentro do recorte.

### 4.2 Princípios de level design, topografia e conectividade

- Preservar as silhuetas e referências mais reconhecíveis; reduzir distâncias sem reduzir de forma indiscriminada a largura de vias, calçadas e veículos.
- **Topografia não plana:** a Avenida Paulista posiciona-se na crista elevada em relação ao Centro Histórico e ao Vale do Anhangabaú (região baixa), com transições graduais de altitude, ladeiras, vales, rampas, túneis (São João Paulo II e Nove de Julho) e viadutos (Viaduto do Chá, Santa Ifigênia e Ligação Leste-Oeste) integrados ao terreno e com gabarito livre mínimo de 6,5 m para veículos pesados.
- Criar combinação variada de avenidas principais, avenidas secundárias, ruas comerciais, ruas estreitas, paralelas, transversais, diagonais (como a Avenida São Luís), curvas, ladeiras, rotatórias, alças de acesso e becos transitáveis com saída.
- **Continuidade e grafo viário obrigatório:** toda via possui entrada e saída funcionais (zero ruas sem saída, zero trechos isolados e zero vias apontando para fora do perímetro jogável). A malha é um grafo de cruzamentos e trechos em níveis, definido e aprovado antes de qualquer geometria, conforme a seção 4.4. A validação automatizada detecta segmentos desconectados, ruas sem saída, regiões isoladas, cruzamentos inválidos, sobreposições incorretas entre níveis, saída do perímetro e regiões dependentes de um único acesso.
- Cada eixo importante deve ter alternativas por rotas paralelas, curvas, praças ou atalhos.
- Pontos de serviço ficam perto das vias, com acesso legível e espaço para parar.
- Rampas e cruzamentos não podem ser meros objetos repetidos: devem conectar rotas e permitir decisões.
- Toda rota de mão única do trânsito pode ser atravessada pelo jogador se a geometria e a segurança dos NPCs permitirem. O GPS orienta, não exige obediência.
- Viadutos, túneis e ruas em níveis diferentes terão ligação em grafo explícito. Uma rua acima de outra não deve gerar uma conexão falsa.
- Evitar estacionamentos, interiores ou quarteirões acessíveis sem função no gameplay apenas para aumentar a área.

### 4.3 Limites naturais da cidade e continuidade cenográfica

O limite da área jogável de 4 km² (2.000 × 2.000 m) é construído naturalmente por meio da arquitetura urbana, sem paredes invisíveis como mecanismo principal:

- **Circuito periférico contínuo:** avenidas e ruas periféricas conectadas à malha interna formam um anel contínuo nos quatro lados do mapa. A **Avenida Paulista** constitui a margem sul da área jogável.
- **Lado externo fechado por arquitetura:** no lado das quatro vias periféricas voltado para o exterior do mapa existe uma sequência contínua de blocos arquitetônicos provisórios com colisores estruturais indestrutíveis e altura suficiente para impedir ultrapassagens por colisões, rampas ou saltos. Esse lado não possui entradas de ruas, transversais, garagens acessíveis, becos ou aberturas transitáveis.
- **Lado interno conectado:** o lado das vias periféricas voltado para o interior da cidade possui múltiplas conexões com a malha viária interna.
- **Área cenográfica não jogável:** além dos limites dos 4 km² existe uma faixa cenográfica externa preparada para representar a continuidade visual de São Paulo (terreno e silhuetas urbanas distantes), sem criar falsas entradas ou caminhos aparentemente acessíveis ao jogador.

| Local de limite | Solução adotada | Tratamento técnico |
|---|---|---|
| Quatro margens periféricas (incluindo Av. Paulista) | Sequência contínua de blocos arquitetônicos provisórios no lado externo | Colisor estrutural indestrutível, sem aberturas ou vias apontando para fora |
| Túneis e viadutos próximos às bordas | Integração completa ao anel periférico interno (ex.: Túnel Nove de Julho conectado à Paulista) | Gabarito >= 6,5 m, acessos e saídas exclusivamente dentro da área jogável |
| Extensão além dos 4 km² | Área cenográfica não jogável (`ScenicHorizon`) | Malha visual distante sem colisão jogável nem falsas entradas |

Cones, cavaletes e fitas podem quebrar e voar, mas nunca são a única proteção da borda. Os blocos arquitetônicos do perímetro não podem ser destruídos e garantem que o jogador não caia no vazio nem ultrapasse os limites por salto ou colisão.

### 4.4 Metodologia da malha viária

**Adotada em 28/12/2026.** Substitui o método anterior, em que as ruas eram faixas pintadas sobre o terreno. A geometria 3D passa a ser consequência de uma estrutura lógica já validada (*Graph-Based Procedural Road Generation*).

1. **Tabela de vias.** Única parte feita à mão: nome, categoria, pontos de passagem, mão única, túneis e viadutos. O traçado vem do OpenStreetMap, reduzido a 48% por igual e girado para que a Avenida Paulista fique na margem sul. Ângulos e direções continuam reais.
2. **Grafo.** Nós com id, posição, altitude, tipo e nível. Trechos com id, nós, nome, categoria, largura, faixas, sentido, pontos intermediários, estrutura, superfície e limite de inclinação. Nenhuma geometria é gerada enquanto o grafo não for aprovado.
3. **Alturas.** Elevação pública real como ponto de partida. Terreno e vias são ajustados juntos, até que toda via respeite a inclinação de sua categoria e a altura livre de 6,5 m.
4. **Malha.** Uma única superfície contínua de pista, meio-fio, calçada e quadra, sem faces sobrepostas. Rampas, túneis e viadutos são peças próprias, ligadas ao grafo.
5. **Perímetro.** Anel contínuo de vias com fileira fechada de blocos provisórios do lado de fora.
6. **Validação.** O validador reprova a etapa e interrompe a geração em qualquer erro estrutural. A parte física roda no celular, com raios sob as rodas em todas as faixas e com o veículo do jogo percorrendo todas as vias. Uma medição independente confere a cidade montada: nenhuma rua sem saída, nenhum degrau e nenhum objeto fora do nível do chão.

A geração é determinística e acontece antes da compilação. O jogo só carrega o resultado pronto, dividido em 100 setores. Trânsito, pedestres, navegação, minimapa e áudio leem o mesmo grafo: não existem dois mapas.

| Categoria | Faixas | Largura da pista | Inclinação máxima |
|---|---|---|---|
| Avenida principal e via periférica | 4 | 14 m | 6% |
| Avenida secundária | 4 | 12 m | 8% |
| Transversal | 2 | 9 m | 10% |
| Rua local e residencial | 2 | 7,5 a 8 m | 10% |
| Rua comercial e atalho | 2 | 7 m | 10% |
| Túnel e viaduto | 4 | 14 m | 8% |
| Exceções nomeadas na tabela de vias | | | até 15% |

**Malha de 28/12/2026**, a primeira por este método:

| Medida | Valor |
|---|---|
| Vias, cruzamentos e trechos | 164 vias, 285 cruzamentos, 485 trechos, 59,7 km |
| Componentes desconectados e ruas sem saída | nenhum |
| Regiões com uma única ligação | nenhuma, nem com túneis e viadutos fechados |
| Circuito periférico | contínuo, com 51 trechos e 51 ligações para dentro |
| Níveis separados | túneis Nove de Julho e São João Paulo II; viadutos do Chá, Santa Ifigênia, Nove de Julho, Júlio de Mesquita Filho e Jaceguai |
| Altitude relativa | Paulista a 46 m, Sé a 11 m, Anhangabaú a 1 m |

Vias com exceção de inclinação: Rua da Consolação, Avenida Brigadeiro Luís Antônio, Avenida Rangel Pestana e Rua Pires da Mota (7,5%), Viaduto Nove de Julho e Túnel Nove de Julho (8,5%), Avenida São João (10%), Túnel São João Paulo II (10,5%), Ladeira General Carneiro (12%) e Ladeira Porto Geral (15%).

Mudanças de traçado são feitas na tabela de vias, seguidas de nova geração e validação. Editar a malha final à mão não é permitido, porque a próxima geração desfaz a edição. Arquivos e comandos estão no README, em "Malha viária".

## 5. Modelagem e construção do cenário

### 5.1 Direção de arte

Realismo estilizado. Proporção de arquitetura próxima da realidade, detalhes seletivos, cores vivas controladas, silhuetas claras e aparência brasileira. A produção privilegia legibilidade, materiais e iluminação, não a quantidade de polígonos.

A Sé, o Mercado Municipal, viadutos, Copan, fachadas comerciais e o perfil de edifícios da Paulista podem servir como referências reais para ativos originais. Não é necessário modelar interiores. Marcas fictícias e nomes próprios do TRAMPO serão predominantes.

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

Primeiro congelar o blockout de vias, cruzamentos, inclinações, alturas e pontos de referência. Depois construir os assets ao redor das vias. A malha visual do asfalto e a malha de colisão precisam compartilhar as mesmas alturas, sem degraus invisíveis.

É proibido alterar automaticamente terreno, largura de rua, posição de edifícios aprovados ou toda a iluminação para acomodar um asset novo. Mudanças de topografia exigem revisão explícita. Importações de ativos não podem sobrescrever cenas já aprovadas.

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

## 7. Iluminação, atmosfera e efeitos

Configuração recomendada: dia ensolarado ou parcialmente nublado, inicialmente fixo. A cidade deve ter contraste, sombras que dão profundidade e leitura instantânea do chão.

- Luz direcional para o sol, sombras dinâmicas concentradas perto do jogador.
- Ambiente e céu para iluminar as áreas de sombra, sem preto absoluto.
- Verificar LightmapGI por setor para arquitetura estática e probes para veículos e personagens, considerando memória e transições de streaming.
- Reflexos aproximados por cubemaps/probes no veículo e em superfícies selecionadas.
- Sombras simplificadas sob veículos e pedestres, como fallback quando a qualidade dinâmica for reduzida. **Implementado:** a sombra real vai até a distância do perfil (0 a 110 m) e além dela cada veículo tem a sua mancha simples. Ver a seção 20.5.
- Névoa de distância sutil para dar profundidade ao skyline sem esconder a via.
- Fumaça de pneus, poeira, faíscas, estilhaços e rastros de nitro com duração e número limitados.
- Se houver iluminação noturna futuramente, usar um perfil separado; não tornar ciclo dia/noite obrigatório para a primeira versão.

Godot Mobile é a primeira opção a validar no hardware real. Compatibility pode ser uma alternativa para aparelhos menos potentes, mas requer testes de materiais e iluminação. Não depender de efeitos exclusivos do Forward+ para a aparência principal do jogo.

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

### 8.3 Elegibilidade dos serviços

O gerador de ofertas cruza requisitos de passageiros e caixas com a capacidade disponível. Exemplo: um trabalho de quatro passageiros não aparece para hatch ou van; um trabalho de oito pacotes exige van entre os quatro modelos atuais; um trabalho de quatro caixas é possível com perua ou van. Se um serviço misturar passageiros e volumes, ambos os requisitos devem ser satisfeitos.

A proposta mantém um serviço ativo por vez para evitar complexidade prematura. Se houver fila, não reservar capacidade de dois trabalhos simultâneos sem regra explícita. A forma de compra, desbloqueio ou empréstimo do veículo inicial permanece a decidir. É recomendado travar a troca de carro durante uma partida e liberar novamente na garagem.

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

### 9.2 Controles mobile

Definições anteriores mantidas como ponto de partida: aceleração automática, direção manual, botão de freio e derrapagem com freio + direção. Quando praticamente parado, avaliar ré acionada de modo explícito, sem conflito com o freio. Nitro com ativação manual. Controles à esquerda/direita conforme teste de ergonomia.

O tocar e soltar deve responder imediatamente. Curva de input e suavização precisam ser mínimas; o jogador não deve sentir atraso para iniciar uma deriva. Não lotar a tela com marchas, acelerador, embreagem, mapa grande e menus. O minimapa segue a seção 15. Botão de pausa e informações de serviço devem ocupar espaço reduzido.

### 9.3 Nitro

Definição anterior: +30% de velocidade máxima durante 5 segundos, recarga automática em 30 segundos, ativação manual. Esses valores são ponto de partida e precisam ser reavaliados com a nova escala da cidade e a diferença entre os quatro veículos. Nitro não torna o carro imune a barreiras estruturais nem altera a proteção de pedestres.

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

### 10.3 Resolução técnica proposta

1. Classificar as duas entidades, suas massas de gameplay, proteção, estado, velocidade e tipo de contato.
2. Calcular velocidade relativa ao longo da normal do contato, razão de massas e energia aparente disponível.
3. Aplicar impulso e torque ao NPC ou prop, considerando ponto de contato. Favorecer respostas visuais agressivas sem quebrar estabilidade da simulação.
4. Aplicar resposta reduzida e limitada ao jogador, em vez de repassar integralmente a reação do NPC.
5. Garantir que a resposta customizada não some duas vezes o impulso do solver do motor. Definir estratégia única de tratamento, sincronizar o evento no passo de física e evitar reprocessar o mesmo impacto.
6. Ativar CCD ou testes de colisão varridos para veículos rápidos e objetos críticos, e impedir atravessamento de paredes.
7. Disparar partículas, impacto sonoro, leve vibração e reação da câmera proporcionais à intensidade.
8. Recuperar controle, corrigir inclinação excessiva gradualmente e preservar as regras de borda.

A massa física é parâmetro do modelo; multiplicadores por categoria serão dados editáveis. Fixar valores depois de medir colisões, não antes. Nunca aplicar o multiplicador de vantagem a pedestres, animais, limites do mapa ou de forma injusta entre jogadores no multiplayer.

### 10.4 Danos e recuperação

O veículo do jogador não é destruído e não perde permanentemente a capacidade de entregar serviços por acidentes. Nenhum veículo apresenta dano visual ou mecânico; impactos são comunicados por movimento, som e partículas externas. Veículos NPC capotados ou deslocados entrarão em estado físico, repouso, recuperação/limpeza e retorno ao pool. Evitar reciclagem diante da câmera.

O multiplayer exige regra específica para jogador contra jogador, preferencialmente simétrica e limitada, para evitar vantagem por latência, mass hacking ou imobilização repetitiva. A massa e os atributos do veículo continuam relevantes; decisões sobre ataques intencionais a outros jogadores permanecem em aberto.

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

**Implementado (28/12/2026):** world/ruins.gd registra identificador, setor, estado e revisão de cada prop quebrado, ignora eventos com revisão antiga e entrega o estado de um setor a quem chega depois. O lugar fica vazio de perto e de longe, e o objeto só volta após 30 s sem nenhum jogador a menos de 60 m, fora da vista e com o lugar livre. Falta ligar o registro à rede, que ainda não existe. Fragmentos: no máximo 45 ao mesmo tempo e 4 quebras por passo, repouso forçado após 20 s ou a mais de 120 m do jogador mais próximo, e desenho até 120 m.

### 11.2 Orçamento de caos

Limitar por frame os eventos de quebra, corpos em movimento e efeitos. Priorizar contato próximo ao jogador e à câmera, com secundários tratados visualmente. Colisão em cadeia continua válida dentro do orçamento. Ao atingir o teto, degradar fragmentos e efeitos, NÃO remover o tráfego principal ou reduzir automaticamente a vantagem do jogador; colisões continuam funcionais com representação mais simples.

## 12. Trânsito urbano

### 12.1 Requisito de densidade elevada

Trânsito intenso e constante é obrigatório. São Paulo vazia descaracterizaria o TRAMPO. A cidade precisa ter carros particulares, utilitários, motos, ônibus, caminhões, veículos estacionados, filas, semáforos e mudanças de faixa. O jogador pode aproveitar espaços, contramão, calçadas livres e atalhos, mas sempre encontrará obstáculos interessantes.

Não basta criar veículos que andem aleatoriamente. A direção normal dos NPCs contrasta com o caos causado pelo jogador.

### 12.2 Sistema de vias para NPCs

- Grafo dirigido por faixa, com curvas suaves, sentidos de circulação, conexões de conversão, zonas de espera e pontos de spawn/saída.
- Semáforos, prioridade em cruzamentos e distâncias mínimas da fila.
- Variação de velocidade e intenção; veículos freiam e reagem aos obstáculos.
- Rotas consistentes sem teleportes ostensivos, com trocas de faixa controladas por disponibilidade de espaço.
- Veículos de emergência/eventos especiais ficam como expansão, não condição para lançar o núcleo.

Trânsito pode ser cinemático enquanto segue normalmente sua faixa, evitando simular suspensão de todos os carros. Perto do jogador, veículos controlados por IA mantêm colliders relevantes. Ao sofrer impacto, entram em estado físico temporário, com transição que preserva velocidade e orientação. O controlador de faixa fica desativado enquanto o veículo está capotando; ele não deve lutar contra a simulação física. Ao recuperar ou sair da área de interesse, é reciclado.

### 12.3 Densidade adaptativa sem esvaziar a cidade

Usar zonas de interesse da câmera e do jogador. Priorizar tráfego denso nas vias visíveis e conectadas, manter corredores livres de forma natural e preservar circulação fora da tela em simulação simplificada. O spawn deve ser fora do campo visual, respeitando espaço, direção, colisão e a projeção de movimento. Despawn nunca perto de uma colisão visível.

**Implementado (28/12/2026):** a simulação tem três níveis pela distância ao jogador mais próximo (world/tiers.gd). Até 40 m, todos os passos. Até 110 m, um passo em cada 2 e um terço das decisões. Além disso, um passo em cada 6 e um sexto das decisões. O nível nunca depende do que está na tela, para que todos os aparelhos e o servidor cheguem ao mesmo resultado.

**Densidade triplicada (28/12/2026):** São Paulo tem trânsito caótico e calçada cheia, e o jogo passou a ter o triplo de tudo em volta do jogador. As quantidades são iguais em todos os perfis gráficos, porque mudam a partida.

| Em volta do jogador | Antes | Agora |
|---|---|---|
| Veículos | 40 | 120 |
| Pessoas (Paulista, centro, República, Sé) | 111, 127, 120, 135 | 314, 413, 369, 415 |
| Animais (mesmos lugares) | 24, 67, 26, 48 | 98, 182, 173, 186 |
| Objetos com física (mesmos lugares) | 22, 54, 49, 51 | 83, 177, 144, 150 |
| Lugares de objetos no mapa inteiro | 3.568 | 11.270 |

Entraram sete objetos novos que quebram ou tombam: lixeira, caixotes de feira, banco, placa, vaso, orelhão e barraca de camelô, com vendedor e cliente. A calçada recebe algo a cada quatro metros, sem ocupar travessias nem fechar a passagem. Com tanta gente na rua, a velocidade média do trânsito na Paulista caiu de 5,0 para 4,3 m/s, e as filas ficaram maiores. Nenhum veículo fica parado para sempre.

Proposta de teste inicial no vertical slice: comparar cenários de 30, 60 e 100 veículos visíveis/ativos em diferentes níveis de simulação, medindo separadamente carros detalhados e fluxos simplificados. Esses números são cargas de teste, não promessa de desempenho ou limite final. A versão final deve definir densidade por via e dispositivos, depois dos testes. Em hardware limitado, simplificar geometria, frequência da IA e partículas antes de deixar São Paulo deserta.

### 12.4 Congestionamento divertido

Trânsito denso não significa bloquear todas as pistas indefinidamente. Garantir espaços para manobra, rotas alternativas e comportamento que gere oportunidades. Semáforos e veículos formam congestionamentos temporários distribuídos. Após batidas, liberar a circulação e impedir acúmulo de dezenas de carros capotados em um único cruzamento durante toda a partida.

## 13. Pedestres e animais: sistema inviolável de proteção

### 13.1 Regra absoluta

Pessoas, crianças, idosos, pessoas com deficiência, cadeirantes e animais podem estar na cidade. Nenhum pode ser atropelado, sofrer ragdoll provocado pelo carro, ser arremessado fisicamente, ferido ou receber pontuação por uma situação de perigo. Não existe mecânica de atropelamento.

A reação deve ser expressiva e antecipada: desviar, afastar-se, correr quando cabível, recuar, puxar-se para lugar seguro e reclamar do motorista. Idosos, cadeirantes e outras pessoas com mobilidade reduzida usam deslocamentos coerentes com sua condição, por exemplo manobrar a cadeira ou mudar de direção. Não se deve fazer um cadeirante simplesmente sair correndo como se não usasse cadeira. Para crianças, animais e pessoas mais vulneráveis, a proteção deve funcionar com margem suficiente. Animais fogem, não falam.

### 13.2 Previsão de trajetória

A esquiva não deve aguardar o contato do collider. Cada agente relevante avalia corredores de risco a partir da posição, direção, velocidade e possibilidade de mudança de trajetória dos veículos próximos, incluindo o jogador e, em multiplayer, os demais jogadores.

1. Prever a região que o veículo pode varrer em seu horizonte próximo, incluindo sua largura e margem de segurança.
2. Identificar pessoas/animais que já estão ou pretendem entrar nessa região.
3. Selecionar área segura lateral, recuo, calçada livre ou zona protegida, considerando outros agentes e veículos.
4. Reagir antecipadamente com animação de surpresa e deslocamento. Em cadeirantes, usar animação e movimento próprios.
5. Reavaliar continuamente, inclusive em curvas, nitro, ré, salto e troca repentina de trajetória.
6. Depois da ameaça, retomar a atividade urbana e, quando adequado, emitir gritos, reclamações, gestos ou latidos.

A mesma proteção vale para destroços e veículos NPC projetados. Pessoas não podem ser feridas por um poste ou carro lançado, direta ou indiretamente. Criar categorias físicas e filtros de colisão que bloqueiam interação destrutiva com seres vivos.

### 13.3 Última barreira de segurança

A previsão é uma medida de apresentação, não garantia suficiente por si só. O sistema deve incluir verificação de volume varrido em passo fixo, área segura de evasão emergencial e camada de colisão sem resposta física destrutiva entre veículos, destroços e pedestres. Se a previsão falhar, priorizar a integridade visual e física: ajustar a trajetória/posição do agente ou impedir a sobreposição visível por uma reação emergencial controlada. Em situações complexas, recuar ou interromper o veículo se for o único meio de impedir contato perceptível.

Não usar apenas pedestres como props sem collider com atravessamento visível em todos os casos. A regra é nunca haver impacto entre o carro e a pessoa, não simplesmente remover o ragdoll.

### 13.4 Densidade e comportamento

Agentes andam pelas calçadas, esperam para atravessar, conversam, carregam sacolas, usam cadeira de rodas, saem de lojas, passeiam com animais. Combinar rotas de calçada, pontos de interesse, animações e navegação local. Animações sutis e vozes variadas em PT-BR. Não repetir o mesmo xingamento dezenas de vezes em sequência; controlar a sobreposição de áudio. Pedestres distantes podem ser aglomerados com atualização e animação reduzidas. Não eliminar multidão para resolver um problema de efeitos.

O comportamento de reclamação é humor urbano, não incentivo a perseguir pessoas. Não conceder bônus, multiplicadores, dinheiro ou conquistas por assustar pedestres.

## 14. Rampas, saltos e verticalidade

Rampas e ladeiras fazem parte da arquitetura jogável: descidas do Centro, acessos de viaduto, conexões urbanas, estacionamentos simplificados e obras com estruturas próprias. Não haverá botão dedicado de salto no desenho inicial. O salto acontece quando o veículo alcança a borda em velocidade adequada.

- Modelar transições de inclinação progressivas, sem degrau invisível.
- Definir entrada, velocidade de compromisso, saída, trajetória e zona de pouso. Permitir rota alternativa pelo solo.
- Calcular velocidade vertical a partir da inclinação e da velocidade de saída, com assistência limitada para preservar uma trajetória satisfatória e evitar saltos imprevisíveis.
- Durante o voo, permitir controle aéreo modesto, sem transformar o carro num veículo voador.
- No pouso, detectar solo, amortecer, preservar a velocidade horizontal na medida do possível e tocar efeitos relevantes.
- Evitar criar rampas cuja aterrissagem atravessa a borda, termina em pedestres ou exige posição precisa impossível no touch.
- Distinguir rampas válidas de cones/props e de colisores de calçada. Um cone não deve catapultar o veículo como uma rampa.

Cada salto deve ser testado com hatch, sedã, perua, van, cargas diferentes e nitro. A massa maior pode produzir trajetória e impacto diferentes, mas todos os veículos devem ser capazes de usar os atalhos previstos para sua classe. O fato de uma van não caber em um beco pode ser intencional; ficar presa irreversivelmente não.

## 15. Câmera

Crazy Taxi: World Tour serve como referência de sensação de velocidade e visibilidade traseira do veículo. O TRAMPO precisa testar uma câmera em terceira pessoa elevada e inclinada, em comparação com uma câmera de perseguição mais próxima.

Proposta inicial: câmera de perseguição elevada, mostrando a zona à frente, lateral, aproximação de pedestres e próxima curva. A câmera acompanha com suavidade e previsão baseada em velocidade, mas não atrasa em mudanças importantes de direção. FOV aumenta moderadamente com nitro/velocidade. Ajustar altura em túneis, paredes, viadutos e durante saltos. Usar teste de colisão ou SpringArm3D e evitar câmera atravessando fachadas. Tremor de colisão curto e escalonado; opção de reduzir tremor, efeitos e vibração.

**Definido em 28/12/2026:** o jogo tem um minimapa no canto superior esquerdo, em tamanho que não atrapalhe o jogador. Ele representa o mapa do jogo e mostra apenas as ruas, sem edifícios, em cinza-claro com transparência. Gira de acordo com o carro e é limitado por um círculo, porque a cidade é grande demais para caber inteira. Esta definição substitui a anterior, que previa a seta de navegação sem minimapa.

A seta de navegação permanece, junto com o minimapa. A interface de navegação deve apontar para o destino/rota viável e não orientar através de barreiras ou edifícios. Para vias em níveis diferentes, separar distância planar de orientação real do percurso.

## 16. Trabalhos e ofertas

Quatro serviços fictícios mantidos da concepção anterior:

| Aplicativo | Serviço |
|---|---|
| iFome | Retirada e entrega de pedidos/comida |
| Meia Nove | Transporte de passageiros |
| Lála | Transporte rápido de objetos e encomendas |
| Mercado Aberto | Coleta e entrega de mercadorias; possibilidade de múltiplas paradas |

O loop fundamental é explorar, receber oferta elegível, aceitar, coletar ou embarcar, dirigir até o destino indicado, parar/entregar e receber dinheiro. Repetição deve ser rápida, sem abrir um menu completo em todos os passos. Manter uma tarefa ativa como base. A forma exata de ofertas durante uma tarefa ativa permanece a definir; a proposta é mostrar notificações não invasivas sem forçar interrupção.

### 16.1 Dados de uma oferta

Identificador de serviço, origem, destino(s), quantidade de passageiros, quantidade de caixas, valor, prazo ou prioridade se aplicável, regras específicas, estado, veículo elegível, dono/partida. A oferta deve ser gerada com distância de caminho, não apenas distância em linha reta. Garantir que coleta e entrega sejam acessíveis a partir da área jogável.

### 16.2 Embarque e entrega

Usar um raio de interação de aproximadamente 10 metros com o veículo parado como ponto de partida anterior. Validar em campo a tolerância por dimensão do veículo, altura da via, colisão, entrada do passageiro e legibilidade da área. Não aceitar entregas estando em viaduto acima do ponto nem atravessar uma parede. Embarque e desembarque são animações curtas, com proteção de pedestres e estado de transição do carro.

### 16.3 Recompensas

Pagar pelo serviço concluído, com a possibilidade de bônus por rapidez, eficiência, rota/escolha e manobras bem-sucedidas. A pontuação não depende de ferir ou assustar alguém. Bater em props e veículos pode fazer parte do espetáculo; decidir posteriormente se colisões ambientais geram pontos ou apenas efeitos visuais. Evitar que ficar destruindo o mesmo objeto gere dinheiro infinito.

Proposta: desafios contextuais próprios do TRAMPO em rotas específicas, entregas concatenadas, saltos úteis e sequência de serviços, evitando repetição de uma missão idêntica em todo o mapa.

## 17. Multiplayer

A intenção anterior é partida de até dez jogadores durante dez minutos, competindo por faturamento em ofertas espalhadas pela cidade. Isso é uma meta de produto, não garantia técnica. Começar single-player/local e introduzir rede cedo com uma arena reduzida, antes de completar todo o mapa.

Arquitetura recomendada: servidor dedicado autoritativo sobre serviços, relógio, dinheiro, aceite de oferta e estados críticos de colisão. Clientes usam predição/reconciliação para carro próprio e interpolação de remotos. A rede não deve sincronizar cada fragmento, pessoa ou prop decorativo. Separar entidades que afetam gameplay das que são puramente visuais. NPCs de tráfego relevantes precisam de autoridade consistente e eventos de colisão; reação decorativa pode ser reproduzida localmente com base em evento validado.

- Oferta compartilhada é aceita atomicamente pelo servidor; apenas um jogador obtém a reserva.
- Validar capacidade do veículo, posição, estado e conclusão.
- Proteger contra replay de pagamento, velocidade/teleporte anormais e spam de notificações.
- Replicação por relevância espacial, com prioridades para veículos próximos.
- Objetos destruídos que representam obstáculos importantes possuem estado único de partida.
- Trânsito e multidão precisam permanecer coerentes sem replicar tudo a alta frequência.
- Testar latência, perda de pacotes, reconexão, jogadores distantes e choques simultâneos.
- Vantagem física existe contra NPCs; choque jogador contra jogador tem política separada e justa.
- Firebase atende dados persistentes do usuário e do jogo, mas não deve ser usado como loop de física em tempo real. Avaliar ENet do Godot com backend de sessão adequado.

## 18. Interface e feedback

Layout horizontal. Informação primária: dinheiro acumulado, tarefa ativa, destino, indicadores de disponibilidade/capacidade e tempo quando necessário. Minimapa no canto superior esquerdo (seção 15), seta de direção, área de parada e notificações claras. A garagem apresenta quatro veículos de forma comparável, passageiros e pacotes em destaque, além de atributos relativos. Não esconder a capacidade em texto secundário.

Prioridade da apresentação: a estrada, o próximo cruzamento e os riscos próximos. Evitar notificação grande sobre pedestres ou direção. Ofertas são aceitas sem navegar por telas complexas. Caso o smartphone virtual retorne no projeto, somente parado para menus detalhados, com notificações pequenas durante direção.

Feedback de colisões: intensidade visual legível, som distinto por material, pequena vibração opcional, partículas contidas, testemunhas reagindo. Nenhum efeito pode ocultar a via durante vários segundos. Reservar efeitos máximos aos impactos realmente fortes.

## 19. Áudio

O som é importante para sensação de velocidade e caos: camadas de motor por carga/velocidade, pneus, freio, nitro, asfalto, metal, concreto, queda de objetos, buzinas, tráfego, vozes e ambiente urbano.

Priorizar sons próximos, limitar a repetição e usar atenuação e mixagem por importância. Criar identidade sonora original para o jogo, com trilha própria ou material licenciado; não reproduzir músicas ou áudio de Crazy Taxi. O motor da van pode soar mais pesado que o hatch sem implicar mudanças na regra de direção. Disponibilizar volume independente e opção de desligar vibração.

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

O mapa de 4 km² usa 100 setores de 200 m de lado, um arquivo por setor, gerados conforme a seção 4.4. Manter a continuidade de viadutos e segmentos de rota entre setores. Carregar recursos em background e instanciar em lotes; processamento de scene tree e recursos GPU respeita as restrições da engine. Antecipar o carregamento pela velocidade do veículo, não apenas pelo raio fixo. Com nitro, o jogador precisa ter estrada carregada antes de chegar nela.

**Implementado (28/12/2026):** ver a seção 20.5.

Evitar carregar todos os interiores e props. O grafo de ruas e os dados essenciais de serviço podem ficar leves e disponíveis separadamente das malhas. Em multiplayer, a área ativa considera jogadores distantes e a arquitetura do servidor.

### 20.3 Renderização e simulação

- Primeiro validar Godot Mobile e depois definir fallback Compatibility.
- Mesh LOD, HLOD, occlusion culling onde prédios realmente ocultam outros objetos, MultiMesh por regiões para elementos repetidos.
- Colisores primitivos/convexos para corpos dinâmicos, colisores estáticos simplificados para cenário; evitar collider côncavo complexo em corpos móveis.
- Física de alta frequência para veículo próprio, corpos relevantes e testes de segurança; IA de trânsito e multidão distante em frequência reduzida.
- Object pooling para carros, efeitos e fragmentos, com reset completo de estado.
- Controle de dados de animação, luzes, sombras, pixels transparentes, draw calls e texturas.
- Usar Fixed Timestep e interpolação visual adequados. Ajustar solver, CCD, substeps e limites segundo evidências dos testes.
- Registrar métricas de tempo de CPU/GPU, frame time, uso de memória e quantidade de corpos ativos.

### 20.4 Desempenho

Meta proposta: 60 FPS nos dispositivos de teste definidos como alvo, com perfil de 30 FPS estáveis quando necessário e sem mudanças nas regras de jogo. Um frame a 60 FPS tem aproximadamente 16,7 ms; a 30 FPS, 33,3 ms. Avaliar percentis e travadas, não somente média.

Orçamento final de RAM/VRAM, polígonos, draw calls e NPCs depende dos aparelhos alvo ainda não escolhidos. Rodar sessões completas de dez minutos sob calor, com trânsito e destruição repetida. Testar pico de destruição, salto, mudança de setor, cruzamentos e congestão com todos os efeitos. Ajustar custo visual antes de sacrificar o pilar de densidade. Não aprovar aparência apenas pelo editor em desktop.

### 20.5 Renderização do mundo aberto: decisões, parâmetros e medições

**Definido e implementado em 28/12/2026.** A cidade inteira existe como mundo jogável, e cada aparelho processa e desenha só o que precisa.

#### Decisões técnicas

| Tema | Decisão | Motivo |
|---|---|---|
| Setores | 200 m, os mesmos 100 arquivos do mapa. Na memória a 300 m de cada jogador, chão sólido a 280 m, visual completo até a distância do perfil, 4 s de antecedência na direção do movimento e 70 m de folga para soltar | O trânsito vive até 215 m e precisa de chão. Com nitro são 31 m/s, ou 125 m de antecedência |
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

#### Parâmetros configuráveis

| Onde | O que controla |
|---|---|
| world/view/profiles/*.tres | Um arquivo por perfil. Resolução interna, distância de desenho, distância do setor completo, multiplicador de LOD, tamanho de textura, filtro anisotrópico, sombras (distância, tamanho, divisões, suavidade), reflexos, partículas, densidade e alcance da decoração, atmosfera e oclusão |
| world/view/ranges.tres | Distâncias de LOD por categoria |
| world/view/stream.gd | Raio do chão, folga, antecedência e ritmo de carga |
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

Depois desse ganho, a densidade triplicou (seção 12.1). Sem compensação, o custo por quadro quase dobraria. O que o trouxe de volta:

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
- **A meta de 60 FPS não foi atingida no S10.** No percurso de medição, o Médio fica perto de 31 FPS e o Baixo, de 38. A CPU gasta cerca de 21 ms por quadro, com dois passos de física em cada um, e limita tanto quanto a GPU. O jogo é exportado com o modelo de depuração da engine, em que os scripts rodam mais devagar. Quanto se ganha com o modelo de lançamento ainda não foi medido.
- Numa vista da Rua São Bento, a oclusão deixa de desenhar um prédio muito distante, quase apagado na névoa: 87 × 40 pixels. A verificação `view_look` acusa. A engine testa a oclusão numa imagem de baixa resolução e pode perder uma fresta desse tamanho.
- Só um Android foi medido. Não há aparelho iOS nem preset de exportação para ele.
- Ainda não há partida em rede. A mesma partida deu o mesmo resultado no Baixo e no Ultra, mas a física da engine não repete capotagens com exatidão: o servidor terá de enviar a posição dos destroços.
- A opção de partículas de cada perfil ainda não tem efeito, porque o jogo não tem partículas. Não há iluminação pré-calculada.
- Os prédios são caixas provisórias. Os números precisam ser refeitos com os modelos finais.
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

## 22. MVP e fases

| Fase | Entrega | Condição de avanço |
|---|---|---|
| Start | Loading, Home, Game de teste, localização, manifesto e persistência | Atualização incremental e bloqueio obrigatório validados |
| 0. Blockout | Corredor urbano, inclinação, curva, cruzamento, ramificação e limites | Carro percorre todas as rotas sem degraus, quedas ou travamentos |
| 1. Direção | Hatch, derrapagem, frenagem, nitro e saltos | Controle divertido, responsivo, previsível e estável no telefone |
| 2. Caos | Trânsito denso, moto, carro, van e caminhão NPC; cones, postes, árvores, carrinhos | Impactos respeitam massas; NPCs podem capotar; jogador preserva controle; borda permanece sólida |
| 3. Pedestres | Multidão com proteção antecipatória, reações e animais | Nenhum contato/atropelamento, inclusive alta velocidade, curva, ré, salto, destroços e multidão |
| 4. Vertical slice | Bairro com arte, textura, iluminação, garagem de quatro veículos e ao menos um ciclo de serviço | Jogabilidade completa com alta densidade e desempenho no hardware real |
| 5. Rede | Pequena partida de teste com autoridade e sincronização | Serviço não duplica, colisões estáveis e latência tolerável |
| 6. Cidade completa | Detalhar o recorte de 4 km², quatro aplicativos e jobs variados | Continuidade, densidade e desempenho em todo o mapa |
| 7. Polimento | Garagem/loja, áudio, controles, acessibilidade, ajustes de economia, rede | Sessão completa jogável, estável e divertida |

A estrutura viária e geográfica de 4 km² antecede a modelagem definitiva dos monumentos e o detalhamento da cidade. Se a física ou o controle não forem divertidos num único cruzamento, não será a Avenida Paulista inteira que resolverá o problema.

## 23. Critérios de aceitação e testes

### 23.1 Veículos e colisões

- As capacidades e filtros da garagem correspondem exatamente à ficha: hatch 3/2, sedã 4/3, perua 4/4, van 1/10, sem contar motorista.
- Entrar com cada veículo e verificar ofertas válidas e inválidas.
- Um veículo leve NPC reage mais fortemente do que um caminhão em impacto comparável.
- Um sedã NPC pode capotar ao ser atingido em ângulo e velocidade suficientes; raspada leve não causa lançamento extremo.
- Um caminhão produz tranco forte e não é arremessado como um objeto pequeno. O carro do jogador não é destruído.
- Testar batidas frontais, traseiras, laterais, em ângulo, com nitro, em cadeia e próximo à borda.
- Jogador não prende em fragmento pequeno nem fica sem controle por período excessivo.
- Motor de física não produz impulsos infinitos, atravessamento ou jitter contínuo.

### 23.2 Destruição e mundo

- Cones, bancas, carrinhos, postes destrutíveis e árvores selecionadas respondem a batidas; partes caem com aparência coerente.
- Prédios, pilares e barreiras que fecham o mapa nunca são destruídos.
- A mesma destruição vista por jogadores distintos não cria bloqueios contraditórios de gameplay.
- Destroços não acumulam indefinidamente; objetos não surgem/desaparecem perto da câmera.
- Rotas e eventos continuam válidos após caos ambiental temporário.

### 23.3 Pedestres

- Testar o carro próprio e NPCs em velocidade baixa, alta e nitro, reta, ré, curva, salto, colisão em cadeia e vários veículos.
- Teste automatizado de volumes varridos e eventos de sobreposição/contacto. Nenhum agente humano ou animal registra contato destrutivo, ferimento ou lançamento.
- Pessoas antecipam o perigo, deslocam-se de maneira natural e coerente com sua mobilidade. Cadeirantes mantêm sua representação; animais fogem.
- Não há incentivo financeiro por assustar ou perseguir seres vivos.
- Multidão não desaparece para esconder uma falha.

### 23.4 Trânsito e desempenho

- Cruzamento denso com fila, troca de semáforo, motos, ônibus/caminhões e vários choques não fica permanentemente bloqueado.
- Há trânsito ativo suficiente no Mercadão, República, Nove de Julho e Paulista para definir a experiência.
- Testar 10 minutos de partida sem crescimento contínuo de memória, sem travadas recorrentes de streaming e sem redução do trânsito a ruas vazias.
- Comparar densidades, resolução, LOD e sombras no Android e iOS reais. Medir média, percentis e picos de frame time.
- Rampas funcionam com os quatro veículos, especialmente van mais pesada. GPS entende ruas em níveis diferentes.
- O jogador não atravessa as bordas, nem por nitro, destroços ou salto.

## 24. Decisões a validar

1. Versão exata da Godot, renderizador de produção, modelos de aparelhos Android/iOS e metas medidas de memória/frame time.
2. Limites detalhados do recorte, tamanho de cada setor, elevação e localização de rampas obrigatórias.
3. Câmera final: perseguição mais baixa ou versão elevada, com demonstração lado a lado.
4. Velocidades máximas, massas, curvas de aceleração, frenagem e agilidade dos quatro veículos.
5. Preço/desbloqueio do veículo inicial e demais carros; regra de troca fora da partida.
6. Quantidade e recorrência de pedidos, mistura de passageiros/pacotes, critérios de fila e notificações durante serviço ativo.
7. Pontuação de manobras e destruição ambiental versus pagamento de trabalho; prevenir farm.
8. Política simétrica de colisões entre jogadores; ausência de danos nos veículos já definida.
9. Escopo de diferenças de horário, clima, noite e atividades adicionais.
10. Capacidade efetiva do multiplayer com simulação densa em vários setores; desenho da autoridade do trânsito.

## 25. Fundação Start, conteúdo remoto e persistência

### 25.1 Plataforma e fluxo inicial

Godot 4 e Blender instalados localmente no Mac; Git para versionamento. Android e iOS exclusivamente em landscape. Inglês como fallback; detectar idioma do dispositivo e selecionar inglês, português ou espanhol pelo código de idioma, com recursos en, pt-BR e es (variante regional espanhola a validar). Todos os textos externalizados, inclusive erros de inicialização; traduções mínimas embarcadas para funcionar antes da rede.

A etapa Start tem três telas efetivamente definidas: Loading, Home e Game (entrada no mapa). Não criar login nem inventar quarta tela. Outras telas, como garagem, serão incorporadas em etapas posteriores. Loading é sempre a primeira cena, inclusive após reinício. Home só é liberada após validação do manifesto e conclusão das atualizações obrigatórias. Game inicialmente pode ser uma cena 3D de teste; não confundir com entrega da cidade completa.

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

Sincronização por identificador estável de usuário, revisões, operações idempotentes e timestamps de servidor. Backend autoritativo para saldo, compras, desbloqueios e recompensas; não resolver saldo por last-write-wins. Preferências simples podem usar revisão mais recente. Separar dados por usuário; migrações não podem apagar progresso. Identidade/autenticação ainda não definida: não criar tela de login nem fingir sincronização de conta; implementar contrato de identidade e adaptador de teste até aprovação. Física, tráfego, destruição e posição em partida pertencem ao servidor multiplayer, não ao Firebase/SQLite persistente.

### 25.5 Critérios de aceite Start

- Loading inicia sempre; en/pt/es selecionados corretamente e idiomas não suportados caem em inglês.
- Manifesto igual: nenhum asset é baixado; texto alterado: somente unidade alterada; imagem alterada: somente imagem alterada; remoção: somente item indicado.
- Build incompatível, rede indisponível ou checksum incorreto: Home bloqueada, mensagem e retry adequados; atualização interrompida não corrompe cache.
- Reinício mantém SQLite e conteúdo validado; sincronização não duplica recompensas nem mistura usuários.
- Home abre Game de teste em landscape; exportação Android/iOS e integrações reais devem ser verificadas nos dispositivos antes de declarar prontidão.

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

**Fim da versão 2.1.**
