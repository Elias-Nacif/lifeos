import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../data/academic_repository.dart';
import '../data/backup_service.dart';
import '../data/church_repository.dart';
import '../data/finance_repository.dart';
import '../data/fitness_repository.dart';
import '../data/invite_repository.dart';
import '../data/work_repository.dart';
import '../data/database.dart';
import '../data/event_repository.dart';
import '../data/planner_service.dart';
import '../data/settings_repository.dart';
import '../data/task_repository.dart';
import '../services/notification_service.dart';

/// Sobrescrito em `main()` com a instância aberta do banco.
final databaseProvider = Provider<AppDatabase>(
    (ref) => throw UnimplementedError('databaseProvider não inicializado'));

final notificationServiceProvider = Provider<NotificationService>(
    (ref) => LoggingNotificationService());

final settingsRepositoryProvider =
    Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));
final eventRepositoryProvider =
    Provider((ref) => EventRepository(ref.watch(databaseProvider)));
final taskRepositoryProvider =
    Provider((ref) => TaskRepository(ref.watch(databaseProvider)));
final backupServiceProvider =
    Provider((ref) => BackupService(ref.watch(databaseProvider)));
final plannerServiceProvider = Provider((ref) => PlannerService(
      ref.watch(databaseProvider),
      ref.watch(eventRepositoryProvider),
      ref.watch(taskRepositoryProvider),
    ));

final settingsStreamProvider = StreamProvider<AppSettingsData>(
    (ref) => ref.watch(settingsRepositoryProvider).watch());

/// Configurações atuais (padrões enquanto carrega).
final settingsProvider = Provider<AppSettingsData>((ref) =>
    ref.watch(settingsStreamProvider).valueOrNull ?? AppSettingsData.defaults());

/// Janela de datas usada como chave das consultas do calendário.
class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  factory DateRange.day(DateTime d) {
    final s = dateOnly(d);
    return DateRange(s, addDays(s, 1));
  }

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

final calendarEntriesProvider =
    StreamProvider.family<List<CalendarEntry>, DateRange>((ref, range) =>
        ref.watch(eventRepositoryProvider).watchEntries(range.start, range.end));

final tasksProvider = StreamProvider<List<Task>>(
    (ref) => ref.watch(taskRepositoryProvider).watchAll());

final projectsProvider = StreamProvider<List<Project>>(
    (ref) => ref.watch(taskRepositoryProvider).watchProjects());

final plannerBlocksProvider = StreamProvider<List<PlannerBlockRow>>(
    (ref) => ref.watch(plannerServiceProvider).watchBlocks());

final plannerRunsProvider = StreamProvider<List<PlannerRun>>(
    (ref) => ref.watch(plannerServiceProvider).watchRuns());

/// Filtro de áreas do calendário (seleção múltipla), compartilhado.
final areaFilterProvider =
    StateProvider<Set<LifeArea>>((ref) => LifeArea.values.toSet());

/// Mostrar compromissos cancelados no calendário.
final showCancelledProvider = StateProvider<bool>((ref) => false);

/// "Agora" atualizado a cada minuto (para painéis e status atrasado).
final nowProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => DateTime.now());
});


// ===================================================== Etapa 4 — módulos

final academicRepositoryProvider = Provider((ref) => AcademicRepository(
    ref.watch(databaseProvider),
    ref.watch(eventRepositoryProvider),
    ref.watch(taskRepositoryProvider)));
final workRepositoryProvider = Provider((ref) =>
    WorkRepository(ref.watch(databaseProvider), ref.watch(eventRepositoryProvider)));
final churchRepositoryProvider = Provider((ref) =>
    ChurchRepository(ref.watch(databaseProvider), ref.watch(eventRepositoryProvider)));
final inviteRepositoryProvider = Provider((ref) =>
    InviteRepository(ref.watch(databaseProvider), ref.watch(eventRepositoryProvider)));
final fitnessRepositoryProvider = Provider((ref) =>
    FitnessRepository(ref.watch(databaseProvider), ref.watch(eventRepositoryProvider)));
final financeRepositoryProvider =
    Provider((ref) => FinanceRepository(ref.watch(databaseProvider)));

final termsProvider = StreamProvider<List<Term>>(
    (ref) => ref.watch(academicRepositoryProvider).watchTerms());
final disciplinesProvider = StreamProvider<List<Discipline>>(
    (ref) => ref.watch(academicRepositoryProvider).watchDisciplines());
final classSlotsProvider = StreamProvider<List<ClassSlot>>(
    (ref) => ref.watch(academicRepositoryProvider).watchSlots());
final assessmentsProvider = StreamProvider<List<AssessmentRow>>(
    (ref) => ref.watch(academicRepositoryProvider).watchAssessments());
final attendanceProvider = StreamProvider<List<AttendanceRow>>(
    (ref) => ref.watch(academicRepositoryProvider).watchAttendance());
final studyPlansProvider = StreamProvider<List<StudyPlan>>(
    (ref) => ref.watch(academicRepositoryProvider).watchPlans());
final studySessionsProvider = StreamProvider<List<StudySession>>(
    (ref) => ref.watch(academicRepositoryProvider).watchStudySessions());

/// Período letivo selecionado na tela da Faculdade (null = mais recente).
final selectedTermProvider = StateProvider<String?>((ref) => null);

/// Sessão de estudo em andamento (cronômetro).
class RunningStudy {
  const RunningStudy(this.start, this.disciplineId);
  final DateTime start;
  final String? disciplineId;
}

final runningStudyProvider = StateProvider<RunningStudy?>((ref) => null);

final contractsProvider = StreamProvider<List<WorkContractRow>>(
    (ref) => ref.watch(workRepositoryProvider).watchContracts());
final punchesProvider = StreamProvider.family<List<PunchRow>, DateRange>((ref, r) =>
    ref.watch(workRepositoryProvider).watchPunches(r.start, r.end));
final punchRevisionsProvider = StreamProvider<List<PunchRevision>>(
    (ref) => ref.watch(workRepositoryProvider).watchRevisions());
final workExceptionsProvider = StreamProvider<List<WorkExceptionRow>>(
    (ref) => ref.watch(workRepositoryProvider).watchExceptions());

final prayerSubjectsProvider = StreamProvider<List<PrayerSubjectRow>>(
    (ref) => ref.watch(churchRepositoryProvider).watchSubjects());
final prayerLogProvider = StreamProvider.family<List<PrayerLogRow>, DateRange>((ref, r) =>
    ref.watch(churchRepositoryProvider).watchPrayerLog(r.start, r.end));
final devotionalLogProvider = StreamProvider<List<DevotionalLogRow>>(
    (ref) => ref.watch(churchRepositoryProvider).watchDevotionalLog());
final ebdPeopleProvider = StreamProvider<List<EbdPerson>>(
    (ref) => ref.watch(churchRepositoryProvider).watchPeople());
final meetingsProvider = StreamProvider<List<Meeting>>(
    (ref) => ref.watch(churchRepositoryProvider).watchMeetings());

final invitesProvider = StreamProvider<List<Invite>>(
    (ref) => ref.watch(inviteRepositoryProvider).watchAll());

final routinesProvider = StreamProvider<List<WorkoutRoutine>>(
    (ref) => ref.watch(fitnessRepositoryProvider).watchRoutines());
final workoutLogsProvider = StreamProvider<List<WorkoutLog>>(
    (ref) => ref.watch(fitnessRepositoryProvider).watchLogs());

final finTransactionsProvider = StreamProvider<List<FinTransaction>>(
    (ref) => ref.watch(financeRepositoryProvider).watchTransactions());
final finRecurringProvider = StreamProvider<List<FinRecurring>>(
    (ref) => ref.watch(financeRepositoryProvider).watchRecurring());
final finGoalsProvider = StreamProvider<List<FinGoal>>(
    (ref) => ref.watch(financeRepositoryProvider).watchGoals());
