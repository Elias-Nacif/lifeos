# LifeOS — Etapa 1: Planejamento técnico

Documento vivo. Registra a análise dos requisitos, a arquitetura, o modelo de
dados, os módulos, a navegação e **todas as decisões técnicas** tomadas onde o
prompt mestre deixava margem de interpretação (seção 25: "registre a decisão").

---

## 1. Análise dos requisitos

O sistema tem três núcleos, dos quais todo o resto depende:

1. **Calendário central** — todo módulo (aulas, jornada, igreja, treinos,
   convites, planejador) publica ocorrências no mesmo calendário, com cor fixa
   por área, filtros, recorrência e detecção de conflitos.
2. **Tarefas/projetos compartilhados** — usados por todas as áreas (inclusive
   EBD e faculdade).
3. **Planejador determinístico** — distribui tempo estimado em horários livres,
   explica cada escolha e **nunca altera a agenda sem aprovação**.

Por isso a ordem de construção é: núcleo de domínio → infraestrutura →
calendário/tarefas/planejador → módulos específicos (que reutilizam os três).

Restrições não negociáveis identificadas: offline-first, sem IA, dados locais,
aprovação obrigatória, histórico preservado (contratos, ponto, planejador),
preparação para mobile, idioma pt-BR.

---

## 2. Arquitetura

```
┌───────────────────────────────────────────────────────────────┐
│  Apresentação (Flutter)   lib/features/*  lib/shared/*         │
│  Widgets, telas, diálogos. Sem regra de negócio.               │
├───────────────────────────────────────────────────────────────┤
│  Estado (Riverpod)        lib/state/providers.dart             │
│  Providers de repositórios, streams reativas, filtros.         │
├───────────────────────────────────────────────────────────────┤
│  Dados e serviços         lib/data/*   lib/services/*          │
│  Repositórios (Drift/SQLite), PlannerService, backup,          │
│  notificações (abstração + implementação desktop).             │
├───────────────────────────────────────────────────────────────┤
│  Domínio (Dart puro)      packages/lifeos_core                 │
│  Recorrência, conflitos, disponibilidade, planejador,          │
│  replanejador, notas, frequência, ponto/contratos, oração,     │
│  convites. Sem Flutter, sem banco, 100% testável.              │
└───────────────────────────────────────────────────────────────┘
```

* **Clean Architecture onde traz benefício concreto:** o domínio é um pacote
  Dart separado (`lifeos_core`), sem dependência de Flutter nem de banco.
  Assim, a mesma lógica roda no Windows, Android e iOS, e os testes rodam com
  `dart test` em segundos.
* **Sem camadas cerimoniais:** não há "use cases" de uma linha nem interfaces
  para repositórios que têm uma única implementação. Os repositórios já isolam
  o Drift; abstrações existem apenas onde há (ou haverá) mais de uma
  implementação: **notificações**, **sincronização**, **armazenamento de
  backup**.

### 2.1 Estrutura de pastas

```
lifeos/
├─ packages/lifeos_core/        # domínio puro (reutilizável no mobile)
│  ├─ lib/src/time/             # TimeInterval, LocalTime, utilitários de data
│  ├─ lib/src/calendar/         # recorrência, séries, conflitos, disponibilidade
│  ├─ lib/src/planner/          # planejador e replanejador determinísticos
│  ├─ lib/src/academic/         # notas e frequência
│  ├─ lib/src/work/             # ponto, contratos, saldo de horas
│  ├─ lib/src/church/           # distribuição de oração
│  ├─ lib/src/invites/          # máquina de estados de convites
│  └─ test/                     # testes unitários do domínio
├─ lib/
│  ├─ main.dart                 # inicialização (banco, notificações, lembretes)
│  ├─ app/                      # MaterialApp, tema, rotas
│  ├─ data/                     # Drift: tabelas, migrações, repositórios
│  ├─ services/                 # notificações e agendador de lembretes
│  ├─ state/                    # providers Riverpod
│  ├─ shared/                   # formatação e componentes reutilizáveis
│  └─ features/                 # telas por módulo
│     ├─ shell/  dashboard/  agenda/  tasks/  planner/  settings/
└─ test/                        # testes de integração (banco + módulos)
```

---

## 3. Modelo de dados

### 3.1 Convenções (decisões D3–D6)

| Regra | Motivo |
|---|---|
| IDs `TEXT` UUID v4 | Estáveis entre dispositivos → sincronização futura sem colisão. |
| Enums gravados pelo **nome** | Reordenar um enum não corrompe dados. |
| Exclusão lógica (`deleted_at`) | Preserva histórico e permite propagar exclusões na sincronização. |
| `created_at`/`updated_at` | Resolução de conflitos "última escrita vence" quando não houver regra melhor. |
| Tabela `change_log` | Registro de alterações para sincronização incremental. |
| Regras de recorrência em JSON | O formato evolui sem migração de esquema. |
| `schemaVersion` + passos incrementais | Cada versão sobe um degrau; dados nunca são recriados. |

### 3.2 Tabelas implementadas (schema v1)

| Tabela | Conteúdo |
|---|---|
| `app_settings` | Pares chave/valor JSON (tema, disponibilidade, descanso, planejador, backup, módulos). |
| `calendar_events` | Série ou evento único: título, área, local, participantes, início/fim, dia inteiro, recorrência, lembretes, status, **origem** (`source_type`/`source_id`). |
| `event_exceptions` | Exceções por ocorrência (cancelada ou movida), chave única (evento, início original). |
| `projects` | Projetos com área, datas, responsáveis, observações. |
| `tasks` | Tarefas e subtarefas (`parent_id`), prioridade, prazo, início, estimado/realizado, dificuldade, status, anexos (caminhos), recorrência. |
| `planner_blocks` | Blocos aprovados do planejador, estado (planejado/concluído/perdido/fixado), justificativas. |
| `planner_runs` | Histórico de cada proposta (aprovada/rejeitada) com justificativa, registro do algoritmo e ações aplicadas. |
| `sent_notifications` | Chaves de notificações já enviadas (garante zero duplicatas). |
| `change_log` | Alterações pendentes de sincronização. |

### 3.3 Tabelas da Etapa 4 (schema v2, migração incremental v1 → v2)

| Módulo | Tabelas |
|---|---|
| Faculdade | `courses`, `terms`, `disciplines` (fórmula de média por disciplina), `class_slots` (geram eventos `source_type='aula'`), `assessments`, `attendance_records`, `study_plans`, `study_sessions` |
| Trabalho | `work_contracts` (vigência; nunca editados retroativamente), `punches` + `punch_revisions` (correção manual com histórico), `work_exceptions` |
| Igreja | `prayer_groups`, `prayer_subjects`, `prayer_requests`, `prayer_log`; EBD reutiliza `projects`/`tasks` + `meetings`, `meeting_notes`, `people` |
| Convites | `invites` (estado, data recebida, lembretes enviados); confirmação cria `calendar_events` com `source_type='convite'` |
| Exercícios | `workout_routines`, `workout_logs` |
| Finanças (opcional) | `fin_accounts`, `fin_categories`, `fin_transactions`, `fin_recurring`, `fin_goals` |

A lógica de domínio de todos esses módulos **já está implementada e testada**
no `lifeos_core` (notas, frequência, ponto/contratos, oração, convites); a
Etapa 4 adiciona tabelas, repositórios e telas.

---

## 4. Integração com o calendário central

Todo item agendável é um `calendar_events` com `source_type` indicando a
origem (`manual`, `planejador`, `aula`, `trabalho`, `convite`, `treino`,
`devocional`…). O calendário expande séries + exceções no domínio
(`SeriesExpander`) e entrega `CalendarEntry` para todas as telas. Consequência:
filtros, cores, conflitos, notificações e a disponibilidade do planejador
funcionam automaticamente para qualquer módulo novo.

* Apenas status **confirmado/realizado** ocupam tempo (`EventStatus.blocksTime`).
* Status **a confirmar** (ex.: convite pendente) gera **alerta** de conflito
  mas não bloqueia a agenda (seção 11.2 do prompt).

---

## 5. Planejador determinístico (seção 14)

Implementado em `packages/lifeos_core/lib/src/planner/`.

**Entrada:** itens (tempo restante, prazo, prioridade, dificuldade, peso),
compromissos ocupados, disponibilidade semanal, períodos de descanso,
preferências (margem entre compromissos, limite diário, sessão mín./máx.,
folga antes do prazo).

**Pontuação de prioridade (0–100)**

| Componente | Peso |
|---|---|
| Carga relativa = restante ÷ livre até o prazo (limitada a 1,5) | 40 |
| Prioridade (baixa → urgente) | 20 |
| Peso da avaliação (0–1) | 15 |
| Dificuldade (1–5) | 10 |
| Proximidade do prazo = 1 ÷ (1 + dias) | 15 |

Desempate: prazo, depois id → **resultado reproduzível**.

**Custo de cada horário candidato** (menor vence; empate → mais cedo):
carga do dia × 100, dias a partir de hoje × 3, redução de sessão × 40,
sessões do mesmo item no dia × 30, +15 se for o dia do prazo.

**Reorganização mínima (`Replanner`)**: mantém blocos concluídos, fixados,
passados e futuros ainda válidos; libera os que conflitam com compromissos
fixos ou ficaram após o prazo; replaneja **só o déficit**; pareia blocos
liberados com novos → "movidos". Saída: inalterados, movidos (de → para),
novos, removidos, sem espaço, justificativa e registro do algoritmo.

**Aprovação obrigatória**: `PlannerService.propose()` não grava nada.
A tela mostra a proposta; o usuário pode desmarcar itens ou ajustar horários
manualmente (com nova checagem de conflitos) e então **Aprovar** ou
**Rejeitar**. Ambas as decisões ficam em `planner_runs`.

---

## 6. Navegação

Navegação principal responsiva (menu lateral expandido ≥ 1100 px, compacto
entre 700 e 1100 px, barra inferior < 700 px — já pronta para mobile).

Entrega atual: **Visão geral · Agenda · Tarefas · Planejador · Configurações**.
Entram conforme forem concluídos de ponta a ponta: Faculdade, Trabalho, Igreja,
Vida pessoal, Exercícios, Finanças (opcional), Relatórios.

> Decisão D12: módulos só aparecem no menu quando têm interface, lógica,
> persistência e integração com o calendário (seção 23: "não crie botões sem
> comportamento"). Não há telas de "em breve".

---

## 7. Registro de decisões técnicas

| # | Decisão | Alternativa descartada / motivo |
|---|---|---|
| D1 | Domínio em pacote Dart puro `lifeos_core`. | Lógica dentro de widgets: impediria reuso no mobile e testes rápidos. |
| D2 | Riverpod 2 sem geração de código. | Riverpod com `riverpod_generator`: mais uma etapa de build sem ganho aqui. |
| D3 | UUID v4 como chave primária. | Inteiros autoincrementais colidem entre dispositivos. |
| D4 | Enums persistidos pelo nome. | Índice muda se o enum for reordenado. |
| D5 | Exclusão lógica + `change_log`. | Exclusão física impede sincronizar exclusões. |
| D6 | Recorrência em JSON (subconjunto RFC 5545). | String RRULE: exigiria parser; JSON é explícito e versionável. |
| D7 | Mensal no dia 31 pula meses sem o dia; anual em 29/02 só em bissextos. | Comportamento padrão da RFC 5545 e do Google Calendar. |
| D8 | "Atrasada" é status **derivado** (prazo vencido + não concluída), nunca gravado. | Gravar exigiria um processo de atualização e geraria inconsistência. |
| D9 | "Editar esta e as seguintes" divide a série: a original termina na véspera, nova série começa na ocorrência; com `count`, a nova recebe apenas as repetições restantes. Exceções posteriores ao ponto de divisão são descartadas. | — |
| D10 | Edição de **uma** ocorrência altera horário e título; demais campos (área, local) são da série. | Cópia completa por exceção: complexidade alta para ganho baixo. |
| D11 | Conflitos **alertam** e permitem salvar ("Salvar mesmo assim"). | Bloquear: o prompt pede para não impedir compromissos excepcionais. |
| D12 | Menu mostra só módulos completos. | Placeholders violariam a seção 23. |
| D13 | Notificações: abstração `NotificationService`; no desktop, `local_notifier` (notificações nativas do Windows). Disparo por agendador interno que roda com o app aberto/minimizado, com chave determinística por lembrete. | Agendamento no SO: não suportado de forma confiável por plugins Flutter no Windows. |
| D14 | Lembretes vencidos há mais de 10 min (ex.: app fechado) não são disparados atrasados. | Disparar em lote ao abrir: gera enxurrada de avisos irrelevantes. |
| D15 | Backup via `VACUUM INTO` (cópia consistente com o banco aberto) após `PRAGMA integrity_check`. | Copiar o arquivo: pode capturar o banco no meio de uma escrita. |
| D16 | Tarefa sem prazo é planejada com horizonte padrão de 14 dias (e isso é dito na justificativa). | Recusar: tarefas sem prazo nunca seriam planejadas. |
| D17 | Sistema de notas configurável por disciplina: média ponderada, aritmética ou soma de pontos (padrão UFMG: 100 pontos, aprovação 60, frequência 75%). | Fórmula única: proibido pelo prompt (8.4). |
| D18 | Falta justificada conta como falta por padrão, configurável. | — |
| D19 | Contrato vigente = o de início mais recente que cobre a data; registros de ponto nunca são recalculados por troca de contrato. | — |
| D20 | Distribuição de oração: dias fixos primeiro; demais com dias igualmente espaçados e menor carga; determinística. | Aleatória: não reproduzível. |
| D21 | Convite: 1º lembrete no dia seguinte ao recebimento às 09:00, repete a cada 1 dia, máx. 5, nunca depois do evento (tudo configurável). | — |
| D22 | Datas/horas em horário local de parede; Brasil sem horário de verão desde 2019, mas toda soma de dias usa calendário (`DateTime(y, m, d + n)`), seguro mesmo com DST. | UTC em tudo: complica recorrências "toda segunda às 8h". |
| D23 | Faixa mínima: Flutter 3.35 (Dart 3.9). | Versões anteriores não têm `DropdownButtonFormField.initialValue` e `CardThemeData`. |
| D24 | Itens de módulo viram séries no calendário central via `source_type`/`source_id` (`aula`, `trabalho`, `treino`, `reuniao`, `convite`). Editar o item no módulo reescreve a série; exceções de ocorrência continuam valendo. | Tabelas de calendário por módulo: quebraria filtros, conflitos e planejador. |
| D25 | Avaliação com data cria/atualiza uma tarefa vinculada (aparece em Tarefas, prazos da Agenda e Planejador). Nota lançada conclui a tarefa. | Duplicar o planejamento acadêmico fora do planejador. |
| D26 | Contrato: previsto por dia = carga semanal ÷ dias de trabalho; um único horário previsto (entrada/saída) por contrato para bloquear a agenda. | Horário por dia da semana: mais complexo; fica para uma versão futura se necessário. |
| D27 | Correções de ponto nunca sobrescrevem sem rastro: cada correção, inclusão ou exclusão gera um registro em `punch_revisions` com valor antigo, novo, data e motivo obrigatório. | — |
| D28 | Exceções que zeram o previsto (férias, feriado, folga, atestado) cancelam a ocorrência do expediente na agenda. | — |
| D29 | Convite aberto = evento "a confirmar" (não bloqueia o planejador, gera alerta de conflito); confirmado = compromisso; recusado/cancelado = evento cancelado. Lembretes de convite são disparados mesmo se o app estava fechado no horário (uma vez por lembrete). | — |
| D30 | Lembretes de ponto no horário previsto de entrada (se não houver batida) e de saída (se o expediente estiver aberto); lista de oração às 07:00. | — |
| D31 | Valores financeiros em centavos (inteiros) para evitar erro de arredondamento. | `double` em reais. |
| D32 | Instalador com Inno Setup (por usuário, sem exigir administrador), atalho opcional na inicialização do Windows para os lembretes funcionarem. Dados em %APPDATA% preservados na desinstalação. | MSIX: exige certificado de assinatura. |
| D33 | Plano de estudos é um item próprio do planejador (`item_type = estudo`), com dias permitidos (disponibilidade semanal do plano). Horas estudadas = sessões registradas; bloco realizado gera sessão automaticamente. | Converter planos em tarefas: perderia peso da avaliação e horas estudadas. |
| D34 | Prioridade acadêmica (14.4) mapeada na pontuação existente: proximidade (prazo), peso da avaliação (fração da nota final), dificuldade, quantidade de conteúdo/horas necessárias (carga restante) e tempo já estudado (abatido do restante). | Fórmula separada: duplicaria o motor. |
| D35 | Sessão de estudo não realizada → aviso com botão "Reorganizar"; a reorganização considera todos os itens com blocos (tarefas e planos). | Reorganizar sozinho: violaria a aprovação obrigatória. |
| D36 | Restauração de backup é agendada e aplicada na próxima abertura, antes de abrir o banco; o banco atual é guardado ao lado. Backups são verificados abrindo uma cópia temporária (testa também a migração). | Restaurar com o banco aberto: risco de corromper. |
| D37 | Backup automático diário com rotação (padrão: 10). | — |
| D38 | Sincronização: só o contrato (`SyncTarget`, `ConflictPolicy`) e a exportação JSON completa; nenhum provedor ativo (exige consentimento). Conflitos: mais recente vence, desempate determinístico por dispositivo. | Escolher um provedor agora: criaria dependência obrigatória. |
| D39 | Fechar a janela mantém o app na bandeja (configurável); "Sair" na bandeja encerra. | — |
| D40 | PDF com fonte DejaVu Sans embutida (acentos e símbolos); CSV com ";" e BOM UTF-8 para abrir direto no Excel em português. | — |
| D41 | Versão de celular = o mesmo código Flutter (Android primeiro). Mesmo tema, cores e telas; só o layout se adapta abaixo de 700 px de largura. | iOS exige Mac para compilar; o código já é compatível. |
| D42 | Navegação no celular: barra inferior com Visão geral, Agenda, Tarefas, Planejador e "Mais" (menu lateral com todas as áreas). Botão voltar do Android leva à Visão geral. | — |
| D43 | Lembretes no celular são agendados no sistema (flutter_local_notifications, alarme exato quando permitido) para os próximos 7 dias e recalculados ao abrir o app, ao mudar dados e a cada 15 min. Mesmas chaves do desktop; ids estáveis → sem duplicatas. | Itens além de 7 dias entram quando o app é aberto de novo. |
| D44 | No celular não há "Salvar como": relatórios, JSON e backups são compartilhados (Drive, e-mail, WhatsApp, Arquivos). Backups ficam numa pasta do app; anexos são copiados para a pasta do app. | — |
| D45 | Dados do computador e do celular são independentes (offline-first, sem nuvem). Para levar os dados: backup no PC → enviar o arquivo ao celular → "Restaurar de um arquivo…". | Edições feitas nos dois aparelhos não se juntam (a sincronização segue preparada, não ativa). |
| D46 | APK assinado com chave própria guardada nos segredos do repositório: atualizações instalam por cima sem apagar os dados. | — |

---

## 8. Dependências

| Pacote | Uso | Observação |
|---|---|---|
| flutter_riverpod | Estado | estável, desktop/mobile |
| go_router | Navegação | oficial (flutter.dev) |
| drift, drift_flutter, drift_dev | SQLite + migrações + streams | inclui SQLite nativo no build do Windows |
| path_provider, path | Pastas do sistema | oficial |
| intl, flutter_localizations | pt-BR | oficial |
| uuid | IDs estáveis | — |
| file_selector | Escolher pasta de backup / anexos | oficial |
| url_launcher | Abrir anexos e pastas | oficial |
| local_notifier | Notificações nativas do Windows | só desktop; mobile terá outra implementação da abstração |
| fl_chart | Gráficos | entra na Etapa 6 (relatórios) |

Nenhuma dependência de IA, telemetria ou serviço externo.

---

## 9. Plano de etapas

| Etapa | Conteúdo | Situação |
|---|---|---|
| 1 | Planejamento técnico (este documento) | ✅ |
| 2 | Infraestrutura: projeto, SQLite/Drift, migrações, Riverpod, rotas, tema, componentes | ✅ |
| 3 | Dashboard, calendário (5 visões, filtros, recorrência, conflitos), tarefas/projetos, planejador com aprovação, notificações, configurações, backup manual | ✅ |
| 4 | Faculdade, Trabalho, Igreja/oração/EBD, Convites, Exercícios, Finanças | ✅ (schema v2) |
| 5 | Planejamento acadêmico (planos de estudo → planejador → reorganização) | ✅ (schema v3) |
| 6 | Relatórios, gráficos, exportação PDF/CSV/XLSX, backup automático, restauração, preparação para sincronização | ✅ |
| 7 | Validação final, bandeja do sistema, instalador | ✅ (compilação pendente — ver RELATORIO-ETAPAS-5-7.md) |
| 8 | Versão de celular (Android): layout adaptado, notificações agendadas, compartilhamento | ✅ (ver docs/CELULAR.md) |
