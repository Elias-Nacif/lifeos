# Manual de uso — LifeOS (versão 0.3, Etapas 1–3)

## Visão geral
A tela inicial é o seu centro de controle do dia:
* **Próximos compromissos** e **Agenda de hoje** (clique para editar);
* **Horários disponíveis hoje** — calculados a partir da sua disponibilidade
  (Configurações) menos o que já está ocupado;
* **Atividades atrasadas** e **Tarefas prioritárias** (marque a caixa para
  concluir);
* **Progresso da semana** — tarefas concluídas, blocos planejados realizados;
* **Conflitos de hoje**, quando houver.
* Ações rápidas: **Criar evento**, **Criar tarefa**, **Planejar semana**.

## Agenda
* Visões: **Dia**, **Semana**, **Mês**, **Cronológica** (30 dias em lista) e
  **Linha do tempo** (compromissos intercalados com os horários livres).
* Clique num horário vazio (Dia/Semana) para criar um compromisso ali.
* Filtros por área (seleção múltipla), prazos de tarefas e cancelados.
* **Recorrência:** diária, semanal (escolha os dias), quinzenal, mensal, anual
  ou personalizada (a cada N dias/semanas/meses/anos), terminando nunca, numa
  data ou após N vezes.
* Ao editar ou excluir um evento recorrente, escolha: **somente esta
  ocorrência**, **esta e as seguintes** ou **toda a série**.
* **Conflitos:** antes de salvar, o LifeOS avisa sobre sobreposições; você pode
  voltar ou **salvar mesmo assim** (para exceções).
* Status **A confirmar** aparece com contorno e não bloqueia a agenda do
  planejador.

## Tarefas e projetos
* Campos: nome, área, categoria, prioridade, status, prazo (com hora), início,
  tempo estimado e realizado, dificuldade, projeto, recorrência, descrição,
  observações e anexos (arquivos do computador, abertos com um clique).
* **Atrasada** é automática quando o prazo passa sem conclusão.
* Subtarefas: expanda a tarefa → **Adicionar subtarefa**.
* Tarefa recorrente: ao concluir, a próxima é criada com o novo prazo.
* **Projetos** (aba): agrupam tarefas e mostram o progresso.
* O ícone de calendário na tarefa leva ao planejador já com ela selecionada
  (exige tempo estimado).

## Planejador
1. Marque as tarefas e clique **Gerar proposta**.
2. Revise: **novos blocos**, **movidos (de → para)**, **removidos**,
   **inalterados**, **conflitos**, **sem espaço** e a **justificativa**.
   Expanda um bloco para ver **por que** ele foi colocado ali.
3. Ajuste se quiser: desmarque itens ou use o ícone de calendário para mudar o
   horário (os conflitos são recalculados na hora).
4. **Aprovar e aplicar** grava na agenda; **Rejeitar** não altera nada. As duas
   decisões ficam no **Histórico de decisões**.
5. Depois que um bloco passa, informe **Realizado** (o tempo é somado à tarefa)
   ou **Não realizado** (o horário é liberado).
6. **Reorganizar blocos existentes** recalcula a semana mantendo o que ainda
   é válido e redistribuindo só o que falta.

## Configurações
* Tema (sistema/claro/escuro) e primeiro dia da semana.
* Notificações do Windows (com botão de teste) e lembrete padrão.
* **Disponibilidade semanal**: janelas por dia em que o planejador pode
  agendar. **Descanso protegido**: janelas que ele nunca usa.
* Preferências do planejador: intervalo entre compromissos, limite diário,
  sessão mínima/máxima, folga antes do prazo.
* Módulo Finanças (opcional).
* Backup: escolha a pasta, **Fazer backup agora** (verifica a integridade
  antes) e veja onde o banco está.

## Notificações
Disparam enquanto o LifeOS estiver aberto (pode ficar minimizado). Cada
lembrete é enviado uma única vez, mesmo reabrindo o app.

---

# Módulos da Etapa 4 (versão 0.4)

## Faculdade
1. **Novo período** (ex.: 2026/2, com datas de início e fim das aulas).
2. **Nova disciplina**: escolha a fórmula de nota (soma de pontos — padrão
   UFMG, 100 pontos e aprovação com 60 —, média ponderada ou aritmética),
   a carga horária e a frequência mínima.
3. Abra a disciplina (página própria) e cadastre:
   * **Horários de aula** → aparecem sozinhos na Agenda, toda semana, até o
     fim do período;
   * **Avaliações** (prova, trabalho, lista, seminário…) com valor/peso, data,
     dificuldade e tempo estimado → viram tarefas, aparecem nos prazos da
     Agenda e podem ser distribuídas pelo Planejador. Ao lançar a nota, a
     tarefa é concluída;
   * **Frequência**: botões *Presença hoje*, *Falta hoje*, *Falta justificada*.
4. O LifeOS calcula: nota acumulada, quanto falta para aprovar, projeção,
   aprovação garantida/impossível, frequência e quantas faltas ainda restam.
5. **Estudos**: *Iniciar estudo* liga um cronômetro; *Parar* abre o registro
   (disciplina, conteúdo). A aba Estudos compara o planejado (blocos do
   Planejador) com o estudado.

## Trabalho e estágio
* **Contratos**: nome, tipo, vigência, carga semanal, dias e horário previsto.
  Criar um contrato novo encerra o anterior na véspera — o histórico antigo
  continua calculado pelo contrato da época. O horário previsto bloqueia a
  agenda.
* **Ponto**: quatro botões (Entrada, Saída para intervalo, Retorno, Saída
  final). A próxima batida fica destacada. Também dá para bater pelo painel
  (Visão geral → *Registrar: …*).
* **Correções**: lápis ao lado da batida → novo horário + motivo. O valor
  original fica no histórico. Também é possível incluir uma batida esquecida
  ou excluir uma batida (com motivo).
* **Exceções**: férias, feriados, folgas, atestados (zeram o previsto e tiram o
  expediente da agenda), ausência, trabalho remoto e horário excepcional.
* **Estatísticas**: semana ou mês, por contrato — previsto × realizado, saldo,
  horas extras e faltantes, média diária e médias de entrada e saída.
* **Lembretes**: no horário de entrada (se você ainda não bateu) e no horário
  de saída (se o expediente estiver aberto).

## Igreja e vida espiritual
* **Oração**: cadastre pessoas/grupos com categoria, pedidos e frequência
  (1× a 7× por semana) ou dias fixos. O LifeOS distribui pela semana e mostra
  a lista do dia (também no painel e numa notificação às 07:00). Marque cada
  pessoa ou o momento inteiro como realizado.
* **Devocionais**: botões prontos (Oração pessoal, Leitura bíblica,
  Devocional, Estudo bíblico) criam compromissos recorrentes; marque como
  realizado no dia e acompanhe a semana.
* **EBD**: projetos da área Igreja com tarefas (com responsável e prazo),
  reuniões com decisões e observações (vão para a agenda), professores,
  colaboradores e turmas.

## Vida pessoal — eventos e convites
* **Adicionar convite**: o evento entra na agenda como *a confirmar*
  (tracejado, não bloqueia o planejador). Você recebe um lembrete no dia
  seguinte às 09:00, e depois um por dia, até decidir.
* **Confirmar** transforma em compromisso; **Recusar** cancela. Se o horário
  bater com outro compromisso, aparece um alerta.

## Exercícios
* **Rotinas** (dias, horário, duração, objetivo) aparecem na agenda.
* **Registrar exercício**: data, modalidade, duração, exercícios, status.
* Estatísticas: planejados × realizados na semana, tempo de atividade, meta
  semanal e evolução dos últimos 6 meses.

## Finanças (opcional)
Ative em **Configurações → Módulos**. Receitas e despesas por categoria,
contas recorrentes (botão *Gerar contas do mês*), marcação de pago, contas a
vencer (com notificação na véspera), metas de economia e comparação com o mês
anterior. Tudo fica só no seu computador.

---

# Versão 1.0 (Etapas 5 a 7)

## Plano de estudos
Faculdade → **Plano de estudos** → *Novo plano*. Vincule a uma avaliação (o
prazo, a dificuldade e o peso na nota são preenchidos), informe as horas
necessárias e os dias em que pode estudar. *Distribuir sessões na agenda*
abre o Planejador com os planos marcados. Depois de cada sessão, informe
**Realizado** (as horas entram no plano) ou **Não realizado** (o LifeOS
oferece reorganizar a semana). O ícone de livro numa avaliação sem nota cria
o plano já preenchido.

## Relatórios
Menu **Relatórios**: *Semanal* ou *Mensal*, setas para ver períodos
anteriores, *Atualizar* e *Exportar* (PDF, XLSX ou CSV). Mostra horas
trabalhadas, estudadas e de exercícios, atividades da igreja, eventos,
tarefas, planejado × realizado, distribuição do tempo por área, comparação
entre semanas, metas e progresso dos projetos.

## Backup e restauração
Configurações → **Backup e restauração**: escolha a pasta (de preferência
sincronizada com OneDrive/Google Drive, ou um pendrive), ative o backup
automático diário e defina quantos manter. Em cada backup do histórico há
**Verificar** e **Restaurar**. Restaurar fecha o LifeOS; ao abrir de novo, os
dados do backup estão de volta (o banco anterior fica guardado como cópia).

## Bandeja do sistema
Fechar a janela deixa o LifeOS no ícone perto do relógio, para os lembretes
continuarem. Clique no ícone para abrir; botão direito → **Sair** para
encerrar. Dá para desligar em Configurações → Sistema.

## Exportar todos os dados
Configurações → **Dados e sincronização** → *Exportar todos os dados (JSON)*.
