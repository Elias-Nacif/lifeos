import 'package:intl/intl.dart';
import 'package:lifeos_core/lifeos_core.dart';

const _locale = 'pt_BR';

String formatTime(DateTime d) => DateFormat.Hm(_locale).format(d);
String formatDate(DateTime d) => DateFormat('dd/MM/yyyy', _locale).format(d);
String formatDateShort(DateTime d) => DateFormat('dd/MM', _locale).format(d);
String formatDateTime(DateTime d) =>
    DateFormat("dd/MM/yyyy 'às' HH:mm", _locale).format(d);
String formatWeekdayLong(DateTime d) =>
    _capitalize(DateFormat('EEEE', _locale).format(d));
String formatLongDate(DateTime d) =>
    _capitalize(DateFormat("EEEE, d 'de' MMMM 'de' y", _locale).format(d));
String formatMonthYear(DateTime d) =>
    _capitalize(DateFormat("MMMM 'de' y", _locale).format(d));
String formatDayHeader(DateTime d) =>
    _capitalize(DateFormat("EEE, d 'de' MMM", _locale).format(d));

String formatInterval(TimeInterval i) =>
    '${formatTime(i.start)}–${formatTime(i.end)}';

String formatMinutes(int minutes) {
  final sign = minutes < 0 ? '−' : '';
  final m = minutes.abs();
  final h = m ~/ 60, r = m % 60;
  if (h == 0) return '$sign${r}min';
  if (r == 0) return '$sign${h}h';
  return '$sign${h}h${r.toString().padLeft(2, '0')}';
}

String formatRelativeDateTime(DateTime d, DateTime now) {
  final days = calendarDaysBetween(now, d);
  final time = formatTime(d);
  if (days == 0) return 'hoje às $time';
  if (days == 1) return 'amanhã às $time';
  if (days == -1) return 'ontem às $time';
  if (days > 1 && days < 7) return '${formatWeekdayLong(d).toLowerCase()} às $time';
  return formatDateTime(d);
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
