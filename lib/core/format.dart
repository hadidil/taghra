String _two(int n) => n.toString().padLeft(2, '0');

String formatDateTime(DateTime d) {
  final l = d.toLocal();
  return '${_two(l.day)}/${_two(l.month)}/${l.year} ${_two(l.hour)}:${_two(l.minute)}';
}

String formatDate(DateTime d) {
  final l = d.toLocal();
  return '${_two(l.day)}/${_two(l.month)}/${l.year}';
}

/// "today", "1 day ago", "12 days ago".
String agoText(DateTime from, DateTime now) {
  final f = from.toLocal();
  final n = now.toLocal();
  final days = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(f.year, f.month, f.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return '1 day ago';
  return '$days days ago';
}
