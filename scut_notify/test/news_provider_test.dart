import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scut_notify/providers/news_provider.dart';

void main() {
  test('NewsNotifier 初始状态为 loading', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final state = container.read(newsProvider);
    expect(state, isA<AsyncLoading>());
  });
}
