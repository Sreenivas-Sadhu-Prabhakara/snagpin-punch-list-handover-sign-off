/// Dates in this app come in two kinds and are never mixed.
///
/// * The **recording time** is the device clock at the moment a record was
///   written. It is not editable and no caller supplies it.
/// * An **asserted date** is a date a person typed: when they say they saw the
///   defect, when they say the trade fixed it, when they say the area was
///   walked. It carries no more weight than the person's word, and it is
///   always labelled as a claim where it is shown.
///
/// Nothing here parses a locale-specific date string. Asserted dates are
/// picked from a calendar in the UI and stored as plain `YYYY-MM-DD`.
library;

/// Midnight local on the same calendar day.
DateTime dateOnly(DateTime at) => DateTime(at.year, at.month, at.day);

String _two(int n) => n < 10 ? '0$n' : '$n';

/// `2026-12-15`. The only date format written to the store.
String ymd(DateTime at) => '${at.year}-${_two(at.month)}-${_two(at.day)}';

/// Reads back a `YYYY-MM-DD` written by [ymd]. Returns null for anything else
/// rather than guessing, so a damaged store does not invent a date.
DateTime? parseYmd(Object? raw) {
  if (raw is! String || raw.length != 10) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return dateOnly(parsed);
}

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `15 Dec 2026`, for reading. ASCII only, because the closure report is
/// rendered by whatever the client opens it in.
String readableDate(DateTime at) =>
    '${at.day} ${_months[at.month - 1]} ${at.year}';

/// `15 Dec 2026, 14:05`, for the recording times in the trail.
String readableDateTime(DateTime at) =>
    '${readableDate(at)}, ${_two(at.hour)}:${_two(at.minute)}';

/// Adds whole months, clamping to the end of the target month so that
/// 31 Jan + 1 month is 28 or 29 Feb rather than rolling into March.
///
/// Used only for showing where a defect-liability period the operator entered
/// would end. The period itself comes from their contract, not from this app.
DateTime addMonths(DateTime from, int months) {
  final totalMonths = from.month - 1 + months;
  final year = from.year + (totalMonths >= 0 ? totalMonths ~/ 12 : ((totalMonths - 11) ~/ 12));
  final month = totalMonths - (year - from.year) * 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, from.day < lastDay ? from.day : lastDay);
}
