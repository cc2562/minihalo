String formatCompactCount(int? value) {
  if (value == null) return '-';
  if (value.abs() < 10000) return '$value';
  if (value.abs() < 100000000) {
    final text = (value / 10000).toStringAsFixed(value.abs() >= 100000 ? 0 : 1);
    return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}万';
  }
  final text = (value / 100000000).toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}亿';
}

String formatRelativeTime(DateTime? value, {DateTime? now}) {
  if (value == null) return '-';
  final local = value.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final diff = current.difference(local);
  if (diff.isNegative || diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inHours < 48) return '昨天';
  if (diff.inDays < 7) return '${diff.inDays} 天前';

  String two(int number) => number.toString().padLeft(2, '0');
  if (local.year == current.year) {
    return '${two(local.month)}-${two(local.day)}';
  }
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}
