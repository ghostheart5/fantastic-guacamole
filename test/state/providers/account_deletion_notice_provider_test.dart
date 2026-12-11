import 'package:fantastic_guacamole/state/providers/account_deletion_notice_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deletion notice survives until taken once', () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final AccountDeletionNotice notice = container.read(
      accountDeletionNoticeProvider.notifier,
    );

    expect(container.read(accountDeletionNoticeProvider), isNull);
    notice.publish('  Account deletion completed.  ');
    expect(
      container.read(accountDeletionNoticeProvider),
      'Account deletion completed.',
    );
    expect(notice.take(), 'Account deletion completed.');
    expect(container.read(accountDeletionNoticeProvider), isNull);
    expect(notice.take(), isNull);
  });

  test('blank deletion notice is ignored', () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(accountDeletionNoticeProvider.notifier).publish('   ');
    expect(container.read(accountDeletionNoticeProvider), isNull);
  });
}
