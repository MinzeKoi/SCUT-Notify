import 'package:flutter_test/flutter_test.dart';
import 'package:scut_notify/services/fetch_service.dart';

void main() {
  late FetchService fetchService;

  setUp(() {
    fetchService = FetchService();
  });

  test('fetchNews 不应抛异常，始终返回 List', () async {
    // 此测试验证即使网络不可用也不会崩溃
    final items = await fetchService.fetchNews();
    expect(items, isA<List>());
  });
}
