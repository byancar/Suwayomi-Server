# Desempenho do Suwayomi no Orange Pi 4 Pro

Análise de 14/12/2026 · Branch `release/orangepi` · Docker Full ARM64

## Recomendação

**Manter Kotlin/JVM e medir o custo de abrir a biblioteca antes de considerar uma reescrita.** A primeira hipótese a testar é que os carregadores GraphQL repetem trabalho ao calcular estatísticas e selecionar capítulos para centenas de obras. Ainda falta medir quanto do tempo total vem do banco, da JVM e da WebUI.

As extensões Mihon/Tachiyomi dependem da JVM, do AndroidCompat e do OkHttp. Uma reescrita em Rust ou Go exigiria manter essa integração ou substituí-la. Migrar para Java manteria a JVM e as mesmas consultas. Nenhuma medição até aqui atribui a lentidão à linguagem.

## O que medimos

A [memória técnica](memory.md#desempenho-da-biblioteca) registra o comparativo entre a Full v2.4.2523 e o commit `62ba49e1`. Usamos uma cópia do H2 com 506 obras na biblioteca e 65.437 capítulos, perfil Balanced, heap de 768 MiB e limite de 2 GiB no contêiner.

| Medida | v2.4.2523 | 62ba49e1 |
| --- | ---: | ---: |
| SQL simplificado de maior número de capítulo | 297 ms | 35 ms |
| SQL simplificado de obras sem categoria | 22 ms | 12 ms |
| Primeira consulta GraphQL | 5,142 s | 7,618 s |
| Mediana das 20 consultas seguintes | 936 ms | 902 ms |
| P95 das 20 consultas seguintes | 1.846 ms | 2.018 ms |

Os tempos de SQL são amostras individuais com cache aquecido. A mediana GraphQL melhorou 3,6%, enquanto a primeira consulta e o p95 pioraram nessa rodada. A inicialização incluiu migração. A comparação precisa ser repetida com a versão atual e o banco já migrado. As consultas concorrentes se sobrepõem, portanto somar seus tempos superestima a espera. A medição GraphQL também exclui a renderização da WebUI.

Em uma leitura em repouso, o NAS tinha 3.848 MiB de RAM, 2.264 MiB disponíveis e 633 MiB de swap ocupada. O Suwayomi usava 738 MiB e 1,09% de CPU. O FlareSolverr usava 532 MiB e 0,30% de CPU. O vmstat não mostrou troca de páginas durante a amostra. Esses dados não indicam o pico sob carga.

## Experimentos em ordem de prioridade

1. **Medir o caminho completo.** Em uma réplica, gravar um perfil com Java Flight Recorder, usando um JDK compatível se necessário. Correlacionar duração e quantidade de consultas por DataLoader com espera por conexão, CPU, alocações, pausas de coleta de lixo e I/O. Medir separadamente o tempo até a primeira tela utilizável na WebUI.
2. **Ajustar concorrência e logs.** Comparar o padrão com dois e quatro carregadores de consultas pesadas em paralelo. Medir o custo do nível DEBUG mantendo avisos e erros. O limite de fontes simultâneas do perfil Balanced controla downloads e atualizações. Ele não limita as consultas GraphQL. Lotes de 100, 250 e 500 IDs não mostraram vantagem consistente no ensaio inicial.
3. **Prototipar estatísticas pré-calculadas.** Se as leituras repetidas de capítulos dominarem o perfil, testar os resumos abaixo. Comparar a melhora na leitura com o custo adicional de escrita, sincronização e reconstrução.
4. **Avaliar cache em memória.** Começar com Caffeine limitado a 32 MiB e comparar com 64 MiB e cache desligado. Medir acertos, descarte, heap e latência. Separar dados por usuário e permissões, invalidar após mutações e evitar manter capítulos inteiros. Usar cache HTTP e disco para capas.
5. **Reduzir o trabalho da primeira tela.** Na WebUI, testar páginas iniciais de 50 obras com título, ID, capa, progresso, não lidos e categorias necessárias. Carregar detalhes sob demanda e virtualizar a lista. Garantir busca, filtros, contagens e ordenação sobre a biblioteca inteira.
6. **Medir o custo dos navegadores.** Observar o KCEF da Full e o Chromium do FlareSolverr separadamente, antes do uso, durante a navegação e após o vencimento das sessões. Conferir processos restantes, memória nativa e impacto de limites do Docker antes de alterar a configuração.
7. **Comparar H2 e PostgreSQL.** Usar o [Compose opcional](../orangepi/compose.postgres.yaml) em uma réplica com os mesmos dados. Medir leituras concorrentes com atualizações, uso total de memória incluindo o banco e custo de manutenção. Manter H2 como referência.
8. **Reavaliar Rust.** Só prototipar um componente separado se o perfil identificar processamento de imagens, miniaturas ou CBZ como gargalo de CPU. Incluir transferência de dados, memória dos dois processos e manutenção ARM64 no comparativo.

## Proposta de resumos da biblioteca

As tabelas abaixo são uma proposta para avaliação. A migração M0069 existente adiciona índices.

| Tabela proposta | Chave | Dados derivados |
| --- | --- | --- |
| `MANGA_STATS` | `manga_id` | Total de capítulos, IDs do último publicado, último obtido e maior número, indicador de duplicados |
| `MANGA_USER_STATS` | `manga_id, user_id` | Totais de não lidos, baixados e favoritos, IDs do último lido e primeiro não lido |

Recalcular somente as obras afetadas por inclusão ou exclusão de capítulos, leitura, favoritos, downloads e sincronização. Preservar os desempates atuais e a regra de que capítulos sem estado do usuário contam como não lidos. Após restauração, reconstruir os resumos a partir dos dados originais. Durante a reconstrução, usar as consultas atuais para resumos ausentes ou desatualizados.

Testar duas contas com progresso diferente na mesma obra, obras vazias, duplicados, datas empatadas e exclusão do capítulo selecionado. Comparar os resultados GraphQL com a implementação atual antes de ativar a leitura dos resumos.

## Metas experimentais e validação

| Indicador | Meta inicial |
| --- | ---: |
| Primeira consulta GraphQL após reinício, banco migrado | < 2 s |
| Mediana aquecida | < 250 ms |
| P95 aquecido | < 500 ms |
| Suwayomi em repouso | < 550 MiB |
| FlareSolverr em repouso após expiração das sessões | < 150 MiB |

Essas metas são hipóteses de trabalho. Para cada mudança, alternar a ordem das imagens em pelo menos três rodadas com os mesmos dados, campos GraphQL e limites de recursos. Medir a primeira consulta separadamente e executar pelo menos 20 consultas aquecidas por rodada. Registrar mediana, p95, CPU, memória e swap. Repetir com downloads e atualização de fontes em andamento.

Antes de atualizar o NAS, confirmar equivalência das respostas, isolamento entre usuários e ausência de regressão consistente na primeira abertura e no p95. Guardar backup do banco e as tags exatas para reversão.
