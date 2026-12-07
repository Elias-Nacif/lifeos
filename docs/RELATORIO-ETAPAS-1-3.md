# Relatório — Etapas 1, 2 e 3

## O que foi implementado

**Etapa 1 — Planejamento técnico.** `docs/01-PLANEJAMENTO-TECNICO.md`:
arquitetura em camadas com domínio em pacote Dart puro, modelo de dados
(atual e planejado), integração com o calendário central, algoritmo do
planejador, navegação e 23 decisões técnicas registradas.

**Etapa 2 — Infraestrutura.** Projeto Flutter, SQLite via Drift com
migrações incrementais, Riverpod, GoRouter com navegação responsiva, tema
claro/escuro/sistema, cores fixas por área, componentes reutilizáveis,
localização pt-BR, registro de alterações para sincronização futura.

**Etapa 3 — Estrutura principal.**
* Visão geral com painéis independentes e ações rápidas.
* Agenda: 5 visões, filtros múltiplos, criação por clique, recorrência
  (diária, semanal com dias, quinzenal, mensal, anual, personalizada; término
  por data ou quantidade), edição/exclusão por ocorrência, "esta e as
  seguintes" ou série, alerta de conflitos com opção de salvar mesmo assim.
* Tarefas e projetos completos (seção 7 do prompt), inclusive anexos e
  recorrência.
* Planejador determinístico + reorganização + tela de aprovação com
  justificativas, ajuste manual, conflitos, itens sem espaço e histórico.
* Notificações nativas do Windows (eventos e prazos de tarefas) sem duplicatas.
* Configurações: tema, semana, notificações, disponibilidade, descanso,
  preferências do planejador, módulo Finanças, backup manual.

**Adiantado da Etapa 4/5 (domínio):** cálculo de notas (média ponderada,
aritmética, soma de pontos; nota necessária; projeção; aprovação garantida ou
impossível), frequência (limite de faltas, justificadas configuráveis), ponto
(jornada, intervalo, próxima batida, expediente aberto), contratos com vigência
e exceções (férias, feriado, atestado…), saldo/horas extras/médias de entrada e
saída, distribuição semanal de oração, máquina de estados de convites com
lembretes.

## Arquivos criados

```
pubspec.yaml, analysis_options.yaml, .gitignore, README.md
docs/01-PLANEJAMENTO-TECNICO.md, INSTALACAO.md, MANUAL-DE-USO.md, RELATORIO-ETAPAS-1-3.md

packages/lifeos_core/
  pubspec.yaml, analysis_options.yaml, lib/lifeos_core.dart
  lib/src/time/time_interval.dart, date_utils.dart
  lib/src/model/enums.dart
  lib/src/calendar/recurrence.dart, series.dart, conflicts.dart,
                   availability.dart, notification_key.dart
  lib/src/planner/planner_models.dart, planner.dart, replanner.dart
  lib/src/academic/grading.dart, attendance.dart
  lib/src/work/time_clock.dart
  lib/src/church/prayer.dart
  lib/src/invites/invite.dart
  test/calendar_test.dart, planner_test.dart, modules_test.dart

lib/main.dart
lib/app/app.dart, router.dart, theme.dart
lib/data/database.dart, settings_repository.dart, event_repository.dart,
         task_repository.dart, planner_service.dart, backup_service.dart
lib/services/notification_service.dart, reminder_scheduler.dart
lib/state/providers.dart
lib/shared/format.dart, widgets.dart
lib/features/shell/app_shell.dart
lib/features/dashboard/dashboard_page.dart
lib/features/agenda/agenda_page.dart, time_grid.dart, event_editor.dart
lib/features/tasks/tasks_page.dart, task_editor.dart
lib/features/planner/planner_page.dart
lib/features/settings/settings_page.dart
test/data_integration_test.dart, widget_test.dart
```

## Testes

| Arquivo | Cobertura |
|---|---|
| `packages/lifeos_core/test/calendar_test.dart` | recorrências (diária, semanal com dias, quinzenal, mensal dia 31, anual 29/02, término por data/quantidade, divisão de série, JSON), exceções de ocorrência, conflitos, horários livres, status atrasada |
| `packages/lifeos_core/test/planner_test.dart` | equilíbrio entre dias, reprodutibilidade, margens, ausência de sobreposição, limite diário, itens sem espaço, prioridade, peso/dificuldade, descanso, reorganização (sessão perdida e novo compromisso fixo) |
| `packages/lifeos_core/test/modules_test.dart` | médias (3 fórmulas), nota necessária, aprovação impossível, frequência, ponto, troca de contratos, saldo com feriado, oração, convites |
| `test/data_integration_test.dart` | integridade e versão do banco, recorrência no calendário central, editar/excluir ocorrência, dividir série, conflitos, tarefa recorrente, planejador (aprovar/rejeitar/realizado), configurações, lembretes sem duplicatas |
| `test/widget_test.dart` | formatação pt-BR, cores das áreas, renderização nos dois temas |

**Resultado: os testes ainda não foram executados.** O ambiente onde o código
foi escrito não tinha o Flutter/Dart disponível (o download do SDK foi
bloqueado). Os valores esperados nos testes foram calculados à mão a partir
dos algoritmos. A primeira execução deve ser feita no seu computador
(`docs/INSTALACAO.md`, Parte 4); se `flutter analyze` ou algum teste acusar
erro, envie a saída para correção.

## Limitações registradas

1. **Código ainda não compilado** (ver acima). Pequenos ajustes de API de
   pacotes podem ser necessários na primeira compilação.
2. **Notificações** disparam com o app aberto ou minimizado. Fechar a janela
   encerra o app; a opção de manter na bandeja do sistema (system tray) e
   iniciar com o Windows entra na próxima etapa (`tray_manager` +
   `window_manager`).
3. **Restauração de backup** ainda é manual (passo a passo em INSTALACAO.md);
   backup automático, rotação e restauração pela interface: Etapa 6.
4. Editar **uma** ocorrência altera horário e título; área/local são da série
   (decisão D10).
5. Idioma, formato de data e hora estão fixos em pt-BR/24 h nesta versão; o
   fuso é o do sistema.

## O que falta implementar

* **Etapa 4:** telas e persistência de Faculdade (cursos, semestres,
  disciplinas, grade → calendário, avaliações, notas, frequência), Trabalho
  (botões de ponto, contratos, exceções, estatísticas), Igreja (oração,
  devocionais, EBD), Convites, Exercícios, Finanças opcional; painéis do
  dashboard ligados a esses módulos (horas trabalhadas/estudadas, oração do
  dia, convites pendentes, exercícios).
* **Etapa 5:** planejamento acadêmico (sessões de estudo com peso, dificuldade
  e horas já estudadas → planejador; reorganização ao perder sessão).
* **Etapa 6:** relatórios semanal/mensal com gráficos (fl_chart), exportação
  PDF/CSV/XLSX, backup automático, histórico e restauração, camada de
  sincronização opcional.
* **Etapa 7:** validação completa, bandeja do sistema, instalador.
