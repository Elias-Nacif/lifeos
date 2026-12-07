import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:path/path.dart' as pathlib;
import 'package:url_launcher/url_launcher.dart';

import '../../data/backup_service.dart';
import '../../data/settings_repository.dart';
import '../../services/desktop_shell.dart';
import '../../services/platform_files.dart';
import '../../services/report_exporter.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/responsive.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final repo = ref.read(settingsRepositoryProvider);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          const PageHeader(title: 'Configurações'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              SectionCard(
                title: 'Aparência e região',
                icon: Icons.palette_outlined,
                child: Column(children: [
                  _Row(
                    label: 'Tema',
                    child: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
                        ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                        ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
                      ],
                      selected: {s.themeMode},
                      onSelectionChanged: (v) => repo.setThemeMode(v.first),
                    ),
                  ),
                  _Row(
                    label: 'Primeiro dia da semana',
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: DateTime.sunday, label: Text('Domingo')),
                        ButtonSegment(value: DateTime.monday, label: Text('Segunda')),
                      ],
                      selected: {s.firstWeekday},
                      onSelectionChanged: (v) => repo.setFirstWeekday(v.first),
                    ),
                  ),
                  const _Row(
                    label: 'Idioma, datas e horário',
                    child: Text('Português (Brasil) · dd/mm/aaaa · 24 h · '
                        'fuso horário do sistema'),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Notificações',
                icon: Icons.notifications_outlined,
                child: Column(children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(isMobile ? 'Notificações do celular' : 'Notificações do Windows'),
                    subtitle: Text(isMobile
                        ? 'Agendadas no sistema: chegam mesmo com o LifeOS fechado.'
                        : 'Funcionam enquanto o LifeOS estiver aberto (inclusive minimizado).'),
                    value: s.notificationsEnabled,
                    onChanged: repo.setNotificationsEnabled,
                  ),
                  _Row(
                    label: 'Lembrete padrão de novos compromissos',
                    child: DropdownButton<int>(
                      value: s.defaultReminderMinutes,
                      items: [
                        for (final m in const [0, 5, 10, 15, 30, 60, 120])
                          DropdownMenuItem(
                              value: m,
                              child: Text(m == 0 ? 'Na hora' : '${formatMinutes(m)} antes')),
                      ],
                      onChanged: (v) {
                        if (v != null) repo.setDefaultReminder(v);
                      },
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => ref.read(notificationServiceProvider).show(
                          title: 'LifeOS', body: 'As notificações estão funcionando.'),
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Enviar notificação de teste'),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Disponibilidade semanal (planejador)',
                icon: Icons.schedule,
                child: _WeeklyEditor(
                  value: s.availability,
                  emptyLabel: 'Indisponível',
                  onChanged: repo.setAvailability,
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Períodos de descanso protegidos',
                icon: Icons.self_improvement,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('O planejador nunca posiciona atividades nestes horários.'),
                    const SizedBox(height: 8),
                    _WeeklyEditor(
                      value: s.restPeriods,
                      emptyLabel: 'Nenhum',
                      onChanged: repo.setRestPeriods,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Preferências do planejador',
                icon: Icons.tune,
                child: _PlannerPrefsEditor(settings: s, repo: repo),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Módulos',
                icon: Icons.extension_outlined,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Finanças (opcional)'),
                  subtitle: const Text('Mostra o módulo Finanças no menu (receitas, despesas, '
                      'contas recorrentes e metas) e a área nos filtros.'),
                  value: s.financeEnabled,
                  onChanged: repo.setFinanceEnabled,
                ),
              ),
              const SizedBox(height: 16),
              _BackupCard(settings: s, repo: repo),
              if (isDesktop) ...[
              const SizedBox(height: 16),
              SectionCard(
                title: 'Sistema',
                icon: Icons.desktop_windows_outlined,
                child: Column(children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ao fechar a janela, manter o LifeOS na bandeja do sistema'),
                    subtitle: const Text('Os lembretes continuam funcionando. Para sair de vez, use '
                        '"Sair" no ícone da bandeja (perto do relógio).'),
                    value: s.closeToTray,
                    onChanged: repo.setCloseToTray,
                  ),
                ]),
              ),
              ],
              const SizedBox(height: 16),
              const _DataCard(),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: isCompact(context)
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label),
                const SizedBox(height: 6),
                SingleChildScrollView(scrollDirection: Axis.horizontal, child: child),
              ])
            : Row(children: [
                Expanded(child: Text(label)),
                Flexible(child: Align(alignment: Alignment.centerRight, child: child)),
              ]),
      );
}

/// Editor de janelas por dia da semana (várias janelas por dia).
class _WeeklyEditor extends StatelessWidget {
  const _WeeklyEditor(
      {required this.value, required this.onChanged, required this.emptyLabel});
  final WeeklyAvailability value;
  final ValueChanged<WeeklyAvailability> onChanged;
  final String emptyLabel;

  Future<DailyWindow?> _pickWindow(BuildContext context, [DailyWindow? initial]) async {
    var start = TimeOfDay(
        hour: initial?.start.hour ?? 8, minute: initial?.start.minute ?? 0);
    var end = TimeOfDay(
        hour: (initial?.end.hour ?? 12) % 24, minute: initial?.end.minute ?? 0);
    var untilMidnight = initial?.end.hour == 24;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: const Text('Janela de horário'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                    child: TimeField(
                        label: 'Início',
                        value: start,
                        onChanged: (t) => setLocal(() => start = t))),
                const SizedBox(width: 12),
                Expanded(
                    child: untilMidnight
                        ? const InputDecorator(
                            decoration: InputDecoration(labelText: 'Fim'),
                            child: Text('24:00'))
                        : TimeField(
                            label: 'Fim',
                            value: end,
                            onChanged: (t) => setLocal(() => end = t))),
              ]),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: untilMidnight,
                title: const Text('Até a meia-noite'),
                onChanged: (v) => setLocal(() => untilMidnight = v ?? false),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    final s = LocalTime(start.hour, start.minute);
    final e = untilMidnight ? const LocalTime(24) : LocalTime(end.hour, end.minute);
    if (!(s < e)) {
      if (context.mounted) {
        await showError(context, ArgumentError('O fim deve ser depois do início.'));
      }
      return null;
    }
    return DailyWindow(s, e);
  }

  @override
  Widget build(BuildContext context) {
    WeeklyAvailability withDay(int d, List<DailyWindow> windows) =>
        WeeklyAvailability({...value.byWeekday, d: windows});

    return Column(children: [
      for (var d = 1; d <= 7; d++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: cw(context, 120, 52), child: Text(isCompact(context) ? weekdayShortPt[d]! : weekdayNamesPt[d]!)),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if ((value.byWeekday[d] ?? const []).isEmpty)
                    Text(emptyLabel,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  for (final (i, w) in (value.byWeekday[d] ?? const <DailyWindow>[]).indexed)
                    InputChip(
                      label: Text('${w.start.format()}–${w.end.format()}'),
                      onPressed: () async {
                        final nw = await _pickWindow(context, w);
                        if (nw == null) return;
                        final list = [...value.byWeekday[d]!]..[i] = nw;
                        onChanged(withDay(d, list));
                      },
                      onDeleted: () {
                        final list = [...value.byWeekday[d]!]..removeAt(i);
                        onChanged(withDay(d, list));
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: const Text('Adicionar'),
                    onPressed: () async {
                      final nw = await _pickWindow(context);
                      if (nw == null) return;
                      onChanged(withDay(d, [...?value.byWeekday[d], nw]));
                    },
                  ),
                ],
              ),
            ),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: Text('Total semanal: ${formatMinutes(value.weeklyMinutes())}',
            style: Theme.of(context).textTheme.bodySmall),
      ),
    ]);
  }
}

class _PlannerPrefsEditor extends StatelessWidget {
  const _PlannerPrefsEditor({required this.settings, required this.repo});
  final AppSettingsData settings;
  final SettingsRepository repo;

  @override
  Widget build(BuildContext context) {
    final p = settings.planner;
    Widget slider(String label, int value, int min, int max, int step,
        PlannerPreferences Function(int v) apply) {
      return Row(children: [
        SizedBox(width: cw(context, 260, 120), child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: (max - min) ~/ step,
            label: formatMinutes(value),
            onChanged: (v) => repo.setPlanner(apply((v / step).round() * step)),
          ),
        ),
        SizedBox(width: 64, child: Text(formatMinutes(value), textAlign: TextAlign.end)),
      ]);
    }

    return Column(children: [
      slider('Intervalo entre compromissos', p.bufferMinutes, 0, 60, 5,
          (v) => p.copyWith(bufferMinutes: v)),
      slider('Máximo planejado por dia', p.maxPlannedMinutesPerDay, 30, 720, 30,
          (v) => p.copyWith(maxPlannedMinutesPerDay: v)),
      slider('Sessão mínima', p.defaultMinSessionMinutes, 15, 120, 15,
          (v) => p.copyWith(
              defaultMinSessionMinutes: v,
              defaultMaxSessionMinutes:
                  v > p.defaultMaxSessionMinutes ? v : p.defaultMaxSessionMinutes)),
      slider('Sessão máxima', p.defaultMaxSessionMinutes, 15, 240, 15,
          (v) => p.copyWith(
              defaultMaxSessionMinutes: v,
              defaultMinSessionMinutes:
                  v < p.defaultMinSessionMinutes ? v : p.defaultMinSessionMinutes)),
      slider('Folga antes do prazo', p.deadlineMarginMinutes, 0, 1440, 60,
          (v) => p.copyWith(deadlineMarginMinutes: v)),
    ]);
  }
}

class _BackupCard extends ConsumerStatefulWidget {
  const _BackupCard({required this.settings, required this.repo});
  final AppSettingsData settings;
  final SettingsRepository repo;

  @override
  ConsumerState<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends ConsumerState<_BackupCard> {
  bool _busy = false;
  String? _dir;
  List<BackupInfo> _files = const [];
  final _checks = <String, String>{};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant _BackupCard old) {
    super.didUpdateWidget(old);
    if (old.settings.backupDirectory != widget.settings.backupDirectory ||
        old.settings.lastBackupAt != widget.settings.lastBackupAt) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final dir = await effectiveBackupDirectory(widget.settings.backupDirectory);
    if (mounted) setState(() => _dir = dir);
    if (dir == null) return;
    final files = await ref.read(backupServiceProvider).listBackups(dir);
    if (mounted) setState(() => _files = files);
  }

  Future<void> _choose() async {
    final dir = await getDirectoryPath(confirmButtonText: 'Usar esta pasta');
    if (dir != null) await widget.repo.setBackupDirectory(dir);
  }

  Future<void> _backup() async {
    final dir = _dir;
    if (dir == null) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(backupServiceProvider).backupNow(dir);
      await widget.repo.setLastBackupAt(DateTime.now());
      if (mounted) {
        showInfo(context, 'Backup criado e verificado: ${pathlib.basename(r.path)} (${(r.bytes / 1024).ceil()} KB)');
      }
      await _refresh();
    } catch (e) {
      if (mounted) await showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(BackupInfo b) async {
    setState(() => _checks[b.file.path] = 'verificando…');
    final r = await BackupService.verifyFile(b.file.path);
    if (mounted) setState(() => _checks[b.file.path] = r == 'ok' ? '✓ íntegro' : '✗ $r');
  }

  Future<void> _restore(BackupInfo b) async {
    final ok = await confirm(context,
        title: 'Restaurar este backup?',
        message: 'Backup de ${formatDateTime(b.createdAt)}.\n\n'
            'O LifeOS vai fechar. Ao abrir de novo, os dados atuais serão substituídos pelos do '
            'backup (o banco atual fica guardado como cópia de segurança, ao lado do original).',
        ok: 'Restaurar e fechar');
    if (!ok || !mounted) return;
    await runAction(context, () async {
      await BackupService.scheduleRestore(b.file.path);
      await ref.read(databaseProvider).close();
      exit(0);
    });
  }

  String _detail(BackupInfo b) => '${formatDateTime(b.createdAt)} · ${(b.bytes / 1024).ceil()} KB'
      '${_checks[b.file.path] == null ? '' : ' · ${_checks[b.file.path]}'}';

  List<Widget> _actions(BackupInfo b) => [
        TextButton(onPressed: () => _verify(b), child: const Text('Verificar')),
        TextButton(onPressed: () => _restore(b), child: const Text('Restaurar')),
        if (isMobile)
          TextButton(
              onPressed: () => runAction(context, () => shareFile(b.file.path)),
              child: const Text('Compartilhar')),
      ];

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final dir = _dir;
    return SectionCard(
      title: 'Backup e restauração',
      icon: Icons.backup_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(isMobile
              ? 'Os backups ficam na pasta do app, no celular. Use "Compartilhar" para guardar '
                  'uma cópia fora dele (Drive, e-mail, computador).'
              : (dir == null ? 'Nenhuma pasta escolhida.' : 'Pasta: $dir')),
          if (s.lastBackupAt != null)
            Text('Último backup: ${formatDateTime(s.lastBackupAt!)}',
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!isMobile)
              OutlinedButton.icon(
                  onPressed: _choose, icon: const Icon(Icons.folder_open), label: const Text('Escolher pasta')),
            FilledButton.icon(
                onPressed: dir == null || _busy ? null : _backup,
                icon: const Icon(Icons.save_alt),
                label: const Text('Fazer backup agora')),
            OutlinedButton.icon(
                onPressed: () async {
                  final r = await ref.read(databaseProvider).integrityCheck();
                  if (context.mounted) {
                    showInfo(context, r.toLowerCase() == 'ok' ? 'Banco íntegro.' : 'Problemas: $r');
                  }
                },
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Verificar banco atual')),
            OutlinedButton.icon(
              onPressed: () async {
                // No celular o filtro por extensão não é confiável: aceita
                // qualquer arquivo; a verificação recusa o que não for backup.
                final f = await openFile(
                    acceptedTypeGroups: isMobile
                        ? const []
                        : [const XTypeGroup(label: 'Backup do LifeOS', extensions: ['sqlite'])]);
                if (f == null || !context.mounted) return;
                final path = await stableCopyForRestore(f.path);
                final created = await File(path).stat();
                if (!context.mounted) return;
                await _restore(BackupInfo(File(path), created.modified, created.size));
              },
              icon: const Icon(Icons.restore),
              label: const Text('Restaurar de um arquivo…'),
            ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Backup automático diário'),
            subtitle: Text('Feito ao abrir o app e a cada 24 h, mantendo os ${s.keepBackups} mais recentes.'
                '${dir == null && !isMobile ? ' Escolha uma pasta para ativar.' : ''}'),
            value: s.autoBackup,
            onChanged: widget.repo.setAutoBackup,
          ),
          Row(children: [
            const Text('Manter backups automáticos: '),
            DropdownButton<int>(
              value: s.keepBackups,
              items: [for (final n in const [5, 10, 20, 30]) DropdownMenuItem(value: n, child: Text('$n'))],
              onChanged: (v) {
                if (v != null) widget.repo.setKeepBackups(v);
              },
            ),
          ]),
          if (_files.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Histórico de backups (${_files.length})', style: Theme.of(context).textTheme.labelLarge),
            for (final b in _files.take(15))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(b.name.contains('-auto') ? Icons.schedule : Icons.save_outlined, size: 18),
                title: Text(b.name),
                subtitle: isCompact(context)
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_detail(b)),
                        Wrap(spacing: 4, children: _actions(b)),
                      ])
                    : Text(_detail(b)),
                trailing: isCompact(context) ? null : Wrap(spacing: 4, children: _actions(b)),
              ),
          ],
          const SizedBox(height: 12),
          FutureBuilder<String>(
            future: BackupService.databasePath(),
            builder: (context, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              final dataDir = pathlib.dirname(snap.data!);
              return Row(children: [
                Expanded(
                  child: SelectableText('Banco de dados: ${snap.data}',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
                if (!isMobile)
                  TextButton(
                    onPressed: () => launchUrl(Uri.directory(dataDir)),
                    child: const Text('Abrir pasta'),
                  ),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

/// Exportação completa e preparação para sincronização (seção 17).
class _DataCard extends ConsumerWidget {
  const _DataCard();

  static const tables = [
    'calendar_events', 'event_exceptions', 'projects', 'tasks', 'planner_blocks', 'planner_runs',
    'terms', 'disciplines', 'class_slots', 'assessments', 'attendance_records', 'study_sessions',
    'study_plans', 'work_contracts', 'punches', 'punch_revisions', 'work_exceptions',
    'prayer_subjects', 'prayer_log', 'devotional_log', 'ebd_people', 'meetings', 'invites',
    'workout_routines', 'workout_logs', 'fin_transactions', 'fin_recurrings', 'fin_goals',
    'app_settings',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.read(databaseProvider);
    return SectionCard(
      title: 'Dados e sincronização',
      icon: Icons.sync_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Sincronização em nuvem: desativada (opcional). O LifeOS funciona 100% offline e '
            'nunca envia dados sem configuração e consentimento explícitos. A estrutura para '
            'sincronizar já está pronta: identificadores estáveis, registro de alterações e regra '
            'de conflito "a alteração mais recente vence, exclusões são preservadas".'),
        const SizedBox(height: 10),
        FutureBuilder<int>(
          future: db.pendingChangesCount(),
          builder: (context, snap) => Text('Alterações registradas desde a última sincronização: '
              '${snap.data ?? '…'}', style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            await runAction(context, () async {
              await saveGeneratedFile(
                suggestedName: 'lifeos-dados-${DateTime.now().toIso8601String().substring(0, 10)}.json',
                extension: 'json',
                bytes: () async {
                  final json = await exportAllJson((t) async {
                    final rows = await db.customSelect('SELECT * FROM $t').get();
                    return [
                      for (final r in rows)
                        {
                          for (final e in r.data.entries) e.key: e.value
                        }
                    ];
                  }, tables);
                  return Uint8List.fromList(utf8.encode(json));
                },
              );
            }, success: isMobile ? null : 'Dados exportados em JSON.');
          },
          icon: const Icon(Icons.data_object),
          label: const Text('Exportar todos os dados (JSON)'),
        ),
      ]),
    );
  }
}
