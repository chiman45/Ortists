/// Small text formatters shared by the hiring screens. They mirror what the
/// website prints (`en-IN` dates and amounts) without needing the intl package.
library;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// 123456 → "1,23,456" (Indian grouping, like `toLocaleString("en-IN")`).
String groupInr(num amount) {
  final n = amount.round();
  final digits = n.abs().toString();
  if (digits.length <= 3) return n < 0 ? '-$digits' : digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${n < 0 ? '-' : ''}${parts.join(',')},$last3';
}

/// "₹1,23,456"
String inr(num amount) => '₹${groupInr(amount)}';

/// "11 Dec 2026"
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// "11 Dec"
String dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "3:05 PM"
String clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "812 B", "4.2 KB", "1.3 MB"
String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// "Just now", "3 hours ago", "Yesterday", "4 days ago" (the Commissions list).
String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inDays > 1) return '${diff.inDays} days ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inHours > 0) return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
  return 'Just now';
}

/// A stored deadline as a date, or null when it is free text ("end of March").
/// Date-only values are read as UTC midnight, the same as the website.
DateTime? parseDeadline(String? deadline) {
  if (deadline == null || !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(deadline)) return null;
  final d = DateTime.tryParse(deadline);
  if (d == null) return null;
  return deadline.length == 10 ? DateTime.utc(d.year, d.month, d.day) : d;
}

/// Whole days from now until [deadline] (negative once it has passed).
int? daysUntil(String? deadline) {
  final d = parseDeadline(deadline);
  if (d == null) return null;
  return (d.difference(DateTime.now()).inMilliseconds / Duration.millisecondsPerDay).ceil();
}

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
