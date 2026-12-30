# TRAMPO | Prompt inicial de implementação

Atue como engenheiro sênior de jogos Godot 4. Implemente exclusivamente a etapa Start do TRAMPO, conforme docs/TRAMPO_GDD_v3.0.md. Leia o GDD integralmente antes de alterar arquivos. O GDD é a fonte de requisitos; não implemente o jogo inteiro nesta etapa. Trabalhe no repositório local existente, inspecione sua estrutura e preserve arquivos e decisões anteriores. Se vazio, inicialize um projeto Godot 4 estável com GDScript. Blender e Godot serão executados localmente no Mac. Não introduza infraestrutura de desktop remoto.

## Objetivo e escopo

TRAMPO é um jogo 3D de direção arcade em São Paulo condensada (2 km²), inspirado na filosofia de Crazy Taxi, com trânsito intenso, física exagerada e multiplayer futuro de até dez jogadores. Nesta etapa, entregue apenas a fundação de aplicação, não o mapa final, física, tráfego, garagem, economia completa ou multiplayer. Não copiar assets da referência.

## Plataforma e localização

Android e iOS, landscape obrigatório, interface adaptada a diferentes proporções e safe areas. Configure renderizador Mobile como ponto de partida e documente requisitos de exportação. Idioma padrão/fallback inglês; detectar locale do dispositivo e selecionar inglês, português brasileiro ou espanhol. Externalizar textos; incluir traduções mínimas embarcadas para Loading, erros e Home. Não fixar textos na lógica. Não inventar uma tela de seleção de idioma nesta etapa.

## Cenas

- Loading: cena principal obrigatória em toda inicialização; progresso real por etapa, mensagens localizadas, retry e encaminhamento à loja quando necessário. Não liberar Home se manifesto não verificado ou atualização obrigatória incompleta.
- Home: interface inicial simples, botão Play que entra em Game. Não criar login, cadastro, garagem ou telas adicionais sem autorização.
- Game: cena 3D mínima de teste com chão, luz e câmera, sem simular que São Paulo está pronta. Permitir retorno de teste à Home. As três cenas são apenas o início da arquitetura.

## Arquitetura sugerida

Organize cenas, scripts, recursos, serviços, dados, localização e testes por responsabilidade. Separe Bootstrap, LocalizationService, ManifestService, ContentUpdateService, LocalDatabase, ProfileRepository, SyncService e SceneRouter. Use autoloads apenas para serviços globais necessários. Interfaces/adaptadores devem permitir testes sem Firebase, mas mocks nunca podem liberar o fluxo de produção ou mascarar falhas. Evite dependências circulares e constantes de ambiente espalhadas pelo código.

## Manifesto e distribuição

Firebase Storage hospeda manifesto JSON e conteúdo não jogável: textos, imagens de interface, catálogos, preços de economia interna e demais metadados. Assets do mundo jogável, scripts, cenas, modelos, texturas de cenário, física e mecânicas somente via atualização oficial nas lojas. Preços monetários de compras in-app devem vir da loja. Não executar código remoto.

Defina contrato versionado com schema_version, manifest_version, season_id, compatibilidade por plataforma/build, URL de loja, itens identificados por ID estável, versão, caminho, tamanho, SHA-256 e remoções. Forneça exemplo de manifesto e documente o processo de publicação de temporada: disponibilizar build compatível nas lojas antes de exigir atualização; bloquear versão incompatível e não misturar temporadas. Não inventar URLs reais, credenciais ou IDs de aplicativos.

A cada inicialização: abrir banco e migrar; obter e validar manifesto; verificar build; comparar catálogo com índice local; baixar somente itens necessários ausentes ou modificados; validar integridade; aplicar remoções; ativar revisão de maneira atômica; sincronizar dados persistentes aplicáveis; abrir Home. Se somente um texto mudou, baixar apenas aquela unidade textual (e manifesto), não todo idioma ou catálogo. Organize granularidade de publicação para permitir isso. Se nada mudou, não baixar assets. Use staging e recuperação após interrupção. Nunca liberar Home usando revisão antiga quando atualização obrigatória estiver pendente. Sem rede para validar manifesto, bloquear e oferecer retry. Não apresentar progresso fictício.

## Persistência e sincronização

SQLite local para perfil, preferências, progresso, garagem futura, catálogos, índice de conteúdo, migrações e fila de sincronização. Imagens podem ser arquivos em user:// indexados no banco. Godot não possui SQLite nativo: antes de escolher plugin, verificar manutenção, licença, exportação Android/iOS e suporte arm64. Documentar instalação e testes; não inventar APIs de plugin. Firebase Storage para conteúdo e Firestore (proposta) para dados persistentes. Verificar integração real Godot/Firebase; se credenciais ou dependências não estiverem disponíveis, entregar adaptadores, fixtures e instruções explícitas, sem afirmar conexão real.

Identidade do usuário ainda não definida. Não criar login nem escolher autenticação definitiva. Preparar interface de identidade e sincronização com perfil de teste somente em desenvolvimento; não misturar contas. Operações idempotentes, revisões e migrações transacionais; backend autoritativo para saldo e recompensas futuras. Firebase não é servidor de física ou estado de partida. Não incluir chaves administrativas no cliente. Documentar regras de segurança e configuração de ambiente.

## Entregáveis e testes

Entregar projeto executável, estrutura de arquivos, três cenas, serviços, traduções, esquema/migrações SQLite, manifesto de exemplo, fixtures de atualização e README com execução local, dependências, configuração Firebase e exportação. Testar idioma suportado e fallback; manifesto igual; mudança de uma chave; imagem alterada; remoção; instalação inicial; build incompatível; falha de rede; hash incorreto; interrupção e retomada; persistência após reinício; idempotência; navegação Loading/Home/Game. Testar que mocks não operam em produção. Verificar exportações reais quando ambiente e credenciais permitirem. Não declarar testes executados sem executá-los.

Antes de começar, apresente plano curto e identifique dependências e bloqueios reais. Depois implemente incrementalmente, execute testes disponíveis e relate arquivos alterados, resultados e pendências. Não avance para o mapa completo ou outras fases sem aprovação. Não alterar GDD unilateralmente.
