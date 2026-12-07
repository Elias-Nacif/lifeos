# LifeOS

Sistema pessoal integrado de agenda, tarefas, planejamento e produtividade.
Desktop primeiro (Windows), arquitetura pronta para Android/iOS.
**Offline-first, dados locais, sem IA** — toda a organização é feita por
algoritmos determinísticos e regras configuráveis.

## Estado atual — v1.0.0 (Etapas 1 a 7)

* Calendário central com visões Dia, Semana, Mês, Cronológica e Linha do tempo,
  filtros por área, recorrências completas, exceções por ocorrência e detecção
  de conflitos.
* Tarefas, subtarefas, projetos, prioridades, status automático "atrasada",
  anexos e tarefas recorrentes.
* Planejador semanal determinístico com justificativa por bloco, reorganização
  mínima e **aprovação obrigatória** (aprovar / rejeitar / ajustar manualmente).
* Visão geral (dashboard), notificações nativas do Windows sem duplicatas,
  configurações e backup manual com verificação de integridade.
* **Faculdade:** períodos, disciplinas com página própria, grade horária no
  calendário, avaliações (viram tarefas), notas com fórmula por disciplina,
  nota necessária e projeção, frequência e limite de faltas, registro de
  estudos (com cronômetro) e planejado × estudado.
* **Trabalho/estágio:** ponto em 4 botões, correções com histórico, contratos
  com vigência (troca preserva o histórico), exceções, estatísticas por
  semana/mês/contrato, expediente no calendário, lembretes de ponto.
* **Igreja:** lista de oração com distribuição semanal (manual ou automática),
  devocionais agendados e acompanhados, EBD (projetos, tarefas com
  responsável, reuniões com decisões, professores e turmas).
* **Vida pessoal:** eventos e modo Convite (pendente → confirmado/recusado,
  lembretes diários, alerta de conflito).
* **Exercícios:** rotinas semanais na agenda, histórico, estatísticas, metas.
* **Finanças (opcional):** receitas, despesas, contas recorrentes, vencimentos,
  metas de economia e relatório do mês.
* **Planos de estudo** distribuídos pelo planejador, com reorganização quando
  uma sessão não acontece.
* **Relatórios** semanais e mensais com gráficos, histórico e exportação em
  PDF, XLSX e CSV.
* **Backup** automático com rotação, verificação e restauração; exportação
  completa em JSON; estrutura de sincronização opcional.
* **Bandeja do sistema**: fechar a janela mantém os lembretes ativos.

## Documentação

| Documento | Conteúdo |
|---|---|
| [docs/01-PLANEJAMENTO-TECNICO.md](docs/01-PLANEJAMENTO-TECNICO.md) | Arquitetura, modelo de dados, algoritmo do planejador, decisões técnicas |
| [docs/INSTALACAO.md](docs/INSTALACAO.md) | Passo a passo no Windows: instalar, rodar, testar, gerar o `.exe` |
| [docs/MANUAL-DE-USO.md](docs/MANUAL-DE-USO.md) | Como usar cada tela |
| [docs/RELATORIO-ETAPAS-1-3.md](docs/RELATORIO-ETAPAS-1-3.md) | Relatório das Etapas 1–3 |
| [docs/RELATORIO-ETAPA-4.md](docs/RELATORIO-ETAPA-4.md) | Relatório da Etapa 4 e do instalador |
| [docs/RELATORIO-ETAPAS-5-7.md](docs/RELATORIO-ETAPAS-5-7.md) | Relatório das Etapas 5, 6 e 7 |
| [docs/ACEITACAO.md](docs/ACEITACAO.md) | Os 20 critérios de aceitação e o roteiro de validação |

## Comandos rápidos

```powershell
flutter create --platforms=windows --org br.com.lifeos .   # 1ª vez
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d windows
```

Testes: `cd packages\lifeos_core; dart test` e `flutter test` na raiz.

Instalador (.exe): `scripts\gerar-instalador.bat` (local) ou o workflow
`.github/workflows/windows.yml` (GitHub Actions) — ver docs/INSTALACAO.md.

## Celular (Android)

O mesmo código gera o app de Android (`LifeOS-1.1.0.apk`), com as mesmas funções e o
mesmo visual, e layout adaptado para telas pequenas. Instalação, diferenças e como levar
os dados do computador para o celular: [docs/CELULAR.md](docs/CELULAR.md).
