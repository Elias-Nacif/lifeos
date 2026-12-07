import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/academic/academic_page.dart';
import '../features/academic/discipline_page.dart';
import '../features/agenda/agenda_page.dart';
import '../features/church/church_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/finance/finance_page.dart';
import '../features/fitness/fitness_page.dart';
import '../features/personal/personal_page.dart';
import '../features/planner/planner_page.dart';
import '../features/reports/reports_page.dart';
import '../features/settings/settings_page.dart';
import '../features/shell/app_shell.dart';
import '../features/tasks/tasks_page.dart';
import '../features/work/work_page.dart';

/// Destinos da navegação principal (seção 4.3 do documento). Finanças só
/// aparece quando o módulo está ativo.
class AppDestination {
  const AppDestination(this.path, this.label, this.icon, this.selectedIcon);
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const allDestinations = <AppDestination>[
  AppDestination('/', 'Visão geral', Icons.space_dashboard_outlined, Icons.space_dashboard),
  AppDestination('/agenda', 'Agenda', Icons.calendar_month_outlined, Icons.calendar_month),
  AppDestination('/tarefas', 'Tarefas', Icons.check_circle_outline, Icons.check_circle),
  AppDestination('/faculdade', 'Faculdade', Icons.school_outlined, Icons.school),
  AppDestination('/trabalho', 'Trabalho', Icons.work_outline, Icons.work),
  AppDestination('/igreja', 'Igreja', Icons.church_outlined, Icons.church),
  AppDestination('/pessoal', 'Vida pessoal', Icons.favorite_outline, Icons.favorite),
  AppDestination('/exercicios', 'Exercícios', Icons.fitness_center_outlined, Icons.fitness_center),
  AppDestination('/financas', 'Finanças', Icons.savings_outlined, Icons.savings),
  AppDestination('/planejador', 'Planejador', Icons.auto_awesome_mosaic_outlined, Icons.auto_awesome_mosaic),
  AppDestination('/relatorios', 'Relatórios', Icons.insights_outlined, Icons.insights),
  AppDestination('/configuracoes', 'Configurações', Icons.settings_outlined, Icons.settings),
];

List<AppDestination> visibleDestinations({required bool finance}) =>
    [for (final d in allDestinations) if (d.path != '/financas' || finance) d];

GoRouter createRouter({String initialLocation = '/'}) => GoRouter(
      initialLocation: initialLocation,
      routes: [
        ShellRoute(
          builder: (context, state, child) =>
              AppShell(location: state.uri.path, child: child),
          routes: [
            GoRoute(
                path: '/',
                pageBuilder: (c, s) =>
                    const NoTransitionPage(child: DashboardPage())),
            GoRoute(
                path: '/agenda',
                pageBuilder: (c, s) =>
                    const NoTransitionPage(child: AgendaPage())),
            GoRoute(
                path: '/tarefas',
                pageBuilder: (c, s) =>
                    const NoTransitionPage(child: TasksPage())),
            GoRoute(
                path: '/planejador',
                pageBuilder: (c, s) => NoTransitionPage(
                    child: PlannerPage(
                        preselected: s.uri.queryParameters['tarefa'],
                        preselectedPlan: s.uri.queryParameters['plano'],
                        allStudy: s.uri.queryParameters['estudos'] == 'todos'))),
            GoRoute(
                path: '/faculdade',
                pageBuilder: (c, s) => const NoTransitionPage(child: AcademicPage())),
            GoRoute(
                path: '/faculdade/disciplina/:id',
                pageBuilder: (c, s) =>
                    NoTransitionPage(child: DisciplinePage(id: s.pathParameters['id']!))),
            GoRoute(
                path: '/trabalho',
                pageBuilder: (c, s) => const NoTransitionPage(child: WorkPage())),
            GoRoute(
                path: '/igreja',
                pageBuilder: (c, s) => const NoTransitionPage(child: ChurchPage())),
            GoRoute(
                path: '/pessoal',
                pageBuilder: (c, s) => const NoTransitionPage(child: PersonalPage())),
            GoRoute(
                path: '/exercicios',
                pageBuilder: (c, s) => const NoTransitionPage(child: FitnessPage())),
            GoRoute(
                path: '/financas',
                pageBuilder: (c, s) => const NoTransitionPage(child: FinancePage())),
            GoRoute(
                path: '/relatorios',
                pageBuilder: (c, s) => const NoTransitionPage(child: ReportsPage())),
            GoRoute(
                path: '/configuracoes',
                pageBuilder: (c, s) =>
                    const NoTransitionPage(child: SettingsPage())),
          ],
        ),
      ],
    );
