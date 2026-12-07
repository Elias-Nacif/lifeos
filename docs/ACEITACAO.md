# Critérios de aceitação (seção 24) — onde cada um é atendido

Situação do código: implementado. **Compilação e execução dos testes: pendentes**
(ver docs/RELATORIO-ETAPAS-5-7.md). A coluna "Verificação" indica o teste
automatizado ou o roteiro manual que comprova o critério.

| # | Critério | Onde | Verificação |
|---|---|---|---|
| 1 | Cadastrar e visualizar compromissos | Agenda (5 visões), editor de eventos | `data_integration_test`: evento recorrente no calendário |
| 2 | Todos os módulos compartilham o calendário | `source_type`/`source_id` em `calendar_events` (aula, trabalho, treino, reunião, convite, planejador) | `modules_integration_test`: aulas, expediente, convites, reuniões e treinos aparecem em `entriesBetween` |
| 3 | Recorrências corretas | `RecurrenceRule`, `SeriesExpander`, editar ocorrência/seguintes/série | `calendar_test` (9 casos) + `data_integration_test` (editar/excluir/dividir série) |
| 4 | Organizar disciplinas e avaliações | Faculdade + página da disciplina | `modules_integration_test`: grade e avaliações |
| 5 | Médias calculadas corretamente | `GradeCalculator` (3 fórmulas) | `modules_test` (core) + avaliação → nota necessária |
| 6 | Ponto registra jornadas e intervalos | Trabalho → Ponto | `modules_test` (jornada) + integração (correção e saldo) |
| 7 | Troca de contratos preserva histórico | `WorkRepository.saveContract` | `modules_integration_test`: estágio → efetivação |
| 8 | Oração por grupos e frequência | Igreja → Oração | `modules_test` + integração (distribuição e registro) |
| 9 | EBD como projetos | Igreja → EBD (projetos, responsáveis, reuniões) | integração: reunião no calendário ministerial; roteiro manual |
| 10 | Convites com fluxo de confirmação | Vida pessoal → Convites | `modules_test` (estados e lembretes) + integração (pendente não bloqueia) |
| 11 | Exercícios integrados ao calendário | Exercícios → Rotinas | integração: rotina entra e sai da agenda |
| 12 | Finanças opcional | Configurações → Módulos | integração: contas recorrentes; menu só aparece ativado |
| 13 | Planejador gera propostas coerentes | `Planner`, `Replanner`, Planejador | `planner_test` (12 casos) + integração (tarefas e planos de estudo) |
| 14 | Nada muda sem aprovação | `PlannerService.propose` não grava; aprovação explícita | `data_integration_test`: proposta não altera agenda; rejeitar não altera |
| 15 | Notificações no Windows | `local_notifier` + `ReminderScheduler` + bandeja | integração: lembrete único sem duplicata; roteiro manual com o app minimizado/na bandeja |
| 16 | Relatórios com dados reais | Relatórios (semanal/mensal) | `etapa6_test`: relatório com ponto, treino, igreja e tarefas |
| 17 | Backups restauráveis | Configurações → Backup e restauração | `etapa6_test`: backup íntegro e rotação; roteiro manual de restauração |
| 18 | Funciona offline | Nenhuma chamada de rede no app | Revisão: nenhuma dependência de rede; sincronização desativada |
| 19 | Dados íntegros após reinicializações | SQLite + migrações v1→v2→v3 + verificação de integridade | `data_integration_test` (integridade) + roteiro manual |
| 20 | Preparado para mobile | Núcleo em Dart puro, navegação adaptável, abstrações de notificação e sincronização | Revisão de arquitetura (docs/01) |

## Roteiro manual de validação (Etapa 7)

1. Instale com o `LifeOS-Setup-1.0.0.exe`, marque "Abrir ao iniciar o Windows".
2. **Configurações:** escolha a pasta de backup; confira o banco "íntegro".
3. **Faculdade:** crie o período, uma disciplina com horário e uma prova;
   confira a aula na Agenda e a prova em Tarefas.
4. **Plano de estudos** para a prova → Distribuir sessões → Aprovar → confira
   na Agenda. Marque uma sessão como "Não realizado" → Reorganizar.
5. **Trabalho:** contrato + 4 batidas + uma correção (veja o histórico).
6. **Convite:** crie, confira tracejado na agenda, confirme.
7. **Relatórios:** semanal e mensal; exporte PDF, XLSX e CSV e abra cada um.
8. **Feche a janela** (deve ir para a bandeja) e aguarde um lembrete.
9. **Backup agora** → Restaurar esse backup → reabra o app → confira os dados.
10. Desligue a internet e repita os passos 3–7.
