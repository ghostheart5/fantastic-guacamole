import 'package:fantastic_guacamole/data/models/auth_models.dart';
import 'package:fantastic_guacamole/features/auth/ui/account_deletion_notice_banner.dart';
import 'package:fantastic_guacamole/features/settings/ui/settings_screen.dart';
import 'package:fantastic_guacamole/state/providers/account_deletion_notice_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ProviderContainer> _pumpBanners(WidgetTester tester) async {
  final ProviderContainer container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              // Two sign-in screens can exist briefly during sign-out; both
              // must be able to show the same outcome.
              AccountDeletionNoticeBanner(),
              AccountDeletionNoticeBanner(),
            ],
          ),
        ),
      ),
    ),
  );
  return container;
}

void main() {
  final Map<String, AccountDeletionResult> outcomes =
      <String, AccountDeletionResult>{
        'completed': const AccountDeletionResult.completed(),
        'pending': const AccountDeletionResult.pending(serverState: 'queued'),
      };

  for (final MapEntry<String, AccountDeletionResult> outcome
      in outcomes.entries) {
    for (final bool isSpanish in <bool>[false, true]) {
      testWidgets('shows ${outcome.key} deletion outcome '
          '(${isSpanish ? 'es' : 'en'}) until OK', (WidgetTester tester) async {
        final ProviderContainer container = await _pumpBanners(tester);
        expect(
          find.byKey(const ValueKey('account-deletion-outcome-banner')),
          findsNothing,
        );

        final String message = accountDeletionOutcomeMessage(
          outcome.value,
          isSpanish: isSpanish,
        );
        container.read(accountDeletionNoticeProvider.notifier).publish(message);
        await tester.pump();

        expect(find.text(message), findsNWidgets(2));

        await tester.tap(
          find.byKey(const ValueKey('account-deletion-outcome-dismiss')).first,
        );
        await tester.pump();

        expect(find.text(message), findsNothing);
        expect(container.read(accountDeletionNoticeProvider), isNull);
      });
    }
  }
}
