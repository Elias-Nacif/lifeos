/// Horário do dia independente de data (equivalente ao TimeOfDay do Flutter,
/// mas sem depender do Flutter). Aceita 24:00 para representar fim do dia.
class LocalTime implements Comparable<LocalTime> {
  const LocalTime(this.hour, [this.minute = 0])
      : assert(hour >= 0 && hour <= 24),
        assert(minute >= 0 && minute < 60),
        assert(hour < 24 || minute == 0);

  factory LocalTime.fromMinutes(int minutes) =>
      LocalTime(minutes ~/ 60, minutes % 60);

  /// Converte "HH:mm" em [LocalTime].
  factory LocalTime.parse(String s) {
    final parts = s.split(':');
    if (parts.length != 2) throw FormatException('Horário inválido: $s');
    return LocalTime(int.parse(parts[0]), int.parse(parts[1]));
  }

  factory LocalTime.of(DateTime dt) => LocalTime(dt.hour, dt.minute);

  final int hour;
  final int minute;

  int get minutesOfDay => hour * 60 + minute;

  DateTime on(DateTime date) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  @override
  int compareTo(LocalTime other) => minutesOfDay.compareTo(other.minutesOfDay);

  bool operator <(LocalTime o) => minutesOfDay < o.minutesOfDay;
  bool operator >(LocalTime o) => minutesOfDay > o.minutesOfDay;

  @override
  bool operator ==(Object other) =>
      other is LocalTime && other.minutesOfDay == minutesOfDay;

  @override
  int get hashCode => minutesOfDay.hashCode;

  String format() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  String toString() => format();
}

/// Data sem horário (meia-noite local).
DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Soma dias de calendário (seguro em mudanças de horário de verão).
DateTime addDays(DateTime dt, int days) => DateTime(dt.year, dt.month,
    dt.day + days, dt.hour, dt.minute, dt.second, dt.millisecond);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Início da semana contendo [dt]. [firstWeekday] segue `DateTime.monday`..
/// `DateTime.sunday` (1..7).
DateTime startOfWeek(DateTime dt, {int firstWeekday = DateTime.monday}) {
  final d = dateOnly(dt);
  final diff = (d.weekday - firstWeekday + 7) % 7;
  return addDays(d, -diff);
}

DateTime startOfMonth(DateTime dt) => DateTime(dt.year, dt.month);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

bool isLeapYear(int year) =>
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

/// Diferença em dias de calendário (ignora horário).
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// Arredonda para cima no múltiplo de [stepMinutes] minutos.
DateTime ceilToMinutes(DateTime dt, int stepMinutes) {
  final base = DateTime(dt.year, dt.month, dt.day);
  final mins = dt.difference(base).inSeconds / 60.0;
  final rounded = (mins / stepMinutes).ceil() * stepMinutes;
  return base.add(Duration(minutes: rounded));
}

const weekdayNamesPt = <int, String>{
  DateTime.monday: 'Segunda-feira',
  DateTime.tuesday: 'Terça-feira',
  DateTime.wednesday: 'Quarta-feira',
  DateTime.thursday: 'Quinta-feira',
  DateTime.friday: 'Sexta-feira',
  DateTime.saturday: 'Sábado',
  DateTime.sunday: 'Domingo',
};

const weekdayShortPt = <int, String>{
  DateTime.monday: 'Seg',
  DateTime.tuesday: 'Ter',
  DateTime.wednesday: 'Qua',
  DateTime.thursday: 'Qui',
  DateTime.friday: 'Sex',
  DateTime.saturday: 'Sáb',
  DateTime.sunday: 'Dom',
};
