# Relatório — Etapas 5, 6 e 7 (versão 1.0.0)

## Etapa 5 — Planejamento acadêmico

* **Planos de estudo** (Faculdade → Plano de estudos): disciplina, avaliação
  vinculada (opcional — preenche prazo, dificuldade e calcula o peso da
  avaliação na nota final), conteúdo, horas necessárias, prazo, prioridade,
  dificuldade, disponibilidade semanal (dias permitidos) e sessão mín./máx.
* O **Planejador** recebe planos e tarefas juntos. Prioridade acadêmica
  (seção 14.4): proximidade da avaliação, peso, dificuldade, quantidade de
  conteúdo/horas restantes e tempo já estudado.
* Cada sessão aprovada vira um bloco no calendário; **"Realizado"** registra a
  sessão de estudo do plano (as horas estudadas sobem sozinhas);
  **"Não realizado"** oferece **Reorganizar**, que recalcula a semana
  mantendo o que vale e repondo só o que faltou (seção 8.8).
* Planejado × estudado por disciplina usa os blocos dos planos e das
  avaliações.
* Núcleo: `PlanningItem.allowedWeekdays` + teste.

## Etapa 6 — Relatórios, backup e sincronização

* **Relatórios** (novo item no menu): semanal e mensal, com histórico
  (navegação por períodos anteriores) — horas trabalhadas, estudadas, de
  exercícios, atividades da igreja, eventos, tarefas concluídas/pendentes/
  atrasadas, tempo planejado × realizado; gráficos de pizza (distribuição do
  tempo), barras (horas por categoria; comparação entre semanas), linhas
  (planejado × realizado por semana); cumprimento de metas (treinos,
  jornada, blocos, devocionais, orações) e progresso dos projetos.
* **Exportação**: PDF (fonte embutida com acentos), XLSX e CSV (abre direto no
  Excel em português).
* **Backup**: manual, automático diário com rotação, histórico, verificação de
  integridade de qualquer backup, restauração (agendada e aplicada com
  segurança na próxima abertura; o banco anterior é guardado).
* **Sincronização**: contrato desacoplado (`SyncTarget`), regra explícita de
  conflitos (`ConflictPolicy`), contador de alterações pendentes e
  exportação completa em JSON. Nenhum provedor ativo (exige consentimento).

## Etapa 7 — Validação final

* **Bandeja do sistema**: fechar a janela mantém o LifeOS rodando (lembretes
  ativos); menu "Abrir" / "Sair"; configurável.
* Mensagem de inicialização (ex.: resultado de restauração).
* Instalador 1.0.0 (Inno Setup) e workflow do GitHub atualizados.
* `docs/ACEITACAO.md`: os 20 critérios da seção 24 mapeados para telas e
  testes, mais um roteiro manual de validação.
* Revisões nesta etapa: saldo semanal do painel conta só até hoje;
  migração v1→v2→v3 tolerante (não duplica coluna); verificação de backup
  recusa arquivos que não são do LifeOS ou de versão mais nova.

## Arquivos

**Novos:** `lib/data/report_service.dart`, `lib/services/report_exporter.dart`,
`lib/services/desktop_shell.dart`, `lib/services/sync/sync.dart`,
`lib/features/reports/reports_page.dart`, `test/etapa6_test.dart`,
`assets/fonts/DejaVuSans*.ttf` (+ licença), `docs/ACEITACAO.md`, este relatório.

**Alterados:** núcleo (`planner_models.dart`, `planner.dart`,
`replanner.dart`, `planner_test.dart`); `database.dart` (schema v3),
`module_tables.dart`, `academic_repository.dart`, `planner_service.dart`,
`backup_service.dart` (reescrito), `settings_repository.dart`; telas da
Faculdade, Planejador, Configurações, painel; `main.dart`, `app.dart`,
`router.dart`; `pubspec.yaml` (1.0.0: fl_chart, pdf, excel, window_manager,
tray_manager); instalador e documentação.

## Testes

Novos: plano de estudos de ponta a ponta (dias permitidos, sessões na
agenda, horas estudadas, reorganização após sessão perdida); relatório com
dados reais; exportação CSV/XLSX/PDF; backup íntegro, recusa de arquivo
inválido e rotação; regra de conflito da sincronização; dias permitidos no
planejador.

**Resultado: ainda não executados** — continua não havendo Flutter neste
ambiente. Ao todo, o projeto tem 7 arquivos de teste cobrindo o núcleo,
o banco, todos os módulos, o planejador, relatórios e backup.

## Limitações

1. **Nenhuma linha foi compilada ainda.** Com cerca de 16 mil linhas escritas sem
   compilador, a primeira compilação certamente vai apontar erros pequenos
   (nomes de API de pacotes, tipos). O caminho mais rápido é o GitHub
   Actions: ele mostra todos os erros de uma vez e eu corrijo numa rodada.
2. Sem assinatura digital do instalador (aviso do Windows na 1ª execução).
3. Sincronização em nuvem: só a estrutura (sem provedor), como pede o
   documento ("preparar suporte futuro").
4. Idioma pt-BR, datas dd/mm/aaaa e 24 h fixos (o documento pede pt-BR como
   inicial); fuso do sistema.
5. Contrato com um horário previsto único (D26).

## Próximo passo

Compilar. Com o GitHub conectado ao Claude, eu crio o repositório privado,
acompanho a compilação no Windows do GitHub, corrijo o que aparecer e te
entrego o `LifeOS-Setup-1.0.0.exe` testado.
