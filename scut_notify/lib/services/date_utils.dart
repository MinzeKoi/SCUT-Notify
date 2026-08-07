/// 日期解析工具
///
/// 支持格式：
/// - yyyy-MM-dd（电力学院爬取格式）
/// - yyyy.MM.dd
/// - MM.dd（本科生院 API 格式，缺年份，自动补年：月份 > 当月 → 去年）
///
/// 无法解析或为 null 时返回 null。
DateTime? parseDate(String? date) {
  if (date == null || date.trim().isEmpty) return null;

  final trimmed = date.trim();

  // yyyy-MM-dd
  final full = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  final fullMatch = full.firstMatch(trimmed);
  if (fullMatch != null) {
    final year = int.parse(fullMatch.group(1)!);
    final month = int.parse(fullMatch.group(2)!);
    final day = int.parse(fullMatch.group(3)!);
    final dt = DateTime(year, month, day);
    // 验证日期有效性（DateTime 构造函数会自动 clamping，手动校验）
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  // yyyy.MM.dd
  final dotFull = RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})$');
  final dotFullMatch = dotFull.firstMatch(trimmed);
  if (dotFullMatch != null) {
    final year = int.parse(dotFullMatch.group(1)!);
    final month = int.parse(dotFullMatch.group(2)!);
    final day = int.parse(dotFullMatch.group(3)!);
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  // MM.dd（缺年份）—— 月份 > 当前月视为去年
  final mmdd = RegExp(r'^(\d{2})\.(\d{2})$');
  final mmddMatch = mmdd.firstMatch(trimmed);
  if (mmddMatch != null) {
    final month = int.parse(mmddMatch.group(1)!);
    final day = int.parse(mmddMatch.group(2)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final now = DateTime.now();
    int year = now.year;
    if (month > now.month) year--;
    final dt = DateTime(year, month, day);
    // DateTime 可能自动 clamping 不合法日期（如 2月30日→3月2日）
    if (dt.month != month || dt.day != day) return null;
    return dt;
  }

  return null;
}
