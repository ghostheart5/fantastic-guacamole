import 'package:fantastic_guacamole/state/providers/account_deletion_notice_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deletion notice stays until dismissed', () {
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
    // Reading it again (for example from a second sign-in screen) keeps it.
    expect(
      container.read(accountDeletionNoticeProvider),
      'Account deletion completed.',
    );
    notice.dismiss();
    expect(container.read(accountDeletionNoticeProvider), isNull);
  });

  test('blank deletion notice is ignored', () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(accountDeletionNoticeProvider.notifier).publish('   ');
    expect(container.read(accountDeletionNoticeProvider), isNull);
  });
}
