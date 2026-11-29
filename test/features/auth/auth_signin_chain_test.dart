import 'dart:async';

import 'package:fantastic_guacamole/core/storage/account_storage_scope.dart';
import 'package:fantastic_guacamole/data/models/auth_models.dart';
import 'package:fantastic_guacamole/data/services/contracts/auth_service_contract.dart';
import 'package:fantastic_guacamole/data/services/contracts/password_recovery_auth.dart';
import 'package:fantastic_guacamole/features/auth/screens/auth_gate.dart';
import 'package:fantastic_guacamole/state/providers/account_storage_scope_provider.dart';
import 'package:fantastic_guacamole/state/providers/auth_provider.dart';
import 'package:fantastic_guacamole/state/providers/intelligence_provider.dart';
import 'package:fantastic_guacamole/state/state/intelligence_state.dart';
import 'package:fantastic_guacamole/ui/widgets/smart_pressable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:fantastic_guacamole/l10n/chronospark_localizations.dart';

/// The real sign-in chain — credentials to signIn to an auth-state emission to
/// the app rendering — had no coverage. Only the mock-login shortcut was
/// tested, which bypasses the auth service entirely, so a regression in the
/// gate's response to a genuine sign-in would not have been caught.
///
/// These drive the contract rather than a backend, so nothing here touches
/// Firebase or Supabase configuration.
void main() {
  testWidgets('Spanish backend failure and retry controls are localized', (
    tester,
  ) async {
    final service = _FakeAuthService();
    addTearDown(service.dispose);
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(service),
          intelligenceStateProvider.overrideWithValue(
            _configuredIntelligenceState,
          ),
        ],
        child: MaterialApp(
          locale: const Locale('es'),
          supportedLocales: ChronoSparkLocalizations.supportedLocales,
          localizationsDelegates: const [
            ChronoSparkLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: AuthGate(
            initializeBackend: () async {
              attempts++;
              return 'Sign-in services are temporarily unavailable.';
            },
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(attempts, 3);
    expect(find.text('Inicio de sesión no disponible'), findsOneWidget);
    expect(
      find.text('El inicio de sesión no está disponible temporalmente.'),
      findsOneWidget,
    );
    final retry = find.text('Reintentar inicio de sesión');
    expect(retry, findsOneWidget);
    expect(find.text('Sign-in services unavailable'), findsNothing);
    await tester.tap(retry);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(attempts, 6);
    expect(find.text('Reintentar inicio de sesión'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed backend initialization has a working retry action', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);
    int backendAttempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(service),
          intelligenceStateProvider.overrideWithValue(
            _configuredIntelligenceState,
          ),
        ],
        child: MaterialApp(
          home: AuthGate(
            initializeBackend: () async {
              backendAttempts += 1;
              return backendAttempts <= 3
                  ? 'Sign-in services are temporarily unavailable.'
                  : null;
            },
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.text('Sign-in services unavailable'), findsOneWidget);
    expect(find.text('Retry sign-in services'), findsOneWidget);
    expect(backendAttempts, 3);

    await tester.tap(find.text('Retry sign-in services'));
    await tester.pump();
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(backendAttempts, 4);
    expect(find.text('Sign in'), findsOneWidget);
  });

  Future<void> pumpGate(
    WidgetTester tester,
    AuthServiceContract service,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountStorageScopeProvider.overrideWithValue(
            AccountStorageScope.authenticated('user-1'),
          ),
        ],
        child: MaterialApp(
          home: AuthGate(
            authService: service,
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> enterLoginCredentials(
    WidgetTester tester, {
    required String email,
    required String password,
  }) async {
    final Finder emailField = find.descendant(
      of: find.byKey(const ValueKey('login-email-field')),
      matching: find.byType(TextField),
    );
    final Finder passwordField = find.descendant(
      of: find.byKey(const ValueKey('login-password-field')),
      matching: find.byType(TextField),
    );
    await tester.enterText(emailField, email);
    await tester.enterText(passwordField, password);
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('Sign in'));
    await tester.pump();
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  testWidgets('a signed-out user is held at the login surface', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);

    expect(find.text('APP_READY'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('TESTER ACCESS'), findsNothing);
  });

  testWidgets('regular login leaves normal Back behavior enabled', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);

    final PopScope<Object?> backScope = tester.widget<PopScope<Object?>>(
      find.byType(PopScope<Object?>),
    );
    expect(backScope.canPop, isTrue);
  });

  testWidgets('a successful sign-in admits the user to the app', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountStorageScopeProvider.overrideWith(
            (Ref ref) => ref.watch(_mutableAccountScopeProvider),
          ),
        ],
        child: MaterialApp(
          home: AuthGate(
            authService: service,
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('APP_READY'), findsNothing);

    // The gate renders from the auth-state stream, not from the return value
    // of signIn. The verified user must still wait for matching account
    // storage before the application surface can mount.
    await service.signIn(email: 'user@chronospark.app', password: 'Correct1!');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(service.signInCalls, 1);
    expect(find.text('APP_READY'), findsNothing);

    tester
        .container()
        .read(_mutableAccountScopeProvider.notifier)
        .authenticate('user-1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('APP_READY'), findsOneWidget);
  });

  testWidgets('verified recovery keeps a signed-in user out of the app', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);
    await service.signIn(email: 'user@chronospark.app', password: 'Correct1!');
    await tester.pump();
    service.beginPasswordRecovery();
    await tester.pump();

    expect(find.text('APP_READY'), findsNothing);
    expect(find.text('Recovery link accepted'), findsOneWidget);
    expect(find.text('Choose a new password'), findsOneWidget);

    service.clearPasswordRecovery();
    await tester.pump();
    expect(find.text('APP_READY'), findsOneWidget);
  });

  testWidgets('a rejected sign-in leaves the user signed out', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService(
      failWith: 'wrong-password',
    );
    addTearDown(service.dispose);

    await pumpGate(tester, service);

    await expectLater(
      service.signIn(email: 'user@chronospark.app', password: 'nope'),
      throwsA(isA<FirebaseAuthException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('APP_READY'),
      findsNothing,
      reason: 'A failed sign-in must never admit the user.',
    );
  });

  testWidgets('signing out returns the user to the login surface', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);
    await service.signIn(email: 'user@chronospark.app', password: 'Correct1!');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('APP_READY'), findsOneWidget);

    await service.signOut();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('APP_READY'),
      findsNothing,
      reason: 'Session teardown must revoke access to the app surface.',
    );
  });

  // L-27: the auth-state StreamBuilder's error branch was implemented but
  // untested — a backend hiccup on the stream itself must fail closed rather
  // than admit the user or crash the widget tree.
  testWidgets('an auth-state stream error is shown, not the app surface', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);
    expect(find.text('APP_READY'), findsNothing);

    service.emitStreamError('network-request-failed');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('APP_READY'), findsNothing);
    expect(find.text('Authentication unavailable'), findsOneWidget);
  });

  testWidgets('toggling sign-up mode swaps the primary action and title', (
    WidgetTester tester,
  ) async {
    // Sign-up mode is only reachable when mock login is disabled — allowSignUp
    // is wired to !enableMockLogin (auth_gate.dart:435).
    //
    // The login form sits in a SingleChildScrollView and the toggle link is
    // below the fold at the default 800x600 test viewport; ensureVisible()
    // doesn't bring it fully into view there (same landmine worked around in
    // nexus_navigation_test.dart), so use a tall surface instead so the whole
    // form renders without needing to scroll.
    tester.platformDispatcher.views.first
      ..physicalSize = const Size(800, 1400)
      ..devicePixelRatio = 1.0;
    addTearDown(() {
      tester.platformDispatcher.views.first
        ..resetPhysicalSize()
        ..resetDevicePixelRatio();
    });

    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AuthGate(
            authService: service,
            enableMockLogin: false,
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );
    await tester.pump();
    // The form's 720ms entrance animation slides it up from below; settle it
    // fully before locating "Create Account". Pump in small increments so the
    // SlideTransition's paint/hit-test transform converges frame-by-frame
    // rather than jumping straight to the end value in one large tick.
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Your account'), findsOneWidget);

    await tester.tap(find.text('Create Account'));
    await tester.pump();

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('New here?'), findsOneWidget);

    await tester.tap(find.text('Switch to Login'));
    await tester.pump();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Your account'), findsOneWidget);
  });

  testWidgets('signup does not request a duplicate confirmation email', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeAuthService(confirmSignupByEmail: true);
    addTearDown(service.dispose);
    await pumpGate(tester, service);
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final toggle = find.text('Create Account');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('login-email-field')),
      'qa@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password-field')),
      'TestPassword123',
    );
    final submit = find.text('Create account');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.signUpCalls, 1);
    expect(service.verificationResendCalls, 0);
    expect(service.currentUser, isNull);
  });

  testWidgets('forgot password sends a reset for a valid email', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService();
    addTearDown(service.dispose);

    await pumpGate(tester, service);

    await tester.enterText(
      find.byKey(const ValueKey('login-email-field')),
      'user@chronospark.app',
    );
    await tester.tap(find.text('Forgot Password?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(service.passwordResetCalls, <String>['user@chronospark.app']);
    expect(find.text('Password reset link sent.'), findsOneWidget);
  });

  testWidgets(
    'forgot password rejects an invalid email without a network call',
    (WidgetTester tester) async {
      final _FakeAuthService service = _FakeAuthService();
      addTearDown(service.dispose);

      await pumpGate(tester, service);

      await tester.enterText(
        find.byKey(const ValueKey('login-email-field')),
        'not-an-email',
      );
      await tester.tap(find.text('Forgot Password?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(service.passwordResetCalls, isEmpty);
      expect(
        find.text('Enter your account email, then tap Forgot Password? again.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'QA secondary tester access opens its isolated profile without credentials',
    (WidgetTester tester) async {
      tester.platformDispatcher.views.first
        ..physicalSize = const Size(800, 1400)
        ..devicePixelRatio = 1.0;
      addTearDown(() {
        tester.platformDispatcher.views.first
          ..resetPhysicalSize()
          ..resetDevicePixelRatio();
      });

      final _FakeAuthService service = _FakeAuthService(
        failWith: 'network-request-failed',
      );
      addTearDown(service.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountStorageScopeProvider.overrideWith(
              (Ref ref) => ref.watch(_mutableAccountScopeProvider),
            ),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: service,
              enableMockLogin: true,
              child: const Scaffold(body: Text('APP_READY')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('Mock login:'), findsNothing);
      expect(
        find.text('QA tester build uses an isolated local test profile.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('qa-tester-access-button')),
        findsOneWidget,
      );
      final Finder testerAccess = find.byKey(
        const ValueKey<String>('qa-secondary-tester-access-button'),
      );
      expect(testerAccess, findsOneWidget);
      tester.widget<SmartPressable>(testerAccess).onTap();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(service.signInCalls, 0);
      expect(find.text('APP_READY'), findsNothing);

      tester
          .container()
          .read(_mutableAccountScopeProvider.notifier)
          .authenticate(secondaryQaAccountId);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('APP_READY'), findsOneWidget);
    },
  );

  testWidgets('email submission in QA never bypasses the auth service', (
    WidgetTester tester,
  ) async {
    final _FakeAuthService service = _FakeAuthService(
      failWith: 'wrong-password',
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AuthGate(
            authService: service,
            enableMockLogin: true,
            child: const Scaffold(body: Text('APP_READY')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await enterLoginCredentials(
      tester,
      email: 'qa-tester@chronospark.app',
      password: 'ordinary-password',
    );

    expect(service.signInCalls, 1);
    expect(find.text('APP_READY'), findsNothing);
  });

  testWidgets(
    'Google/GitHub sign-in buttons are hidden behind the mock-login hint',
    (WidgetTester tester) async {
      final _FakeAuthService service = _FakeAuthService();
      addTearDown(service.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: AuthGate(
              authService: service,
              enableMockLogin: true,
              child: const Scaffold(body: Text('APP_READY')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Continue with GitHub'), findsNothing);
      expect(find.textContaining('TESTER ACCESS'), findsOneWidget);
    },
  );

  testWidgets(
    'Google/GitHub sign-in buttons render once mock login is disabled',
    (WidgetTester tester) async {
      final _FakeAuthService service = _FakeAuthService();
      addTearDown(service.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: AuthGate(
              authService: service,
              enableMockLogin: false,
              child: const Scaffold(body: Text('APP_READY')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with GitHub'), findsOneWidget);
    },
  );
}

final NotifierProvider<_MutableAccountScopeNotifier, AccountStorageScope>
_mutableAccountScopeProvider =
    NotifierProvider<_MutableAccountScopeNotifier, AccountStorageScope>(
      _MutableAccountScopeNotifier.new,
    );

class _MutableAccountScopeNotifier extends Notifier<AccountStorageScope> {
  @override
  AccountStorageScope build() => const AccountStorageScope.signedOut();

  void authenticate(String userId) {
    state = AccountStorageScope.authenticated(userId);
  }
}

const IntelligenceState _configuredIntelligenceState = IntelligenceState(
  environment: EnvironmentState(
    appName: 'ChronoSpark',
    appFlavor: 'test',
    isProduction: false,
    isSupabaseConfigured: true,
  ),
  flags: FeatureFlagsState(
    verboseLogs: false,
    analyticsEnabled: false,
    mockMode: false,
    mockLoginEnabled: false,
    paywallDisabled: true,
    testerFullAccess: false,
  ),
  auth: AuthStateSnapshot(hasMockSignIn: false, hasAuthenticatedUser: false),
  mockLogin: MockLoginConfigState(email: '', password: ''),
);

/// Drives the auth-state stream the way a real backend would: sign-in and
/// sign-out push emissions rather than the gate polling for a user.
class _FakeAuthService implements AuthServiceContract, PasswordRecoveryAuth {
  _FakeAuthService({this.failWith, this.confirmSignupByEmail = false});

  final String? failWith;
  final bool confirmSignupByEmail;
  final StreamController<User?> _authState =
      StreamController<User?>.broadcast();
  final StreamController<PasswordRecoveryState> _recoveryState =
      StreamController<PasswordRecoveryState>.broadcast();
  PasswordRecoveryState _recovery = const PasswordRecoveryState.inactive();

  User? _current;
  int signInCalls = 0;
  int signUpCalls = 0;
  int verificationResendCalls = 0;
  final List<String> passwordResetCalls = <String>[];

  void dispose() {
    unawaited(_authState.close());
    unawaited(_recoveryState.close());
  }

  void beginPasswordRecovery() {
    _recovery = const PasswordRecoveryState.pending('user-1', 1);
    _recoveryState.add(_recovery);
  }

  void clearPasswordRecovery() {
    _recovery = const PasswordRecoveryState.inactive();
    _recoveryState.add(_recovery);
  }

  @override
  PasswordRecoveryState get passwordRecoveryState => _recovery;

  @override
  Stream<PasswordRecoveryState> get passwordRecoveryChanges =>
      _recoveryState.stream;

  @override
  Future<void> completePasswordRecovery({required String newPassword}) async {
    clearPasswordRecovery();
  }

  @override
  Future<void> cancelPasswordRecovery() async {
    clearPasswordRecovery();
  }

  void emitStreamError(Object error) => _authState.addError(error);

  @override
  Stream<User?> authStateChanges() async* {
    yield _current;
    yield* _authState.stream;
  }

  @override
  User? get currentUser => _current;

  @override
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    final String? code = failWith;
    if (code != null) {
      throw FirebaseAuthException(code: code);
    }
    _current = User(id: 'user-1', email: email, emailVerified: true);
    _authState.add(_current);
    return UserCredential(user: _current);
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _authState.add(null);
  }

  @override
  Future<UserCredential> signUp({
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    if (!confirmSignupByEmail) return signIn(email: email, password: password);
    return UserCredential(
      user: User(id: 'pending-signup', email: email, emailVerified: false),
    );
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _current == null ? null : 'token';

  @override
  Future<AccountDeletionResult> deleteCurrentAccount({
    required String password,
  }) async {
    await signOut();
    return const AccountDeletionResult.completed();
  }

  @override
  Future<PendingAccountDeletionStatus?> readPendingAccountDeletion() async =>
      null;

  @override
  Future<AccountDeletionResult?> refreshPendingAccountDeletion() async => null;

  @override
  Future<void> forgetPendingAccountDeletion() async {}

  @override
  Future<User?> reloadCurrentUser() async => _current;

  @override
  Future<void> sendEmailVerification() async {
    verificationResendCalls++;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    passwordResetCalls.add(email);
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {}

  @override
  Future<UserCredential> signInWithGoogle() =>
      throw UnimplementedError('Not exercised by the credential chain');

  @override
  Future<UserCredential> signInWithGitHub() =>
      throw UnimplementedError('Not exercised by the credential chain');
}
