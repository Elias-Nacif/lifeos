# Relatório — Etapa 4 (módulos específicos) e instalador

## O que foi implementado

Cada módulo tem **interface, lógica, persistência e integração com o
calendário central** (seção 23 do documento).

| Módulo | Destaques |
|---|---|
| Faculdade | Períodos; disciplinas com página própria; grade → série semanal no calendário até o fim do período; avaliações (7 tipos) → tarefa vinculada (Tarefas, Agenda, Planejador); notas com fórmula por disciplina (soma de pontos, ponderada, aritmética), nota necessária, projeção, aprovação garantida/impossível; frequência (presença/falta/justificada, limite de faltas); estudos com cronômetro e planejado × estudado. |
| Trabalho | Contratos com vigência (novo contrato encerra o anterior, histórico preservado); expediente previsto no calendário; ponto em 4 botões com próxima batida destacada; correção, inclusão e exclusão com histórico e motivo obrigatório; exceções (férias, feriados… cancelam o expediente na agenda); estatísticas por semana/mês/contrato (previsto, realizado, saldo, extras, faltantes, médias). |
| Igreja | Lista de oração (categorias, grupos, pedidos, frequência ou dias fixos) com distribuição semanal determinística e registro diário; devocionais agendados por modelo e acompanhados; EBD: projetos e tarefas com responsável, reuniões com decisões (na agenda), professores/colaboradores/turmas. |
| Vida pessoal | Eventos pessoais; modo Convite (recebido → pendente → confirmado/recusado/cancelado) com lembretes diários e alerta de conflito. |
| Exercícios | Rotinas semanais na agenda; histórico; estatísticas (planejados × realizados, tempo, meta semanal, evolução de 6 meses). |
| Finanças (opcional) | Receitas/despesas, categorias, contas recorrentes, vencimentos, pago/pendente, metas de economia, relatório mensal e comparação com o mês anterior. |
| Painel | Ponto e horas (hoje/semana) com botão de batida; oração do dia; convites pendentes; horas estudadas; exercícios do dia; ações rápidas (ponto, estudo, convite, oração, exercício). |
| Notificações | Convites (diários até decidir), lembretes de ponto (entrada/saída), oração do dia (07:00), contas a vencer — todos sem duplicatas. |
| Banco | Schema v2 com migração incremental v1 → v2 (21 tabelas novas + coluna "responsável" em tarefas). Dados da v0.3 são preservados. |
| Instalador | Inno Setup (`installer/lifeos.iss`), script local `scripts/gerar-instalador.bat` e workflow do GitHub Actions que compila, testa e gera o `.exe`. |

## Arquivos

**Novos:** `lib/data/module_tables.dart`, `academic_repository.dart`,
`work_repository.dart`, `church_repository.dart`, `invite_repository.dart`,
`fitness_repository.dart`, `finance_repository.dart`;
`lib/shared/form_dialog.dart`; `lib/features/academic/` (página, disciplina,
diálogos), `work/`, `church/`, `personal/`, `fitness/`, `finance/`;
`test/modules_integration_test.dart`; `installer/lifeos.iss`;
`scripts/gerar-instalador.bat`; `.github/workflows/windows.yml`;
`assets/app_icon.ico`; `docs/RELATORIO-ETAPA-4.md`.

**Alterados:** `lib/data/database.dart` (schema v2), `event_repository.dart`
(integração por origem e cancelamento de ocorrência), `task_repository.dart`
e `task_editor.dart` (responsável), `lib/services/reminder_scheduler.dart`,
`lib/state/providers.dart`, `lib/app/router.dart`,
`lib/features/shell/app_shell.dart` (menu completo e rolável),
`lib/features/dashboard/dashboard_page.dart`,
`lib/features/agenda/event_editor.dart` (modelos), configurações, docs.

## Testes

`test/modules_integration_test.dart` (novo): aulas da grade no calendário
dentro do período; avaliação → tarefa + cálculo de nota necessária;
frequência; ponto com correção auditada e saldo; troca de contrato preserva
histórico e ajusta o expediente na agenda; feriado cancela o expediente;
convite pendente não bloqueia e confirmado bloqueia, transição inválida
recusada; distribuição de oração e registro idempotente; reunião no
calendário ministerial; rotina de treino entra e sai da agenda; contas
recorrentes geradas uma única vez por mês (dia 31 → fim de fevereiro);
formatação de valores em reais.

**Resultado: ainda não executados.** Este ambiente não tem Flutter. A
execução acontece automaticamente no GitHub Actions (se o repositório for
criado) ou com `flutter test` no seu computador.

## Limitações registradas

1. **Código não compilado nesta etapa** (mesmo motivo). É provável que a
   primeira compilação aponte alguns erros pequenos; o GitHub Actions mostra
   todos de uma vez e eles podem ser corrigidos numa rodada.
2. Notificações só com o app aberto (inclusive minimizado). O instalador
   oferece abrir o LifeOS com o Windows. Ícone na bandeja: próxima etapa.
3. Contrato com um único horário previsto para todos os dias (D26).
4. O instalador não tem assinatura digital (o Windows mostra um aviso na
   primeira execução). Assinar exige um certificado pago.
5. Relatórios com gráficos e exportação (PDF/CSV/XLSX), backup automático e
   restauração pela interface: Etapa 6. Planejamento acadêmico com peso e
   reorganização automática de sessões de estudo: Etapa 5 (hoje as avaliações
   já entram no planejador como tarefas).

## O que falta

* **Etapa 5:** sessões de estudo planejadas pelo motor considerando peso da
  avaliação, dificuldade e horas já estudadas; reorganização ao perder uma
  sessão de estudo.
* **Etapa 6:** relatórios semanal/mensal com gráficos, exportação, backup
  automático, histórico e restauração, sincronização opcional.
* **Etapa 7:** validação final, bandeja do sistema, assinatura do instalador.
