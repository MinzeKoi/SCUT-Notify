import 'package:flutter_test/flutter_test.dart';
import 'package:scut_notify/services/date_utils.dart';

void main() {
  group('parseDate', () {
    // ── yyyy-MM-dd 格式 ──
    test('解析 yyyy-MM-dd 格式', () {
      final d = parseDate('2026-07-20');
      expect(d, DateTime(2026, 7, 20));
    });

    test('解析 yyyy-MM-dd 格式（带前后空格）', () {
      final d = parseDate(' 2026-12-01 ');
      expect(d, DateTime(2026, 12, 1));
    });

    // ── MM.dd 格式（缺年份） ──
    test('解析 MM.dd 格式（当前年份）', () {
      final now = DateTime.now();
      // 当前月份是 8 月，"07.20" 的月份 7 ≤ 8，应为今年
      final d = parseDate('07.20');
      expect(d, isNotNull);
      expect(d!.month, 7);
      expect(d.day, 20);
      expect(d.year, now.month >= 7 ? now.year : now.year - 1);
    });

    test('解析 MM.dd 格式（跨年到去年）', () {
      final now = DateTime.now();
      // 如果现在是 8 月，"12.25" 的月份 12 > 8，应为去年
      final d = parseDate('12.25');
      expect(d, isNotNull);
      expect(d!.month, 12);
      expect(d.day, 25);
      if (now.month < 12) {
        expect(d.year, now.year - 1);
      } else {
        expect(d.year, now.year);
      }
    });

    // ── yyyy.MM.dd 格式 ──
    test('解析 yyyy.MM.dd 格式', () {
      final d = parseDate('2026.07.20');
      expect(d, DateTime(2026, 7, 20));
    });

    // ── null / 空字符串 ──
    test('parseDate(null) 返回 null', () {
      expect(parseDate(null), isNull);
    });

    test('parseDate(空字符串) 返回 null', () {
      expect(parseDate(''), isNull);
      expect(parseDate('   '), isNull);
    });

    // ── 无法解析的格式 ──
    test('无法解析的格式返回 null', () {
      expect(parseDate('not-a-date'), isNull);
      expect(parseDate('2026-13-01'), isNull); // 无效月份
      expect(parseDate('2026-02-30'), isNull); // 无效日期
    });
  });
}
