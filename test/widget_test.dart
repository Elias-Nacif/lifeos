import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/app/theme.dart';
import 'package:lifeos/shared/format.dart';
import 'package:lifeos/shared/responsive.dart';
import 'package:lifeos/shared/widgets.dart';
import 'package:lifeos_core/lifeos_core.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('formatação de duração', () {
    expect(formatMinutes(45), '45min');
    expect(formatMinutes(90), '1h30');
    expect(formatMinutes(120), '2h');
    expect(formatMinutes(-30), '−30min');
  });

  test('datas em português', () {
    expect(formatLongDate(DateTime(2026, 3, 2)),
        'Segunda-feira, 2 de março de 2026');
  });

  test('cores das áreas são fixas e distintas', () {
    final colors = LifeArea.values.map(areaColor).toSet();
    expect(colors.length, LifeArea.values.length);
  });

  testWidgets('cabeçalho e painel renderizam em tema claro e escuro',
      (tester) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Column(children: [
            PageHeader(title: 'Agenda', subtitle: 'Semana'),
            SectionCard(title: 'Painel', child: EmptyHint('Vazio')),
          ]),
        ),
      ));
      expect(find.text('Agenda'), findsOneWidget);
      expect(find.text('Vazio'), findsOneWidget);
    }
  });

  testWidgets('no celular: cabeçalho empilha ações e diálogo vira tela cheia',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Column(children: [
            PageHeader(title: 'Tarefas', subtitle: 'Todas as áreas', actions: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Abertas')),
                  ButtonSegment(value: 1, label: Text('Atrasadas')),
                  ButtonSegment(value: 2, label: Text('Concluídas')),
                  ButtonSegment(value: 3, label: Text('Todas')),
                ],
                selected: const {0},
                onSelectionChanged: (_) {},
              ),
              FilledButton(onPressed: () {}, child: const Text('Nova tarefa')),
            ]),
            SectionCard(
              title: 'Painel',
              trailing: FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AdaptiveDialog(
                    title: Text('Editar'),
                    content: SizedBox(width: 600, child: Text('Conteúdo')),
                  ),
                ),
                child: const Text('Abrir'),
              ),
              child: const EmptyHint('Vazio'),
            ),
          ]),
        ),
      ),
    ));
    expect(tester.takeException(), isNull); // nada estoura a largura da tela
    expect(find.text('Nova tarefa'), findsOneWidget);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byTooltip('Fechar'), findsOneWidget); // tela cheia com "Fechar"
    expect(find.text('Conteúdo'), findsOneWidget);
  });
}
