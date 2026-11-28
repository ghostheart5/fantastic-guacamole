import 'dart:async';

import 'package:fantastic_guacamole/ui/navigation/app_view_navigation.dart';
import 'package:fantastic_guacamole/domain/entities/creator_handshake.dart';
import 'package:fantastic_guacamole/domain/planning/habit_reminder_days.dart';
import 'package:fantastic_guacamole/features/creator/widgets/dynamic_form.dart';
import 'package:fantastic_guacamole/features/creator/ui/creator_reminder_permission.dart';
import 'package:fantastic_guacamole/features/creator/ui/daily_rhythms_screen.dart';
import 'package:fantastic_guacamole/features/creator/ui/record_library_screen.dart';
import 'package:fantastic_guacamole/features/timeline/ui/timeline_screen.dart';
import 'package:fantastic_guacamole/l10n/chronospark_localizations.dart';
import 'package:fantastic_guacamole/l10n/creator_copy.dart';
import 'package:fantastic_guacamole/l10n/journey_copy.dart';
import 'package:fantastic_guacamole/state/app_state.dart';
import 'package:fantastic_guacamole/state/models/creator_form_data.dart';
import 'package:fantastic_guacamole/state/providers/creator_navigation_intent_provider.dart';
import 'package:fantastic_guacamole/tutorial/adaptive_guidance.dart';
import 'package:fantastic_guacamole/tutorial/first_run_tutorial_state.dart';
import 'package:fantastic_guacamole/ui/constants/app_colors.dart';
import 'package:fantastic_guacamole/ui/constants/app_assets.dart';
import 'package:fantastic_guacamole/ui/layout/animated_system_background.dart';
import 'package:fantastic_guacamole/ui/system/temporal_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CreatorScreen extends ConsumerWidget {
  const CreatorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = ChronoSparkLocalizations.of(context).creator;
    final CreatorDraftPreview? plannerDraft = ref.watch(
      creatorDraftPreviewProvider,
    );
    final CreatorHandshakeState handshake = ref.watch(creatorHandshakeProvider);
    final accountGeneration = ref.watch(
      authSessionBoundaryProvider.select((state) => state.generation),
    );
    final CreatorFormKind navigationType = ref.watch(
      creatorNavigationIntentProvider,
    );
    final AdaptiveGuidanceState? guidanceState = ref
        .watch(adaptiveGuidanceProvider)
        .asData
        ?.value;
    // Follow the overlay's active lesson rather than raw milestones: replays
    // and returning accounts already have milestones but still need the
    // guided form and its spotlight targets.
    final bool guidedFirstTask = guidanceState?.guidesCreatorTask ?? false;
    final CreatorFormKind initialType = guidedFirstTask || plannerDraft != null
        ? CreatorFormKind.task
        : navigationType;
    final CreatorTutorialDraftNotifier tutorialDraft = ref.read(
      creatorTutorialDraftProvider.notifier,
    );
    return AnimatedSystemBackground(
      backgroundAssetPath: AppAssets.bgCreatorIntent,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TemporalScreenHeader(
                  title: copy.title,
                  subtitle: copy.subtitle,
                  eyebrow: copy.eyebrow,
                  backTooltip: copy.back,
                  onBack: () => goToAppView(context, ref, AppView.nexus),
                ),
                const SizedBox(height: 18),
                if (!guidedFirstTask &&
                    !handshake.isReviewing &&
                    plannerDraft != null) ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const RecordLibraryScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.library_books_outlined),
                        label: Text(
                          journeyText(
                            context,
                            'Open saved items',
                            'Abrir elementos guardados',
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const DailyRhythmsScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.repeat_rounded),
                        label: Text(copy.manageRhythms),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                const TemporalDivider(color: AppColors.memoryAmber),
                const SizedBox(height: 18),
                if (plannerDraft != null) ...[
                  _PlannerDraftPreviewCard(
                    draft: plannerDraft,
                    onDiscard: () =>
                        ref.read(creatorDraftPreviewProvider.notifier).clear(),
                  ),
                  const SizedBox(height: 16),
                ],
                if (handshake.isReviewing) ...[
                  _CreatorHandshakePreviewCard(
                    state: handshake,
                    goalTitles: {
                      for (final goal in ref.watch(goalsProvider))
                        goal.id: goal.title,
                    },
                    guidedFirstTask: guidedFirstTask,
                    onToggle: (String operationId, bool selected) => ref
                        .read(creatorHandshakeProvider.notifier)
                        .toggleOperation(operationId, selected: selected),
                    onEdit: () => ref
                        .read(creatorHandshakeProvider.notifier)
                        .cancelPreview(),
                    onCancel: () => ref
                        .read(creatorHandshakeProvider.notifier)
                        .cancelPreview(),
                    onConfirm: handshake.canConfirm
                        ? () async {
                            final bool completesGuidedSetup =
                                guidedFirstTask &&
                                (handshake.preview?.selectedOperations.any(
                                      (CreatorMutationOperation operation) =>
                                          operation
                                              .taskMutation
                                              ?.scheduledFor !=
                                          null,
                                    ) ??
                                    false);
                            final List<CreatorMutationOperation> saving =
                                handshake.preview?.selectedOperations
                                    .toList() ??
                                const <CreatorMutationOperation>[];
                            final CreatorHandshakeState result = await ref
                                .read(creatorHandshakeProvider.notifier)
                                .confirm();
                            if (result.receipt != null && context.mounted) {
                              tutorialDraft.reset();
                              ref
                                  .read(creatorDraftPreviewProvider.notifier)
                                  .clear();
                              if (completesGuidedSetup) {
                                // The guided first task always has a time:
                                // ask now, in context, then open My plan
                                // whatever the answer.
                                await askForGuidedFirstTaskReminders(
                                  context,
                                  ref,
                                  saving,
                                );
                                if (context.mounted) {
                                  goToAppView(context, ref, AppView.timeline);
                                }
                                return;
                              }
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ChronoSparkLocalizations.of(
                                        context,
                                      ).creator.savedSnack,
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              await askForRemindersAfterCreatorSave(
                                context,
                                ref,
                                saving,
                              );
                            }
                          }
                        : null,
                  ),
                  const SizedBox(height: 16),
                ] else if (handshake.receipt != null &&
                    plannerDraft == null) ...[
                  _CreatorHandshakeResultCard(
                    state: handshake,
                    onUndo:
                        handshake.phase == CreatorHandshakePhase.applied ||
                            handshake.phase == CreatorHandshakePhase.idempotent
                        ? () async {
                            await ref
                                .read(creatorHandshakeProvider.notifier)
                                .undo();
                          }
                        : null,
                    onTimeline: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const TimelineScreen()),
                    ),
                    onBrowseSaved: (kind) => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => kind == CreatorEntityKind.habit
                            ? const DailyRhythmsScreen()
                            : RecordLibraryScreen(
                                initialKind: switch (kind) {
                                  CreatorEntityKind.goal =>
                                    CreatorFormKind.goal,
                                  CreatorEntityKind.note =>
                                    CreatorFormKind.note,
                                  _ => CreatorFormKind.task,
                                },
                              ),
                      ),
                    ),
                    onNewItem: () => ref
                        .read(creatorHandshakeProvider.notifier)
                        .clearResult(),
                  ),
                  const SizedBox(height: 16),
                ],
                Offstage(
                  offstage:
                      handshake.isReviewing ||
                      (handshake.receipt != null && plannerDraft == null),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: DynamicForm(
                      key: ValueKey<String>(
                        'creator-form-$accountGeneration-${handshake.formRevision}-${handshake.receipt == null ? 'draft' : 'saved'}',
                      ),
                      initialType: initialType,
                      activeGoals: ref.watch(goalsProvider),
                      onTypeChanged: ref
                          .read(creatorNavigationIntentProvider.notifier)
                          .open,
                      initialDraftId: plannerDraft?.id,
                      initialTitle: plannerDraft?.title,
                      initialDescription: plannerDraft?.description,
                      initialEstimatedDuration: plannerDraft == null
                          ? null
                          : Duration(minutes: plannerDraft.estimatedMinutes),
                      submitLabel: guidedFirstTask || plannerDraft != null
                          ? copy.reviewChanges
                          : null,
                      clearAfterSubmit: false,
                      guidedFirstTask: guidedFirstTask,
                      tutorialController: ref.read(
                        creatorTutorialFormControllerProvider,
                      ),
                      onPickerVisibilityChanged: ref
                          .read(tutorialInteractionPausedProvider.notifier)
                          .set,
                      onTitleValidityChanged: tutorialDraft.setHasTitle,
                      onPriorityChosen: tutorialDraft.markPriorityChosen,
                      onScheduleValidityChanged: tutorialDraft.setHasSchedule,
                      onSubmit: (data) async {
                        final boundary = ref.read(authSessionBoundaryProvider);
                        final scope = ref.read(accountStorageScopeProvider);
                        final notifier = ref.read(
                          creatorHandshakeProvider.notifier,
                        );
                        final staged = await notifier.stage(
                          data: data,
                          source: plannerDraft == null
                              ? CreatorHandshakeSource.creator
                              : CreatorHandshakeSource.smartPlanner,
                        );
                        if (!context.mounted) return;
                        // A manual Save authorizes exactly the entered item.
                        // AI drafts, guided setup and context warnings retain
                        // their separate review. Use the existing guarded
                        // transaction so receipts, undo and account fencing stay.
                        if (plannerDraft == null &&
                            !guidedFirstTask &&
                            staged.canConfirm &&
                            staged.preview?.operations.length == 1 &&
                            staged
                                    .preview
                                    ?.personContextBinding
                                    ?.hasBoundEvidence !=
                                true &&
                            identical(
                              ref.read(creatorHandshakeProvider),
                              staged,
                            ) &&
                            ref.read(authSessionBoundaryProvider).generation ==
                                boundary.generation &&
                            ref.read(accountStorageScopeProvider).v2Namespace ==
                                scope.v2Namespace &&
                            ref.read(accountStorageScopeProvider).isWritable) {
                          final result = await notifier.confirm();
                          if (result.receipt != null && context.mounted) {
                            tutorialDraft.reset();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(copy.savedSnack)),
                            );
                            await askForRemindersAfterCreatorSave(
                              context,
                              ref,
                              staged.preview?.operations ??
                                  const <CreatorMutationOperation>[],
                            );
                          }
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlannerDraftPreviewCard extends StatelessWidget {
  const _PlannerDraftPreviewCard({
    required this.draft,
    required this.onDiscard,
  });

  final CreatorDraftPreview draft;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final copy = ChronoSparkLocalizations.of(context).creator;
    final plannerCopy = ChronoSparkLocalizations.of(context).plannerRoutine;
    return TemporalGlassSurface(
      key: const Key('creator-planner-draft-preview'),
      accent: AppColors.neonCyan,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            copy.draftPreview,
            style: const TextStyle(
              color: AppColors.neonCyan,
              fontSize: 10,
              letterSpacing: 0,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            copy.draftBoundary,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            draft.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${plannerCopy.optionKind(draft.sourceOption.name)} · ${draft.estimatedMinutes} min',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 8),
          TemporalActionButton(
            onPressed: onDiscard,
            icon: Icons.close_rounded,
            label: copy.discardPreview,
            filled: false,
          ),
        ],
      ),
    );
  }
}

class _CreatorHandshakePreviewCard extends StatelessWidget {
  const _CreatorHandshakePreviewCard({
    required this.state,
    required this.goalTitles,
    required this.guidedFirstTask,
    required this.onToggle,
    required this.onEdit,
    required this.onCancel,
    required this.onConfirm,
  });

  final CreatorHandshakeState state;
  final Map<String, String> goalTitles;
  final bool guidedFirstTask;
  final void Function(String operationId, bool selected) onToggle;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final Future<void> Function()? onConfirm;

  @override
  Widget build(BuildContext context) {
    final copy = ChronoSparkLocalizations.of(context).creator;
    final CreatorHandshakePreview preview = state.preview!;
    final Color accent =
        state.phase == CreatorHandshakePhase.stale ||
            state.phase == CreatorHandshakePhase.expired
        ? AppColors.memoryAmber
        : AppColors.neonCyan;
    return TemporalGlassSurface(
      key: const Key('creator-handshake-preview'),
      padding: const EdgeInsets.all(16),
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            copy.confirmTitle,
            style: const TextStyle(
              color: AppColors.neonCyan,
              fontSize: 11,
              letterSpacing: 0,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            copy.confirmBoundary,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          _HandshakeBindingLine(
            label: copy.expires,
            value: TimeOfDay.fromDateTime(
              preview.expiresAt.toLocal(),
            ).format(context),
          ),
          if (preview.personContextBinding case final binding?
              when binding.hasBoundEvidence) ...[
            const SizedBox(height: 10),
            Text(
              copy.contextReview,
              style: const TextStyle(
                color: AppColors.neonCyan,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              copy.contextBoundary,
              key: const Key('creator-bound-evidence-boundary'),
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 11,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            ...binding.conflictWarnings.map(
              (String warning) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  copy.warning(warning),
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            ...binding.evidenceSummary.indexed.map(((int, String) item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '•',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        copy.evidence(item.$2),
                        key: ValueKey<String>(
                          'creator-bound-evidence-${item.$1}',
                        ),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 10),
          ...preview.operations.map((CreatorMutationOperation operation) {
            final bool selected = preview.selectedOperationIds.contains(
              operation.operationId,
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.white.withValues(alpha: 0.035),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: selected
                        ? AppColors.neonCyan.withValues(alpha: 0.35)
                        : Colors.white12,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: CheckboxListTile(
                  key: ValueKey<String>(
                    'creator-operation-${operation.operationId}',
                  ),
                  value: selected,
                  onChanged: state.phase == CreatorHandshakePhase.confirming
                      ? null
                      : (bool? value) =>
                            onToggle(operation.operationId, value ?? false),
                  activeColor: AppColors.neonCyan,
                  checkColor: const Color(0xFF03101B),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                  title: Text(
                    copy.createAction(operation.entityKind.name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _operationDiffs(operation, copy, context),
                    ),
                  ),
                ),
              ),
            );
          }),
          if (state.message != null) ...[
            const SizedBox(height: 2),
            Text(
              copy.message(state.message!),
              key: const Key('creator-handshake-message'),
              style: TextStyle(
                color:
                    state.phase == CreatorHandshakePhase.stale ||
                        state.phase == CreatorHandshakePhase.expired ||
                        state.phase == CreatorHandshakePhase.conflict
                    ? AppColors.memoryAmber
                    : Colors.white60,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          KeyedSubtree(
            key: guidedFirstTask
                ? FirstRunTutorialTargets.creatorConfirm
                : null,
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('creator-confirm-selected'),
                onPressed: onConfirm == null
                    ? null
                    : () async {
                        await onConfirm!();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonCyan,
                  foregroundColor: AppColors.background,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  state.phase == CreatorHandshakePhase.confirming
                      ? copy.confirming
                      : _confirmationLabel(preview, copy),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(onPressed: onEdit, child: Text(copy.editDraft)),
              TextButton(onPressed: onCancel, child: Text(copy.cancel)),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _summary(String field, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(
        '$field: $value',
        style: const TextStyle(
          color: Colors.white60,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    );
  }

  List<Widget> _operationDiffs(
    CreatorMutationOperation operation,
    CreatorCopy copy,
    BuildContext context,
  ) {
    final CreatorEntityMutation mutation = operation.mutation;
    final List<({String label, String value})> fields =
        <({String label, String value})>[
          (label: 'Title', value: mutation.title),
          (label: 'Type', value: copy.kind(operation.entityKind.name)),
        ];
    switch (mutation) {
      case final CreatorTaskMutation task:
        fields.addAll(<({String label, String value})>[
          (label: 'Priority', value: '${task.priority} / 5'),
          (
            label: 'Repeat',
            value: switch (task.recurrenceRule.name) {
              'daily' => journeyText(context, 'Daily', 'Diariamente'),
              'weekly' => journeyText(context, 'Weekly', 'Semanalmente'),
              _ => journeyText(context, 'Does not repeat', 'No se repite'),
            },
          ),
          (
            label: 'Active goal',
            value: task.goalId == null
                ? copy.noLinkedGoal
                : goalTitles[task.goalId] ?? copy.unavailableGoal,
          ),
          (
            label: 'Estimated duration',
            value: task.estimatedDuration == null
                ? copy.noEstimate
                : copy.minutes(task.estimatedDuration!.inMinutes),
          ),
          (
            label: 'Schedule',
            value: task.scheduledFor == null
                ? copy.unscheduled
                : _formatDateTime(
                    context,
                    task.scheduledFor!,
                    includeTime: true,
                  ),
          ),
          (
            label: 'Deadline',
            value: task.dueDate == null
                ? copy.noDeadline
                : _formatDateTime(
                    context,
                    task.dueDate!,
                    includeTime:
                        task.dueDate!.toLocal().hour != 0 ||
                        task.dueDate!.toLocal().minute != 0,
                  ),
          ),
        ]);
        if (task.description?.isNotEmpty ?? false) {
          fields.add((label: 'Description', value: task.description!));
        }
      case final CreatorGoalMutation goal:
        fields.add((
          label: 'Target date',
          value: goal.targetDate == null
              ? copy.noTargetDate
              : _formatDateTime(context, goal.targetDate!),
        ));
        if (goal.description?.isNotEmpty ?? false) {
          fields.add((label: 'Description', value: goal.description!));
        }
      case final CreatorHabitMutation habit:
        fields.addAll(<({String label, String value})>[
          (
            label: 'Cadence',
            value: copy.isSpanish
                ? copy.cadence(habit.cadence.name)
                : habit.cadence.name,
          ),
          (label: 'Target count', value: '${habit.targetCount}'),
          (label: 'Reminder', value: _habitReminderSummary(context, habit)),
        ]);
        if (habit.description?.isNotEmpty ?? false) {
          fields.add((label: 'Description', value: habit.description!));
        }
      case final CreatorNoteMutation note:
        if (note.body?.isNotEmpty ?? false) {
          fields.add((label: 'Body', value: note.body!));
        }
      default:
        if (mutation.description?.isNotEmpty ?? false) {
          fields.add((label: 'Description', value: mutation.description!));
        }
    }
    return fields
        .map(
          (({String label, String value}) field) =>
              _summary(copy.field(field.label), field.value),
        )
        .toList(growable: false);
  }

  /// "8:00 PM every Wednesday and Friday", or that there is no reminder.
  String _habitReminderSummary(
    BuildContext context,
    CreatorHabitMutation habit,
  ) {
    final bool es = ChronoSparkLocalizations.of(context).isSpanish;
    final int? minutes = habit.reminderMinutes;
    if (minutes == null) {
      return es ? 'Sin recordatorio (a cualquier hora)' : 'None (any time)';
    }
    final String time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
    final String days = HabitReminderDays.describe(
      cadence: habit.cadence,
      weekdays: habit.reminderWeekdays,
      dayOfMonth: habit.reminderDayOfMonth,
      spanish: es,
    );
    return '$time $days';
  }

  String _confirmationLabel(CreatorHandshakePreview preview, CreatorCopy copy) {
    final selected = preview.operations
        .where(
          (operation) =>
              preview.selectedOperationIds.contains(operation.operationId),
        )
        .toList(growable: false);
    return selected.length == 1
        ? copy.createAction(selected.single.entityKind.name)
        : copy.confirmSelected;
  }

  String _formatDateTime(
    BuildContext context,
    DateTime value, {
    bool includeTime = false,
  }) {
    final local = value.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    if (!includeTime) return date;
    return '$date, ${TimeOfDay.fromDateTime(local).format(context)}';
  }
}

class _CreatorHandshakeResultCard extends ConsumerStatefulWidget {
  const _CreatorHandshakeResultCard({
    required this.state,
    required this.onUndo,
    required this.onTimeline,
    required this.onBrowseSaved,
    required this.onNewItem,
  });

  final CreatorHandshakeState state;
  final Future<void> Function()? onUndo;
  final VoidCallback onTimeline;
  final void Function(CreatorEntityKind kind) onBrowseSaved;
  final VoidCallback onNewItem;

  @override
  ConsumerState<_CreatorHandshakeResultCard> createState() =>
      _CreatorHandshakeResultCardState();
}

class _CreatorHandshakeResultCardState
    extends ConsumerState<_CreatorHandshakeResultCard> {
  Timer? _undoTimer;
  bool _undoExpired = false;

  Duration get _undoRemaining => widget.state.receipt!.undoExpiresAt.difference(
    ref.read(creatorHandshakeClockProvider)(),
  );

  @override
  void initState() {
    super.initState();
    _watchUndoExpiry();
  }

  @override
  void didUpdateWidget(covariant _CreatorHandshakeResultCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.receipt != widget.state.receipt ||
        (oldWidget.onUndo == null) != (widget.onUndo == null)) {
      _watchUndoExpiry();
    }
  }

  void _watchUndoExpiry() {
    _undoTimer?.cancel();
    _undoExpired = false;
    if (widget.onUndo == null) return;
    final remaining = _undoRemaining;
    if (remaining > Duration.zero) {
      _undoTimer = Timer(remaining, () => setState(() => _undoExpired = true));
    }
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = ChronoSparkLocalizations.of(context).creator;
    final state = widget.state;
    final CreatorHandshakeReceipt receipt = state.receipt!;
    final onUndo = widget.onUndo;
    final bool canUndo =
        onUndo != null && !_undoExpired && _undoRemaining > Duration.zero;
    final bool undone = state.phase == CreatorHandshakePhase.undone;
    // An undated task belongs in the Library; Timeline projects tasks only
    // when they have a scheduled time or deadline.
    final bool onlyUndatedTasks =
        state.preview?.selectedOperations.isNotEmpty == true &&
        state.preview!.selectedOperations.every(
          (CreatorMutationOperation operation) =>
              operation.taskMutation != null &&
              operation.taskMutation!.scheduledFor == null &&
              operation.taskMutation!.dueDate == null,
        );
    final applied =
        state.preview?.operations
            .where(
              (operation) =>
                  receipt.appliedOperationIds.contains(operation.operationId),
            )
            .toList() ??
        <CreatorMutationOperation>[];
    final savedKind =
        applied.isNotEmpty &&
            applied.every(
              (operation) =>
                  operation.mutation.entityKind ==
                  applied.first.mutation.entityKind,
            )
        ? applied.first.mutation.entityKind
        : CreatorEntityKind.task;
    final browseSaved = onlyUndatedTasks || savedKind != CreatorEntityKind.task;
    final Color accent = undone ? AppColors.memoryAmber : AppColors.neonCyan;
    return TemporalGlassSurface(
      key: const Key('creator-handshake-result'),
      padding: const EdgeInsets.all(16),
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            undone ? copy.creationUndone : copy.creationSaved,
            style: TextStyle(
              color: undone ? AppColors.memoryAmber : AppColors.neonCyan,
              fontSize: 11,
              letterSpacing: 0,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            onUndo != null && !canUndo
                ? copy.message(
                    'The undo window expired. The saved item was not changed.',
                  )
                : copy.message(state.message ?? ''),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            copy.changeCount(receipt.appliedOperationIds.length, undone),
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 10,
              height: 1.5,
            ),
          ),
          for (final operation
              in state.preview?.operations ??
                  const <CreatorMutationOperation>[])
            if (receipt.appliedOperationIds.contains(operation.operationId))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${copy.kind(operation.mutation.entityKind.name)}: ${operation.mutation.title}',
                  key: ValueKey('creator-saved-item-${operation.operationId}'),
                  style: const TextStyle(color: Colors.white, height: 1.5),
                ),
              ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canUndo)
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('creator-undo-confirmed'),
                    onPressed: () async {
                      await onUndo();
                    },
                    icon: const Icon(Icons.undo_rounded, size: 16),
                    label: Text(copy.undo),
                  ),
                ),
              if (!undone)
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    key: const Key('creator-open-saved-result'),
                    onPressed: browseSaved
                        ? () => widget.onBrowseSaved(savedKind)
                        : widget.onTimeline,
                    icon: Icon(
                      browseSaved
                          ? Icons.library_books_outlined
                          : Icons.timeline_rounded,
                      size: 18,
                    ),
                    label: Text(
                      browseSaved
                          ? copy.browseSavedItem(savedKind.name)
                          : copy.openTimeline,
                    ),
                  ),
                ),
              SizedBox(
                height: 48,
                child: TextButton(
                  onPressed: widget.onNewItem,
                  child: Text(copy.newItem),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HandshakeBindingLine extends StatelessWidget {
  const _HandshakeBindingLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 10,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
