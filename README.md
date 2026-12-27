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

## Fase 0 · trecho urbano experimental

Toque em Rota para ativar o passeio automático a 16 m/s. Rota alterna entre dois circuitos longitudinais e dois transversais. Aérea permite ver o conjunto e Pausar congela o percurso. Toque em Dirigir para voltar ao modo manual.

A malha provisória mede 176 × 296 m entre barreiras, com três eixos longitudinais, quatro quadras centrais, vias de 16 m, curvas de raio 40 m nas extremidades e 10 m de desnível total. O desenho é esquemático, sem correspondência geográfica definitiva. A altura vem de world/circuit.gd e a colisão usa a própria geometria de world/blockout.gd. O carro de world/tour.gd é uma referência de escala sobre uma curva.

Rode `tools/godot --headless -s tests/map.gd` para verificar apoio lateral e espaço livre de um volume de 2 × 1,5 × 4,2 m a cada 0,5 m nos quatro percursos. Isso não certifica a dirigibilidade física nem o comportamento fora das rotas.

## Fase 1 · direção arcade

Ao entrar na pista, o hatch acelera gradualmente até o limite. Segure Freio à esquerda para desacelerar ou parar. Mantenha Freio por 0,5 s após parar para dar ré até 25,2 km/h. Solte para parar a ré e retomar a aceleração. As setas à direita controlam a direção. Freio com uma seta acima de 8 m/s inicia a derrapagem. Nitro eleva o limite de 24 para 31,2 m/s por 5 segundos e recarrega nos 30 seguintes. Reiniciar reposiciona o carro. No teclado use ←, →, ↓, espaço, P e R. A rampa amarela fica na reta externa em z positivo, no sentido de x crescente, fora das rotas automáticas.

Protótipo em CharacterBody3D com três esferas, aderência lateral variável e câmera de perseguição. O modelo visual é provisório. Execute `tools/godot --headless --fixed-fps 60 -s tests/drive.gd` para validar velocidade, freio, nitro, derrapagem, salto, aterrissagem e saída da barreira.
