import 'package:fantastic_guacamole/data/storage/shared_prefs_service.dart';
import 'package:fantastic_guacamole/core/storage/account_storage_scope.dart';
import 'package:fantastic_guacamole/state/providers/storage_providers.dart';
import 'package:fantastic_guacamole/data/storage/secure_store.dart';
import 'package:fantastic_guacamole/domain/entities/creator_handshake.dart';
import 'package:fantastic_guacamole/domain/entities/goal_entity.dart';
import 'package:fantastic_guacamole/domain/entities/habit_entity.dart';
import 'package:fantastic_guacamole/domain/entities/note_entity.dart';
import 'package:fantastic_guacamole/domain/entities/person_context.dart';
import 'package:fantastic_guacamole/domain/entities/planner_v2_response.dart';
import 'package:fantastic_guacamole/domain/entities/recurrence_rule.dart';
import 'package:fantastic_guacamole/domain/entities/task_entity.dart';
import 'package:fantastic_guacamole/domain/interfaces/i_goal_repository.dart';
import 'package:fantastic_guacamole/domain/interfaces/i_habit_repository.dart';
import 'package:fantastic_guacamole/domain/interfaces/i_note_repository.dart';
import 'package:fantastic_guacamole/domain/interfaces/i_task_repository.dart';
import 'package:fantastic_guacamole/features/creator/ui/creator_screen.dart';
import 'package:fantastic_guacamole/l10n/chronospark_localizations.dart';
import 'package:fantastic_guacamole/state/controllers/app_flow_controller.dart';
import 'package:fantastic_guacamole/state/models/creator_form_data.dart';
import 'package:fantastic_guacamole/state/providers/account_storage_scope_provider.dart';
import 'package:fantastic_guacamole/state/providers/creator_handshake_provider.dart';
import 'package:fantastic_guacamole/state/providers/creator_draft_provider.dart';
import 'package:fantastic_guacamole/state/providers/domain_usecase_providers.dart';
import 'package:fantastic_guacamole/state/providers/person_context_provider.dart';
import 'package:fantastic_guacamole/tutorial/adaptive_guidance.dart';
import 'package:fantastic_guacamole/tutorial/first_run_tutorial_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Planner duration survives form, review, and confirmed save', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _ScreenTaskRepository();
    final container = ProviderContainer(
      overrides: [
        // Keep Person Context storage deterministic; no platform channel in a widget test.
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('planner-duration-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(repository),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(adaptiveGuidanceProvider.future);
    await container
        .read(adaptiveGuidanceProvider.notifier)
        .record(GuidanceMilestone.firstItem);
    await container
        .read(adaptiveGuidanceProvider.notifier)
        .record(GuidanceMilestone.firstSchedule);
    // Finished first-run guidance: without the Timeline review, the core
    // guide is still active and Creator correctly runs its guided form.
    await container
        .read(adaptiveGuidanceProvider.notifier)
        .record(GuidanceMilestone.firstTimelineReview);
    container
        .read(creatorDraftPreviewProvider.notifier)
        .stage(
          CreatorDraftPreview.fromPlannerOption(
            const PlannerOption(
              kind: PlannerOptionKind.bestFit,
              title: 'Twenty minute Planner task',
              description: 'Preserve the reviewed estimate.',
              estimatedMinutes: 20,
              tradeoff: 'One bounded action.',
            ),
          ),
        );
    Widget previewApp(Locale locale) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        supportedLocales: ChronoSparkLocalizations.supportedLocales,
        localizationsDelegates: const [
          ChronoSparkLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const CreatorScreen(),
      ),
    );
    await tester.pumpWidget(previewApp(const Locale('en')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('BEST-FIT · 20 min'), findsOneWidget);
    expect(find.textContaining('bestFit'), findsNothing);
    await tester.pumpWidget(previewApp(const Locale('es')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('MÁS ADECUADO · 20 min'), findsOneWidget);
    expect(find.text('Añadir algo'), findsOneWidget);
    expect(find.byTooltip('Volver a Hoy'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('Gestionar hábitos'), findsOneWidget);
    expect(find.text('Borrador sugerido'), findsOneWidget);
    expect(find.text('Revisar antes de guardar'), findsOneWidget);
    expect(find.text('Vincular a una meta (opcional)'), findsNothing);
    expect(find.text('¿Cuánto tiempo?'), findsNothing);
    expect(find.text('Manage Daily Rhythms'), findsNothing);
    expect(repository.saveCalls, 0);
    await tester.pumpWidget(previewApp(const Locale('en')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('creator-task-options')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final estimate = tester.widget<DropdownButton<Duration>>(
      find.byKey(const Key('creator-task-estimate')),
    );
    expect(estimate.value, const Duration(minutes: 20));
    expect(repository.saveCalls, 0);
    await tester.ensureVisible(find.text('Review before saving'));
    await tester.tap(find.text('Review before saving'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.textContaining('Estimated duration: 20 minutes'),
      findsOneWidget,
    );
    expect(repository.saveCalls, 0);
    final confirm = find.byKey(const Key('creator-confirm-selected'));
    final bindingBeforeLocaleChange = container
        .read(creatorHandshakeProvider)
        .token;
    await tester.pumpWidget(previewApp(const Locale('es', 'MX')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('¿Quieres guardar?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('creator-confirm-selected')),
        matching: find.text('Guardar tarea'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Duración estimada: 20 minutos'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Título: Twenty minute Planner task'),
      findsOneWidget,
    );
    expect(
      find.text('Revisa el cambio seleccionado. Aún no se ha guardado nada.'),
      findsOneWidget,
    );
    expect(
      container.read(creatorHandshakeProvider).token,
      same(bindingBeforeLocaleChange),
    );
    expect(repository.saveCalls, 0);
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      repository.tasks.values.single.estimatedDuration,
      const Duration(minutes: 20),
    );
    expect(repository.saveCalls, 1);
    expect(repository.tasks.values.single.title, 'Twenty minute Planner task');
    expect(find.text('Guardado'), findsOneWidget);
    expect(find.text('Tarea: Twenty minute Planner task'), findsOneWidget);
    expect(find.text('Ver tareas guardadas'), findsOneWidget);
    expect(
      find.text('Se guardó una sola vez a partir de tu confirmación.'),
      findsOneWidget,
    );
    expect(find.text('1 cambio guardado.'), findsOneWidget);
    final undo = find.byKey(const Key('creator-undo-confirmed'));
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.deleteCalls, 1);
    expect(find.text('Guardado deshecho'), findsOneWidget);
    expect(find.text('1 cambio deshecho.'), findsOneWidget);
    expect(
      find.text(
        'Creación deshecha. Repetir esta solicitud no volverá a modificar los datos.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Creator shows bound diff, confirms once, and exposes undo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final _ScreenTaskRepository repository = _ScreenTaskRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        // Keep Person Context storage deterministic; no platform channel in a widget test.
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('creator-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(repository),
        domainGoalRepositoryProvider.overrideWithValue(
          _ScreenGoalRepository([
            GoalEntity(
              id: 'internal-goal-identity',
              title: 'Verify release workflows',
              createdAt: DateTime.utc(2026, 8, 20),
            ),
          ]),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
        creatorHandshakeClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 8, 20, 20),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: const CreatorFormData(
            title: 'Ship one verified change',
            description: 'The exact before and after must be visible.',
            type: 'Task',
            priority: 4,
            goalId: 'internal-goal-identity',
          ),
          source: CreatorHandshakeSource.smartPlanner,
        );
    expect(repository.saveCalls, 0);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Ready to save?'), findsOneWidget);
    expect(
      find.textContaining(
        'Check the selected change below. Confirm to save it.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Account binding'), findsNothing);
    expect(find.textContaining('Domain version'), findsNothing);
    expect(find.textContaining('Displayed diff'), findsNothing);
    expect(
      find.textContaining('Active goal: Verify release workflows'),
      findsOneWidget,
    );
    expect(find.textContaining('internal-goal-identity'), findsNothing);
    expect(
      find.textContaining('Title: Ship one verified change'),
      findsOneWidget,
    );
    expect(repository.saveCalls, 0);

    final Finder confirm = find.byKey(const Key('creator-confirm-selected'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repository.saveCalls, 1);
    expect(find.text('Saved'), findsOneWidget);
    expect(repository.tasks.values.single.goalId, 'internal-goal-identity');
    expect(find.text('Task: Ship one verified change'), findsOneWidget);
    expect(find.textContaining('Confirmation:'), findsNothing);
    expect(find.textContaining('Result version:'), findsNothing);
    expect(find.text('Saved.'), findsOneWidget);
    expect(find.text('Undo save'), findsOneWidget);
    // This task has no date: the result must open the account Library, where
    // the actual saved record appears, rather than an empty Timeline window.
    expect(find.text('Browse saved tasks'), findsOneWidget);
    final Finder savedResult = find.byKey(
      const Key('creator-open-saved-result'),
    );
    await tester.ensureVisible(savedResult);
    await tester.tap(savedResult);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Ship one verified change'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder undo = find.byKey(const Key('creator-undo-confirmed'));
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repository.deleteCalls, 1);
    expect(find.text('Save undone'), findsOneWidget);
    expect(find.text('Task: Ship one verified change'), findsOneWidget);
    container.read(creatorHandshakeProvider.notifier).clearResult();
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: CreatorFormData(
            title: 'Dated next move',
            type: 'Task',
            priority: 3,
            scheduledFor: DateTime.utc(2026, 8, 21, 9),
          ),
        );
    await tester.pump();
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Open schedule'), findsOneWidget);
    expect(find.text('Browse saved tasks'), findsNothing);
    container
        .read(creatorDraftPreviewProvider.notifier)
        .stage(
          CreatorDraftPreview.fromPlannerOption(
            const PlannerOption(
              kind: PlannerOptionKind.bestFit,
              title: 'A different unsaved plan',
              description: 'Keep this draft separate from the prior receipt.',
              estimatedMinutes: 10,
              tradeoff: 'One small step.',
            ),
          ),
        );
    await tester.pump();
    expect(find.text('Suggested draft'), findsOneWidget);
    expect(find.byKey(const Key('creator-handshake-result')), findsNothing);
    expect(find.text('Undo save'), findsNothing);
    expect(repository.saveCalls, 2);
  });

  testWidgets('operation can be deselected and confirmation becomes disabled', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _ScreenTaskRepository repository = _ScreenTaskRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        // Keep Person Context storage deterministic; no platform channel in a widget test.
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('creator-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(repository),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: const CreatorFormData(
            title: 'Optional operation',
            type: 'Task',
            priority: 3,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    final ElevatedButton confirm = tester.widget<ElevatedButton>(
      find.byKey(const Key('creator-confirm-selected')),
    );
    expect(confirm.onPressed, isNull);
    expect(find.textContaining('Select a change to save.'), findsOneWidget);
    expect(repository.saveCalls, 0);
  });

  testWidgets('bound review evidence is visible before confirmation', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final DateTime now = DateTime.utc(2026, 8, 20, 20);
    final AccountStorageScope accountScope = AccountStorageScope.authenticated(
      'creator-evidence-screen-test',
    );
    final _ScreenTaskRepository repository = _ScreenTaskRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        // Keep Person Context storage deterministic; no platform channel in a widget test.
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(accountScope),
        domainTaskRepositoryProvider.overrideWithValue(repository),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
        creatorHandshakeClockProvider.overrideWithValue(() => now),
        personContextForSurfaceProvider(
          _creatorPersonContextRequest,
        ).overrideWith(
          (Ref ref) => PersonContextView(
            accountScopeId: accountScope.v2Namespace!,
            surface: PersonContextSurface.creator,
            purposes: operationalPersonContextPurposes,
            observedAt: now,
            signals: <PersonContextSignal>[
              PersonContextSignal(
                id: 'current-capacity',
                kind: PersonContextKind.presentCapacity,
                value: '10 minutes available today',
                source: PersonContextSource.userAuthored,
                consent: PersonContextConsent.granted,
                consentedAt: now.subtract(const Duration(hours: 1)),
                purpose: PersonContextPurpose.decisionSupport,
                surfaceScopes: const <PersonContextSurface>{
                  PersonContextSurface.creator,
                },
                recordedAt: now.subtract(const Duration(hours: 1)),
                freshUntil: now.add(const Duration(hours: 12)),
                expiresAt: now.add(const Duration(days: 1)),
                exportBehavior: PersonContextExportBehavior.include,
                deletionBehavior: PersonContextDeletionBehavior.userRemovable,
              ),
            ],
            unknownKinds: PersonContextKind.values.toSet()
              ..remove(PersonContextKind.presentCapacity),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: const CreatorFormData(
            title: 'Review the bounded evidence',
            type: 'Task',
            priority: 3,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Check against your preferences'), findsOneWidget);
    expect(
      find.text(
        'We checked details you shared. The draft is unchanged. Review any conflicts before confirming.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('presentCapacity: 10 minutes available today'),
      findsOneWidget,
    );
    expect(find.textContaining('not silently rewritten'), findsOneWidget);
    expect(
      find.textContaining('exceeds the fresh user-reported'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('creator-confirm-selected')), findsOneWidget);
    expect(repository.saveCalls, 0);
  });

  testWidgets('Note preview shows body without task semantics', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer container = ProviderContainer(
      overrides: [
        // Keep Person Context storage deterministic; no platform channel in a widget test.
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('creator-note-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(_ScreenTaskRepository()),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: const CreatorFormData(
            title: 'Preserve the decision context',
            description: 'This remains a note.',
            type: 'Note',
            priority: 1,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Type: Note'), findsOneWidget);
    expect(find.text('Body: This remains a note.'), findsOneWidget);
    expect(find.textContaining('Priority: Not present'), findsNothing);
    expect(find.textContaining('Schedule: Not present'), findsNothing);
    expect(find.textContaining('Deadline: Not present'), findsNothing);
    expect(
      find.textContaining('Estimated duration: Not present'),
      findsNothing,
    );
  });

  testWidgets('habit review shows the reminder time and its days', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('creator-habit-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(_ScreenTaskRepository()),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(creatorHandshakeProvider.notifier)
        .stage(
          data: const CreatorFormData(
            title: 'Long run',
            type: 'Habit',
            priority: 3,
            recurrenceRule: RecurrenceRule.weekly,
            habitReminderMinutes: 7 * 60,
            habitReminderWeekdays: <int>[3, 6],
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text('Reminder: 7:00 AM every Wednesday and Saturday'),
      findsOneWidget,
    );
  });

  testWidgets('guided Creator keeps a picked schedule through review', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
        accountStorageScopeProvider.overrideWithValue(
          AccountStorageScope.authenticated('guided-picker-screen-test'),
        ),
        domainTaskRepositoryProvider.overrideWithValue(_ScreenTaskRepository()),
        domainGoalRepositoryProvider.overrideWithValue(
          const _ScreenGoalRepository(),
        ),
        domainHabitRepositoryProvider.overrideWithValue(
          const _ScreenHabitRepository(),
        ),
        domainNoteRepositoryProvider.overrideWithValue(
          const _ScreenNoteRepository(),
        ),
        secureStoreProvider.overrideWithValue(
          SecureStore(backend: InMemorySecureStoreBackend()),
        ),
      ],
    );
    addTearDown(container.dispose);
    final AdaptiveGuidanceState initial = await container.read(
      adaptiveGuidanceProvider.future,
    );
    expect(initial.has(GuidanceMilestone.firstSchedule), isFalse);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CreatorScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final Finder titleField = find.byWidgetPredicate(
      (Widget widget) =>
          widget is TextField && widget.decoration?.hintText == 'Title *',
    );
    await tester.enterText(titleField, 'Buy groceries for dinner');
    final Finder schedule = find.text('Schedule date and time...');
    await tester.ensureVisible(schedule);
    await tester.tap(schedule);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.widgetWithText(TextButton, 'OK'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.widgetWithText(TextButton, 'OK'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Schedule date and time...'), findsNothing);
    expect(container.read(creatorTutorialDraftProvider).hasSchedule, isTrue);
    await tester.ensureVisible(find.text('Review before saving'));
    await tester.tap(find.text('Review before saving'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final CreatorHandshakePreview? preview = container
        .read(creatorHandshakeProvider)
        .preview;
    expect(preview, isNotNull);
    expect(preview!.operations.single.taskMutation?.scheduledFor, isNotNull);
    expect(find.byKey(const Key('creator-handshake-preview')), findsOneWidget);
  });

  testWidgets(
    'guided scheduled confirmation records milestones and opens Timeline',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final _ScreenTaskRepository repository = _ScreenTaskRepository();
      final ProviderContainer container = ProviderContainer(
        overrides: [
          // Keep Person Context storage deterministic; no platform channel in a widget test.
          sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
          accountStorageScopeProvider.overrideWithValue(
            AccountStorageScope.authenticated('guided-creator-screen-test'),
          ),
          domainTaskRepositoryProvider.overrideWithValue(repository),
          domainGoalRepositoryProvider.overrideWithValue(
            const _ScreenGoalRepository(),
          ),
          domainHabitRepositoryProvider.overrideWithValue(
            const _ScreenHabitRepository(),
          ),
          domainNoteRepositoryProvider.overrideWithValue(
            const _ScreenNoteRepository(),
          ),
          secureStoreProvider.overrideWithValue(
            SecureStore(backend: InMemorySecureStoreBackend()),
          ),
          creatorHandshakeClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 8, 20, 20),
          ),
        ],
      );
      addTearDown(container.dispose);
      final AdaptiveGuidanceState initial = await container.read(
        adaptiveGuidanceProvider.future,
      );
      expect(initial.has(GuidanceMilestone.firstItem), isFalse);
      await container
          .read(creatorHandshakeProvider.notifier)
          .stage(
            data: CreatorFormData(
              title: 'First scheduled task',
              type: 'Task',
              priority: 4,
              scheduledFor: DateTime.utc(2026, 8, 20, 21),
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CreatorScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(FirstRunTutorialTargets.creatorConfirm.currentContext, isNotNull);
      final Finder confirm = find.byKey(const Key('creator-confirm-selected'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final AdaptiveGuidanceState completed = await container.read(
        adaptiveGuidanceProvider.future,
      );
      expect(repository.saveCalls, 1);
      expect(completed.has(GuidanceMilestone.firstItem), isTrue);
      expect(completed.has(GuidanceMilestone.firstSchedule), isTrue);
      expect(container.read(appFlowProvider), AppView.timeline);
    },
  );
  testWidgets(
    'Manual task saves once, reopens from My plan, and can be undone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _ScreenTaskRepository();
      final container = ProviderContainer(
        overrides: [
          sensitivePrefsStoreProvider.overrideWithValue(_ScreenPreferences()),
          accountStorageScopeProvider.overrideWithValue(
            AccountStorageScope.authenticated('simple-save'),
          ),
          domainTaskRepositoryProvider.overrideWithValue(repository),
          domainGoalRepositoryProvider.overrideWithValue(
            const _ScreenGoalRepository(),
          ),
          domainHabitRepositoryProvider.overrideWithValue(
            const _ScreenHabitRepository(),
          ),
          domainNoteRepositoryProvider.overrideWithValue(
            const _ScreenNoteRepository(),
          ),
          secureStoreProvider.overrideWithValue(
            SecureStore(backend: InMemorySecureStoreBackend()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(adaptiveGuidanceProvider.future);
      for (final milestone in [
        GuidanceMilestone.firstItem,
        GuidanceMilestone.firstSchedule,
        GuidanceMilestone.firstTimelineReview,
      ]) {
        await container
            .read(adaptiveGuidanceProvider.notifier)
            .record(milestone);
      }
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CreatorScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Open saved items'), findsNothing);
      expect(find.byKey(const Key('creator-task-repeat')), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'Take a short walk');
      await tester.ensureVisible(find.text('Save task'));
      await tester.tap(find.text('Save task'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repository.saveCalls, 1);
      expect(repository.tasks.values.single.title, 'Take a short walk');
      expect(find.byKey(const Key('creator-confirm-selected')), findsNothing);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Save task'), findsNothing);
      // Read back through the actual saved-item UI after leaving creation.
      await tester.ensureVisible(
        find.byKey(const Key('creator-open-saved-result')),
      );
      await tester.tap(find.byKey(const Key('creator-open-saved-result')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Take a short walk'), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(
        find.byKey(const Key('creator-undo-confirmed')),
      );
      await tester.tap(find.byKey(const Key('creator-undo-confirmed')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(repository.deleteCalls, 1);
      expect(find.text('Save undone'), findsOneWidget);
      expect(repository.tasks.values.single.isCanceled, isTrue);
      await tester.tap(find.text('New item'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      await tester.enterText(find.byType(TextField).first, 'Keep this walk');
      await tester.ensureVisible(find.text('Save task'));
      await tester.tap(find.text('Save task'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('creator-undo-confirmed')), findsOneWidget);
      await tester.pump(const Duration(seconds: 31));
      expect(find.byKey(const Key('creator-undo-confirmed')), findsNothing);
      expect(
        find.text(
          'It is too late to undo this save. The saved item was not changed.',
        ),
        findsOneWidget,
      );
      expect(repository.deleteCalls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

final PersonContextAccessRequest _creatorPersonContextRequest =
    PersonContextAccessRequest(
      surface: PersonContextSurface.creator,
      purposes: operationalPersonContextPurposes,
    );

class _ScreenTaskRepository implements ITaskRepository {
  final Map<String, TaskEntity> tasks = <String, TaskEntity>{};
  int saveCalls = 0;
  int deleteCalls = 0;

  @override
  Future<void> deleteTask(String id) async {
    final TaskEntity? task = tasks[id];
    if (task == null || task.isCanceled) return;
    deleteCalls += 1;
    tasks[id] = task.copyWith(isCanceled: true, updatedAt: DateTime.now());
  }

  @override
  Future<List<TaskEntity>> getAllTasks() async =>
      tasks.values.toList(growable: false);

  @override
  Future<TaskEntity?> getTaskById(String id) async {
    final TaskEntity? task = tasks[id];
    return task == null || task.isCanceled ? null : task;
  }

  @override
  Future<void> saveTask(TaskEntity task) async {
    saveCalls += 1;
    tasks[task.id] = task;
  }
}

class _ScreenGoalRepository implements IGoalRepository {
  const _ScreenGoalRepository([this.goals = const []]);
  final List<GoalEntity> goals;

  @override
  Future<void> deleteGoal(String id) async {}

  @override
  List<GoalEntity> getGoals() => List.of(goals);

  @override
  Future<void> saveGoal(GoalEntity goal) async {}

  @override
  Future<void> saveGoals(List<GoalEntity> goals) async {}
}

class _ScreenHabitRepository implements IHabitRepository {
  const _ScreenHabitRepository();

  @override
  Future<List<HabitEntity>> getHabits() async => const <HabitEntity>[];

  @override
  Future<void> saveHabits(List<HabitEntity> habits) async {}
}

class _ScreenNoteRepository implements INoteRepository {
  const _ScreenNoteRepository();

  @override
  Future<void> deleteNote(String id) async {}

  @override
  Future<List<NoteEntity>> getNotes() async => const <NoteEntity>[];

  @override
  Future<void> saveNote(NoteEntity note) async {}
}

class _ScreenPreferences implements SharedPrefsStore {
  final values = <String, String>{};
  @override
  Future<void> init() async {}
  @override
  String? load(String key) => values[key];
  @override
  Future<void> save(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }
}
