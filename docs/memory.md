# Suwayomi Server no Orange Pi

Registro técnico de 14/12/2026 para a branch `release/orangepi` do fork `byancar/Suwayomi-Server`. Consulte o [README](../README.md#orange-pi-arm64) para instalar e o [workflow ARM64](../.github/workflows/release_orangepi.yml) para conferir a publicação.

## Arquitetura

- A WebUI se comunica com o servidor Kotlin/Javalin por GraphQL em `/api/graphql`. A leitura de imagens usa rotas HTTP. A WebView envia quadros JPEG por WebSocket em `/api/v1/webview`.
- O módulo `server` integra extensões compatíveis com Mihon, OkHttp, fila de downloads e persistência via Exposed. `AndroidCompat` fornece APIs Android e a ponte de navegação com Chromium.
- H2 é o banco padrão. O arquivo principal é `/data/database.mv.db`. O [Compose opcional](../orangepi/compose.postgres.yaml) usa PostgreSQL. A troca de banco exige migração ou restauração.
- A imagem Lite executa Java 21 e a WebUI. A Full adiciona Xvfb e habilita KCEF. O `CEFManager` prepara os binários em `/data/bin/kcef` e inicializa o Chromium na primeira solicitação de WebView. O perfil persistente fica em `/data/cache/kcef`.
- O arquivo [start.sh](../orangepi/start.sh) define as propriedades JVM. O perfil Balanced usa heap de 768 MiB e duas fontes simultâneas. O limite do container também precisa comportar Chromium, memória nativa e Xvfb.

## Build e distribuição

Na raiz, use `make run` para iniciar o servidor com WebUI, `make build` para criar o JAR, `make test` para testes e `make lint` para formatação. O Makefile escolhe o Gradle Wrapper de Windows ou Linux.

O push na branch de release dispara o build com histórico completo, JDK 25 e alvo Java 21. A versão `v2.4.N` usa a contagem de commits. O CI valida a resolução de downloads offline, gera o Debian ARM64 com SHA256SUMS e testa as imagens em runners ARM64. Cada variante publica no GHCR após seus próprios testes.

| Variante | Tag móvel | Tag fixa |
| --- | --- | --- |
| Lite | `orangepi` | `orangepi-v2.4.N` |
| Full | `orangepi-full` | `orangepi-full-v2.4.N` |

O repositório de imagens é `ghcr.io/byancar/suwayomi-server`. Também há tags com o SHA completo. Confira a imagem efetiva com `docker inspect suwayomi --format '{{.Config.Image}}'`. Uma nova publicação exige atualizar a tag fixa no Compose do NAS.

## Operação no NAS

O Orange Pi 4 Pro usa Linux ARM64 com cerca de 4 GiB de RAM e armazenamento NVMe. O Compose de produção publica a porta 5555 para a 4567 do servidor. O serviço FlareSolverr está na mesma rede em `http://flaresolverr:8191`. A Full usa perfil Balanced, limite de 2 GiB, memória compartilhada de 192 MiB e UID/GID 1000. O [Compose de referência](../orangepi/compose.yaml) tem outros padrões.

| Diretório do container | Conteúdo |
| --- | --- |
| `/data` | Banco, configurações, extensões e WebUI |
| `/data/downloads` | Mangás e miniaturas em volume próprio |
| `/data/local` | Biblioteca local |
| `/data/backups` | Backups automáticos, mapeados para a pasta histórica `data/backup` |
| `/backup` | Cópias manuais de recuperação |
| `/data/tmp` | Temporários da JVM e capítulos em montagem |

Antes de trocar a imagem, salvar o Compose e parar só o Suwayomi. Copiar o H2 fechado, configurações e extensões. Validar o Compose e executar `docker compose up -d --no-deps suwayomi`. Comparar versão, biblioteca e categorias com as contagens anteriores. Em caso de incompatibilidade do banco, restaurar a cópia com o servidor parado antes de reativar a imagem anterior.

## Leitura offline

`fetchChapterPages` consulta `ChapterForDownload` e `ChapterDownloadHelper` antes de solicitar páginas à fonte. Quando a extensão desaparece, o nome substituto passa a ser o ID numérico. A partir da v2.4.2520, `DirName.kt` procura o diretório numérico e depois tenta reconstruir o ID a partir de `Nome (IDIOMA)` e revisões de 1 a 10. Exige correspondência única. IDs personalizados ou nomes alterados podem exigir migração manual. Há um [teste com dados fictícios](../server/src/test/kotlin/suwayomi/tachidesk/OfflineSourceDirectoryTest.kt).

## WebView e recuperação

O erro 21 ocorre quando `SingletonLock` aponta para um hostname e PID antigos. A Full usa `flock` em `/data/.suwayomi-full.lock` e registra o proprietário em `/data/.suwayomi-full.owner`. A recuperação automática exige exclusividade e correspondência do proprietário. O Xvfb usa `-displayfd` para escolher uma tela livre após reinícios.

Para perfis legados ou de origem desconhecida, parar o serviço, verificar processos e montagens de todos os consumidores do volume e copiar o perfil preservando links. Mover somente os links `SingletonLock`, `SingletonCookie` e `SingletonSocket` para o backup. Manter o perfil, cookies e banco. Se o Docker ainda indicar processos ativos, aguardar o encerramento antes de intervir. Recriar o container também descarta arquivos de tela antigos em `/tmp`.

O teste [test-profile.sh](../orangepi/test-profile.sh) usa volume descartável, testa concorrência, reinício, troca de hostname, encerramento abrupto e proprietário desconhecido. Verifica um arquivo persistente e quadros JPEG. A persistência de sessões reais exige validação adicional.

## Diagnóstico do Comix

Validar em sequência `/health`, a raiz da WebUI, o WebSocket e a extensão. O navegador abriu `https://comix.li/` e transmitiu imagens depois da recuperação. A extensão retornou HTML quando o parser esperava JSON na consulta de populares. Para reproduzir, consultar `sources { nodes { id name lang } }` no GraphQL e chamar `fetchSourceManga` com o ID atual, tipo `POPULAR` e página 1. Conferir versão da extensão, status HTTP e tipo de conteúdo. O sucesso da página inicial não comprova o funcionamento do catálogo.

## Validação da Full v2.4.2523

O [CI ARM64](https://github.com/byancar/Suwayomi-Server/actions/runs/49310339184) aprovou a imagem `orangepi-full-v2.4.2523` do commit `9fae73ea`. A implantação no NAS manteve a biblioteca e recuperou os links obsoletos após recriação. O erro 21 não reapareceu.

- Em uma inicialização houve um SIGSEGV em `getenv` chamado por `libdbus`. O relatório da JVM ficou em `/data/hs_err_pid7.log`. A causa permanece em investigação. Após um reinício automático o serviço ficou saudável e o Comix voltou a transmitir quadros pela WebView.
- A extensão Comix em inglês ainda recebeu HTTP 403 na API e tentou ler HTML como JSON ao listar os populares. A página inicial e os scripts responderam HTTP 200. Verificar a integração da extensão separadamente antes de atribuir uma nova falha ao perfil.

## Desempenho da biblioteca

Consulte a [análise de desempenho e o plano de experimentos](performance-orangepi.md) para avaliar a arquitetura, os resumos da biblioteca e as metas de latência.

A migration M0069 indexa a biblioteca por usuário e os capítulos por mangá, número e desempates. A consulta de biblioteca usa igualdade direta para `condition.inLibrary = true`. O valor falso continua incluindo obras sem registro do usuário. Ao pedir `nodes.chapters.totalCount` com contadores de leitura, download ou favoritos, o GraphQL reutiliza a agregação do DataLoader da requisição.

Em uma cópia isolada do H2 no Orange Pi 4 Pro com 506 obras na biblioteca e 65.437 capítulos, o EXPLAIN ANALYZE aquecido da consulta de IDs de maior número passou de 297 para 35 ms. A seleção de IDs da biblioteca sem categoria passou de 22 para 12 ms. São amostras individuais de SQL simplificado. A consulta GraphQL completa inclui outros campos e pode levar mais tempo.

O H2 ignorou o índice experimental de categoria. Nos testes de seis consultas de seleção de capítulos com dois ou quatro workers, lotes de 100, 250 e 500 IDs não mostraram vantagem consistente sobre um lote de 506. Mantivemos o agendamento dos DataLoaders e os avisos do Exposed.

### Comparativo GraphQL da Full no NAS

Em 14/12/2026, duas réplicas isoladas com o perfil Balanced e limite de 2 GiB consultaram as mesmas 506 obras com totais, indicadores e seis seletores de capítulos. As 21 respostas de cada imagem tiveram o mesmo hash abreviado. A primeira consulta foi medida separadamente das 20 seguintes. O p95 usa a 19ª amostra em ordem crescente.

| Imagem | Primeira | Mediana quente | p95 quente | CPU acumulada do contêiner durante o teste |
| --- | ---: | ---: | ---: | ---: |
| v2.4.2523 | 5,142 s | 0,936 s | 1,846 s | 124,9 s |
| 62ba49e1 | 7,618 s | 0,902 s | 2,018 s | 142,1 s |

A nova imagem usava 809 MiB ao final. O kernel não forneceu o pico de memória. A primeira inicialização inclui a migração, e tarefas de fundo podem afetar os tempos. Uma rodada por imagem não permite atribuir a regressão a uma causa específica. A melhora de 3,6% na mediana ficou abaixo da meta de 30%. Mantida a v2.4.2523 em produção. Repetir em ordem alternada com a migração já aplicada antes de atualizar o NAS.

## FlareSolverr e respostas JSON

Quando o FlareSolverr informa que nenhum desafio foi detectado, o servidor valida o corpo alternativo 2xx antes de atualizar o User-Agent. O interceptor reconhece JSON por Accept, pelo tipo declarado na resposta ou, com Accept ausente ou genérico, por um segmento `api` ou final `.json` no caminho. HTML solicitado explicitamente permanece HTML.

O servidor aceita JSON puro ou encapsulado em um elemento pre isolado do Chromium. Ele descarta os cabeçalhos da resposta de erro original. Um aviso `Invalid fallback` indica corpo vazio ou formato incompatível e inclui host e status original. Uma recusa HTTP 403 pode persistir mesmo com o serviço funcionando. Testes locais em `FallbackResponseTest`.

## HTTP da origem

Quando o FlareSolverr informa que nao detectou desafio, o interceptor verifica solution.status antes de usar o corpo ou cookies. Erros do documento encerram a tentativa com host e codigo HTTP. Status 0 preserva o codigo original com aviso de status desconhecido. Em 429 nao ha nova tentativa automatica pelo interceptor. Retry-After em segundos e exibido quando disponivel. O status HTTP de POST /v1 descreve apenas o servico interno.
