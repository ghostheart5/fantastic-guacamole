import 'dart:async';

import 'package:fantastic_guacamole/app/app_root.dart';
import 'package:fantastic_guacamole/app/router/app_router.dart';
import 'package:fantastic_guacamole/app/router/route_guards.dart' as guards;
import 'package:fantastic_guacamole/app/router/route_paths.dart';
import 'package:fantastic_guacamole/data/models/auth_models.dart';
import 'package:fantastic_guacamole/data/services/contracts/auth_service_contract.dart';
import 'package:fantastic_guacamole/data/storage/secure_store.dart';
import 'package:fantastic_guacamole/data/storage/shared_prefs_service.dart';
import 'package:fantastic_guacamole/features/auth/ui/login_screen.dart';
import 'package:fantastic_guacamole/features/settings/ui/settings_screen.dart';
import 'package:fantastic_guacamole/state/providers/account_storage_scope_provider.dart';
import 'package:fantastic_guacamole/state/providers/auth_provider.dart';
import 'package:fantastic_guacamole/state/providers/auth_session_boundary_coordinator_provider.dart';
import 'package:fantastic_guacamole/state/providers/auth_session_boundary_provider.dart';
import 'package:fantastic_guacamole/state/providers/domain_usecase_providers.dart';
import 'package:fantastic_guacamole/state/providers/intelligence_provider.dart';
import 'package:fantastic_guacamole/state/providers/settings_ui_provider.dart';
import 'package:fantastic_guacamole/state/providers/storage_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_task_repository.dart';

/// Deletes a Google account through the real app root, router, account
/// boundary and settings screen. Signing out replaces the settings screen
/// before the delete call returns, which is how the outcome message was lost
/// on a phone, so the fake holds its result until that has happened.
void main() {
  // Without an endpoint, Settings offers support instead of in-app deletion.
  setUp(
    () => dotenv.loadFromString(
      envString:
          'CHRONOSPARK_SUPABASE_URL=https://example.test\n'
          'CHRONOSPARK_ACCOUNT_DELETE_ENDPOINT='
          'https://example.test/functions/v1/account-delete',
    ),
  );
  tearDown(dotenv.clean);

  for (final bool isSpanish in <bool>[false, true]) {
    for (final AccountDeletionResult result in <AccountDeletionResult>[
      const AccountDeletionResult.completed(),
      const AccountDeletionResult.pending(serverState: 'queued'),
    ]) {
      testWidgets(
        '${result.isCompleted ? 'completed' : 'pending'} deletion outcome is '
        'shown after sign-out (${isSpanish ? 'es' : 'en'})',
        (WidgetTester tester) =>
            _deleteAccount(tester, result: result, isSpanish: isSpanish),
        timeout: const Timeout(Duration(minutes: 2)),
      );
    }
  }
}

Future<void> _deleteAccount(
  WidgetTester tester, {
  required AccountDeletionResult result,
  required bool isSpanish,
}) async {
  String copy(String en, String es) => isSpanish ? es : en;

  tester.view.physicalSize = const Size(1080, 2460);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.localesTestValue = <Locale>[
    isSpanish ? const Locale('es', 'US') : const Locale('en', 'US'),
  ];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await SharedPrefsService.init();
  await SharedPrefsService.clear();

  final _DeletingAuthService auth = _DeletingAuthService(result);
  final SecureStore store = SecureStore(backend: InMemorySecureStoreBackend());
  await store.writeString('auth_boundary_account_marker_v1', _user.id);
  final ProviderContainer container = ProviderContainer(
    overrides: [
      authUserProvider.overrideWith((ref) => auth.authStateChanges()),
      authServiceProvider.overrideWithValue(auth),
      authRuntimeCoordinatorProvider.overrideWith(_ReadyAuthRuntime.new),
      secureStoreProvider.overrideWithValue(store),
      accountGoalStoragePreparationProvider.overrideWithValue(
        (scope, ownership) async {},
      ),
      sensitivePrefsStoreProvider.overrideWithValue(
        const SharedPrefsStoreAdapter(),
      ),
      domainTaskRepositoryProvider.overrideWithValue(FakeTaskRepository()),
      guards.onboardingWelcomeCompleteGuardProvider.overrideWithValue(true),
      guards.onboardingCompleteGuardProvider.overrideWithValue(true),
      localTimezoneRefresherProvider.overrideWithValue(() async {}),
    ],
  );
  bool containerDisposed = false;
  addTearDown(() async {
    if (!containerDisposed) container.dispose();
    await auth.close();
  });

  final Future<void> initialization = container
      .read(authSessionBoundaryCoordinatorProvider)
      .initialize();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AppRoot()),
  );
  bool initialized = false;
  unawaited(initialization.whenComplete(() => initialized = true));
  await _pumpUntil(
    tester,
    () =>
        initialized &&
        container.read(accountStorageScopeProvider).rawUserId == _user.id,
    'the test account to open',
  );

  container.read(appRouterProvider).go(RoutePaths.settings);
  await _settle(tester);
  expect(find.byType(SettingsScreen), findsOneWidget);

  await _tap(tester, find.text(copy('Data & account', 'Datos y cuenta')));
  await _tap(tester, find.text(copy('Delete Account', 'Eliminar cuenta')));
  expect(
    find.text(
      copy(
        'Delete account permanently?',
        '¿Eliminar la cuenta permanentemente?',
      ),
    ),
    findsOneWidget,
  );
  await _tap(tester, find.text(copy('Continue', 'Continuar')));
  final Finder confirmation = find.byType(AlertDialog);
  expect(confirmation, findsOneWidget);
  expect(
    find.descendant(of: confirmation, matching: find.byType(TextField)),
    findsNothing,
    reason: 'A Google account must not be asked for a password.',
  );
  expect(auth.deleteCalls, 0);
  await _tap(
    tester,
    find.descendant(
      of: confirmation,
      matching: find.widgetWithText(
        FilledButton,
        copy('Delete Account', 'Eliminar cuenta'),
      ),
    ),
  );
  expect(auth.deleteCalls, 1);

  await _pumpUntil(
    tester,
    () =>
        !container.read(authSessionBoundaryProvider).isTransitioning &&
        find.byType(LoginScreen).evaluate().isNotEmpty &&
        find.byType(SettingsScreen).evaluate().isEmpty,
    'sign-out to replace the settings screen',
  );
  auth.finishDeletion();
  await _settle(tester);

  final String message = accountDeletionOutcomeMessage(
    result,
    isSpanish: isSpanish,
  );
  expect(find.byType(LoginScreen), findsOneWidget);
  expect(
    find.text(message),
    findsOneWidget,
    reason: 'The sign-in screen must say what happened to the account.',
  );

  // It must not vanish on its own.
  await tester.pump(const Duration(seconds: 15));
  expect(find.text(message), findsOneWidget);

  await _tap(
    tester,
    find.byKey(const ValueKey<String>('account-deletion-outcome-dismiss')),
  );
  expect(find.text(message), findsNothing);
  expect(find.byType(LoginScreen), findsOneWidget);
  expect(tester.takeException(), isNull);

  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  containerDisposed = true;
}

/// The app has repeating animations, so pumpAndSettle would never finish.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

/// Account transitions include real storage I/O, which the widget test's
/// fake clock does not advance.
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() ready,
  String what,
) async {
  final Stopwatch deadline = Stopwatch()..start();
  while (deadline.elapsed < const Duration(seconds: 15)) {
    await tester.pump(const Duration(milliseconds: 20));
    if (ready()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  fail('Timed out waiting for $what.');
}

const User _user = User(
  id: 'google-account',
  email: 'google-account@example.test',
  emailVerified: true,
  appMetadata: <String, dynamic>{'provider': 'google'},
);

class _ReadyAuthRuntime extends AuthRuntimeCoordinator {
  _ReadyAuthRuntime(super.ref);

  @override
  Future<String?> initializeBackend({required bool isMockMode}) async => null;
}

class _DeletingAuthService implements AuthServiceContract {
  _DeletingAuthService(this._result);

  final AccountDeletionResult _result;
  final StreamController<User?> _changes = StreamController<User?>.broadcast();
  final Completer<void> _finish = Completer<void>();
  User? _current = _user;
  int deleteCalls = 0;

  void finishDeletion() => _finish.complete();

  Future<void> close() => _changes.close();

  @override
  User? get currentUser => _current;

  @override
  Stream<User?> authStateChanges() => Stream<User?>.multi((controller) {
    controller.add(_current);
    final StreamSubscription<User?> changes = _changes.stream.listen(
      controller.add,
    );
    controller.onCancel = changes.cancel;
  });

  @override
  Future<AccountDeletionResult> deleteCurrentAccount({
    required String password,
  }) async {
    deleteCalls++;
    expect(password, isEmpty);
    _current = null;
    _changes.add(null);
    await _finish.future;
    return _result;
  }

  @override
  Future<PendingAccountDeletionStatus?> readPendingAccountDeletion() async =>
      null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
