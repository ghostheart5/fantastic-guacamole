import 'package:fantastic_guacamole/ui/widgets/dropdown_route_keyboard_guard.dart';

import 'dart:async';

import 'package:fantastic_guacamole/features/assistant/ui/ai_chat_consent.dart';
import 'package:fantastic_guacamole/features/help/ui/help_screen.dart';
import 'package:fantastic_guacamole/features/settings/ui/cloud_backup_actions.dart';

import 'dart:convert';

import 'package:fantastic_guacamole/ui/navigation/app_view_navigation.dart';
import 'package:fantastic_guacamole/config/env.dart';
import 'package:fantastic_guacamole/state/providers/billing_availability_provider.dart';
import 'package:fantastic_guacamole/core/debug/diagnostics_context_service.dart';
import 'package:fantastic_guacamole/core/debug/logger.dart';
import 'package:fantastic_guacamole/core/debug/telemetry_consent.dart';
import 'package:fantastic_guacamole/core/errors/public_failure.dart';
import 'package:fantastic_guacamole/dev/test_data_generator.dart';
import 'package:fantastic_guacamole/domain/entities/app_theme_entity.dart';
import 'package:fantastic_guacamole/domain/entities/decision_outcome_entity.dart';
import 'package:fantastic_guacamole/domain/entities/memory_entity.dart';
import 'package:fantastic_guacamole/domain/entities/person_context.dart';
import 'package:fantastic_guacamole/domain/learning/learning_ledger.dart';
import 'package:fantastic_guacamole/domain/release/assistant_release_control.dart';
import 'package:fantastic_guacamole/domain/ports/notification_scheduler_port.dart';
import 'package:fantastic_guacamole/features/permissions/notification_permission_flow.dart';
import 'package:fantastic_guacamole/features/permissions/voice_permission_prompt.dart';
import 'package:fantastic_guacamole/features/settings/ui/reminder_health.dart';
import 'package:fantastic_guacamole/features/permissions/voice_consent_reset_button.dart';
import 'package:fantastic_guacamole/features/settings/widgets/internal_credit_test_panel.dart';
import 'package:fantastic_guacamole/l10n/chronospark_localizations.dart';
import 'package:fantastic_guacamole/l10n/journey_copy.dart';
import 'package:fantastic_guacamole/state/app_state.dart';
import 'package:fantastic_guacamole/state/providers/account_onboarding_provider.dart';
import 'package:fantastic_guacamole/ui/constants/app_assets.dart';
import 'package:fantastic_guacamole/state/providers/auth_provider.dart';
import 'package:fantastic_guacamole/state/providers/assistant_release_provider.dart';
import 'package:fantastic_guacamole/state/providers/domain_usecase_providers.dart'
    as extended_domain;
import 'package:fantastic_guacamole/state/providers/optimization_provider.dart';
import 'package:fantastic_guacamole/state/providers/memories_provider.dart';
import 'package:fantastic_guacamole/state/providers/notification_permission_provider.dart';
import 'package:fantastic_guacamole/state/providers/onboarding_preferences_provider.dart';
import 'package:fantastic_guacamole/state/providers/route_paths_provider.dart';
import 'package:fantastic_guacamole/state/providers/settings_ui_provider.dart';
import 'package:fantastic_guacamole/state/providers/subscription_status_refresh_provider.dart';
import 'package:fantastic_guacamole/state/models/personalization_models.dart';
import 'package:fantastic_guacamole/state/services/auth_gateway_support.dart';
import 'package:fantastic_guacamole/state/services/reminder_orchestrator_service.dart';
import 'package:fantastic_guacamole/tutorial/adaptive_guidance.dart';
import 'package:fantastic_guacamole/tutorial/guidance_catalogue.dart';
import 'package:fantastic_guacamole/tutorial/guide_hint_place.dart';
import 'package:fantastic_guacamole/ui/constants/app_colors.dart';
import 'package:fantastic_guacamole/ui/constants/app_urls.dart';
import 'package:fantastic_guacamole/ui/layout/animated_system_background.dart';
import 'package:fantastic_guacamole/ui/system/temporal_glass.dart';
import 'package:fantastic_guacamole/ui/widgets/smart_pressable.dart';
import 'package:fantastic_guacamole/ui/widgets/text_controller_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

part 'settings_screen.sections.dart';
part 'settings_screen.planning_sections.dart';
part 'settings_screen.notification_sections.dart';
part 'settings_screen.person_context.dart';
part 'settings_screen.governance_sections.dart';
part 'settings_screen.data_sections.dart';
part 'settings_screen.widgets.dart';

String accountDeletionOutcomeMessage(
  AccountDeletionResult result, {
  bool isSpanish = false,
}) {
  if (!result.localCleanupCompleted) {
    if (isSpanish) {
      return result.isCompleted
          ? 'La eliminación de la cuenta terminó en el servidor, pero este dispositivo no pudo borrar todos los datos locales de la cuenta.'
          : 'La eliminación de la cuenta comenzó en el servidor, pero este dispositivo no pudo borrar todos los datos locales de la cuenta.';
    }
    return result.isCompleted
        ? 'Account deletion completed on the server, but this device could not clear all local account data.'
        : 'Account deletion started on the server, but this device could not clear all local account data.';
  }
  if (result.isCompleted) {
    return isSpanish
        ? 'La cuenta se eliminó correctamente.'
        : 'Account deletion completed.';
  }
  if (!result.statusTrackingAvailable) {
    return isSpanish
        ? 'La eliminación de la cuenta comenzó. La limpieza del servidor sigue en curso, pero no se pudo guardar el seguimiento del estado. Contacta con soporte si necesitas confirmación.'
        : 'Account deletion started. Server cleanup is still in progress, but status tracking could not be saved. Contact support if you need confirmation.';
  }
  return isSpanish
      ? 'La eliminación de la cuenta comenzó. La limpieza del servidor sigue en curso y se cerró tu sesión.'
      : 'Account deletion started. Server cleanup is still in progress. You have been signed out.';
}

@immutable
final class SettingsSafetyCopy {
  const SettingsSafetyCopy({required this.isSpanish});

  final bool isSpanish;

  static SettingsSafetyCopy of(BuildContext context) => SettingsSafetyCopy(
    isSpanish: ChronoSparkLocalizations.of(context).isSpanish,
  );

  String get clearDeviceTitle => isSpanish
      ? '¿Borrar los datos de este dispositivo?'
      : 'Clear data from this device?';
  String get cloudAccountRemains => isSpanish
      ? 'Tu cuenta de Axiomara en la nube y tu suscripción de Google Play seguirán activas.'
      : 'Your Axiomara cloud account and Google Play subscription remain active.';
  String get planningRecordsRemoved => isSpanish
      ? 'Los registros de planificación y el historial de la agenda se borrarán de este dispositivo.'
      : 'Planning records and schedule history are removed from this device.';
  String get offlineActionsRemoved => isSpanish
      ? 'Las acciones sin conexión y los recordatorios programados se borrarán.'
      : 'Offline actions and scheduled reminders are removed.';
  String get localIntelligenceRemoved => isSpanish
      ? 'El progreso del perfil y la inteligencia local se borrarán.'
      : 'Profile progress and local intelligence are removed.';
  String get localRemovalDisclosure => isSpanish
      ? 'La eliminación local no se puede deshacer. Esto no elimina la cuenta.'
      : 'Local removal cannot be undone. This is not account deletion.';
  String get keepLocalData =>
      isSpanish ? 'Conservar datos locales' : 'Keep local data';
  String get clearThisDevice =>
      isSpanish ? 'Borrar este dispositivo' : 'Clear this device';
  String get localDataCleared => isSpanish
      ? 'Los datos locales se borraron de este dispositivo.'
      : 'Local data cleared from this device.';
  String get localDataClearFailed => isSpanish
      ? 'No se pudieron borrar los datos locales. Inténtalo de nuevo.'
      : 'Local data could not be cleared. Retry.';
  String get deletePermanentlyTitle => isSpanish
      ? '¿Eliminar la cuenta permanentemente?'
      : 'Delete account permanently?';
  String get deletePermanentlyBody => isSpanish
      ? 'Tu cuenta de Axiomara y los datos de planificación sincronizados se eliminarán permanentemente.'
      : 'Your Axiomara account and synced planning data will be permanently removed.';
  String get deletedCloudCannotRestore => isSpanish
      ? 'Los datos eliminados de la nube no se pueden restaurar.'
      : 'Deleted cloud data cannot be restored.';
  String get subscriptionNotCanceled => isSpanish
      ? 'Una suscripción activa de Google Play no se cancela automáticamente. Adminístrala por separado en Google Play.'
      : 'An active Google Play subscription is not canceled automatically. Manage it separately in Google Play.';
  String get nothingDeletedYet => isSpanish
      ? 'Todavía no se ha eliminado nada.'
      : 'Nothing has been deleted yet.';
  String get keepMyAccount =>
      isSpanish ? 'Conservar mi cuenta' : 'Keep my account';
  String get continueLabel => isSpanish ? 'Continuar' : 'Continue';
  String verifyWith(String provider) =>
      isSpanish ? 'Verificar con $provider' : 'Verify with $provider';
  String providerDeleteBody(String provider) => isSpanish
      ? 'Esta cuenta usa $provider y no tiene una contraseña de Axiomara para introducir aquí. Continúa a la página segura de eliminación de cuenta y sigue las instrucciones para verificar tu identidad.'
      : 'This account uses $provider, so it does not have a Axiomara password to enter here. Continue to the secure account-deletion page and follow its identity-verification instructions.';
  String get cancel => isSpanish ? 'Cancelar' : 'Cancel';
  String get continueSecurely =>
      isSpanish ? 'Continuar de forma segura' : 'Continue securely';
  String get hostedDeleteOpenFailed => isSpanish
      ? 'No se pudo abrir la página alojada para eliminar la cuenta.'
      : 'Unable to open the hosted account-deletion page.';
  String get confirmDeleteTitle => isSpanish
      ? 'Confirmar eliminación de cuenta'
      : 'Confirm account deletion';
  String get accountPassword =>
      isSpanish ? 'Contraseña de la cuenta' : 'Account password';
  String get showPassword => isSpanish ? 'Mostrar contraseña' : 'Show password';
  String get hidePassword => isSpanish ? 'Ocultar contraseña' : 'Hide password';
  String get deleteAccount => isSpanish ? 'Eliminar cuenta' : 'Delete Account';
  String get deletingAccount =>
      isSpanish ? 'Eliminando cuenta…' : 'Deleting account...';
  String get deletionFailed => isSpanish
      ? 'La eliminación de la cuenta falló. Inténtalo de nuevo.'
      : 'Account deletion failed. Retry.';
  String get incorrectPassword =>
      isSpanish ? 'La contraseña es incorrecta.' : 'Password is incorrect.';
  String get deletionCouldNotComplete => isSpanish
      ? 'No se pudo completar la eliminación de la cuenta. Inténtalo de nuevo o usa la vía de solicitud de soporte.'
      : 'Account deletion could not be completed. Retry or use the support request path.';
  String get signInExpired => isSpanish
      ? 'La sesión caducó. Inicia sesión de nuevo antes de eliminar la cuenta.'
      : 'Sign-in expired. Sign in again before deleting the account.';
  String get deleteTemplateCopied => isSpanish
      ? 'No se encontró una aplicación de correo. La plantilla para eliminar la cuenta se copió al portapapeles.'
      : 'No email app found. Account deletion email template copied to clipboard.';

  String friendlyDeleteError(String code) => switch (code) {
    'wrong-password' || 'invalid-credential' => incorrectPassword,
    'missing-password' ||
    'missing-email' ||
    'operation-not-supported' ||
    'operation-failed' ||
    'network-request-failed' ||
    'invalid-response' => deletionCouldNotComplete,
    'no-current-user' => signInExpired,
    _ => deletionFailed,
  };
}

@visibleForTesting
String settingsPublicFailureMessage(
  BuildContext context,
  Object error, {
  required String englishFallback,
  required String spanishFallback,
}) {
  final bool isSpanish = ChronoSparkLocalizations.of(context).isSpanish;
  return PublicFailure.from(
    error,
    fallback: isSpanish ? spanishFallback : englishFallback,
    isSpanish: isSpanish,
  ).message;
}

Future<void> restartFirstSetup(BuildContext context, WidgetRef ref) async {
  final String onboardingRoute = ref.read(routeSurfaceProvider).onboarding;
  await ref.read(onboardingPreferencesRepositoryProvider).resetFirstSetup();
  await ref.read(accountOnboardingCompleteProvider.notifier).reset();
  ref.read(onboardingCompleteProvider.notifier).set(false);
  ref.read(onboardingWelcomeCompleteProvider.notifier).set(false);
  if (context.mounted) context.go(onboardingRoute);
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String copy(String english, String spanish) =>
        journeyText(context, english, spanish);
    ref.watch(subscriptionStatusRefreshProvider);
    ref.watch(extended_domain.extendedDomainBootstrapProvider);
    final int extendedSettingsCount = ref
        .watch(extended_domain.appSettingsProvider)
        .length;
    final routes = ref.watch(routeSurfaceProvider);
    final soundEnabled = ref.watch(soundEnabledProvider);
    final access = ref.watch(appAccessProvider);
    final String localizedPlanStatus = _localizedPlanStatus(
      context,
      access.subscriptionStatusLabel,
    );
    final String localizedPlanDetail = _localizedPlanDetail(
      context,
      access.subscriptionStatusDetail,
    );
    final walletAsync = ref.watch(aiCreditWalletProvider);
    final bool usesAiCredits = ref.watch(aiProxyAvailableProvider);
    final String creditLabel = usesAiCredits
        ? copy('AI credits', 'Créditos de IA')
        : copy('Smart credits', 'Créditos inteligentes');
    final String creditValue = walletAsync.when(
      data: (wallet) => copy(
        '${wallet.balance} credits available',
        '${wallet.balance} créditos disponibles',
      ),
      loading: () => copy('Loading balance', 'Cargando saldo'),
      error: (_, _) => copy('Balance unavailable', 'Saldo no disponible'),
    );
    final String creditDetail = walletAsync.when(
      data: (wallet) => copy(
        '${wallet.balance - wallet.purchasedCredits} included · ${wallet.purchasedCredits} purchased (do not expire). '
            'Monthly allowance: ${wallet.allowance} · resets ${MaterialLocalizations.of(context).formatMediumDate(wallet.resetAt)}',
        '${wallet.balance - wallet.purchasedCredits} incluidos · ${wallet.purchasedCredits} comprados (no caducan). '
            'Asignación mensual: ${wallet.allowance} · se restablece el ${MaterialLocalizations.of(context).formatMediumDate(wallet.resetAt)}',
      ),
      loading: () => copy(
        'Reading this account’s credit wallet.',
        'Consultando los créditos de esta cuenta.',
      ),
      error: (_, _) => copy(
        'Open credits to retry and review usage.',
        'Abre Créditos para reintentar y revisar el uso.',
      ),
    );
    final bool hasInternalAdvisorAccess = ref.watch(
      internalAdvisorAccessProvider,
    );
    final hasMockSignIn = ref.watch(mockSignInProvider);
    final intelligence = ref.watch(intelligenceStateProvider);
    final bool accountDeletionConfigured = _hasSecureHttpsEndpoint(
      Env.accountDeleteEndpoint,
    );
    final bool? voicePermissionGranted = ref.watch(
      voicePermissionStatusProvider,
    );
    final bool openContextFromNexus = ref.watch(
      personContextSettingsEntryProvider,
    );
    if (openContextFromNexus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(personContextSettingsEntryProvider.notifier).clear();
      });
    }
    final String? telemetryAccountId = ref
        .watch(authUserProvider)
        .asData
        ?.value
        ?.id;
    final AsyncValue<TelemetryConsent>? telemetryConsentAsync =
        telemetryAccountId == null
        ? null
        : ref.watch(telemetryConsentProvider(telemetryAccountId));
    final TelemetryConsent telemetryConsent =
        telemetryConsentAsync?.asData?.value ?? const TelemetryConsent();

    Future<void> saveTelemetryConsent(TelemetryConsent next) async {
      final String? accountId = telemetryAccountId;
      if (accountId == null) {
        return;
      }
      await ref
          .read(settingsUiActionsProvider)
          .saveTelemetryConsent(accountId: accountId, consent: next);
      ref.invalidate(telemetryConsentProvider(accountId));
    }

    return AnimatedSystemBackground(
      backgroundAssetPath: AppAssets.bgSettingsControlPlane,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TemporalScreenHeader(
                title: copy('Settings', 'Ajustes'),
                subtitle: copy(
                  'Change your preferences, review shared information, or manage your account.',
                  'Cambia preferencias, revisa información compartida o gestiona tu cuenta.',
                ),
                eyebrow: copy(
                  'Make the app work for you',
                  'Adapta la app a ti',
                ),
                onBack: () {
                  if (Navigator.canPop(context)) {
                    context.pop();
                    return;
                  }
                  goToAppView(context, ref, AppView.nexus);
                },
              ),
              const SizedBox(height: 20),

              if (Env.subscriptionsEnabled ||
                  access.internalBillingTest) ...<Widget>[
                _PlanAndCreditsCard(
                  planStatus: localizedPlanStatus,
                  planDetail: localizedPlanDetail,
                  creditLabel: creditLabel,
                  creditValue: creditValue,
                  creditDetail: creditDetail,
                  onOpenPlan: () => context.push(routes.paywall),
                  onOpenCredits: () => context.push(routes.paywall),
                ),
                const SizedBox(height: 14),
              ],

              _SettingsCategory(
                title: copy(
                  'Appearance & permissions',
                  'Apariencia y permisos',
                ),
                subtitle: copy(
                  'Theme, sound, alerts, and microphone access',
                  'Tema, sonido, alertas y acceso al micrófono',
                ),
                icon: Icons.tune_rounded,
                accent: AppColors.neonCyan,
                child: _Section(
                  label: copy(
                    'APPEARANCE & PERMISSIONS',
                    'APARIENCIA Y PERMISOS',
                  ),
                  accentColor: AppColors.neonCyan,
                  child: Column(
                    children: [
                      const _FormAppearanceSetting(),
                      _NeonToggleTile(
                        title: copy('Sound effects', 'Efectos de sonido'),
                        value: soundEnabled,
                        onChanged: (v) =>
                            ref.read(soundEnabledProvider.notifier).set(v),
                      ),
                      ValueListenableBuilder<bool?>(
                        valueListenable: ref.watch(
                          notificationPermissionListenableProvider,
                        ),
                        builder: (context, granted, _) {
                          final String subtitle = switch (granted) {
                            true => copy('Granted', 'Concedido'),
                            false => copy(
                              'Off (scheduling disabled)',
                              'Desactivado (programación desactivada)',
                            ),
                            null => copy(
                              'Unknown until app initializes notifications',
                              'Desconocido hasta que la aplicación inicie las notificaciones',
                            ),
                          };
                          return _NeonStatusTile(
                            subtitleMaxLines: null,
                            title: copy(
                              'Alert Permission',
                              'Permiso de notificaciones',
                            ),
                            subtitle: copy(
                              '$subtitle · reminder text may appear in device previews',
                              '$subtitle · el texto de los recordatorios puede aparecer en las vistas previas del dispositivo',
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      const NotificationPermissionSettingsCard(),
                      const SizedBox(height: 8),
                      VoicePermissionPrompt(
                        permissionGranted: voicePermissionGranted,
                        onRequestPermission: () async {
                          final bool granted = await ref
                              .read(settingsUiActionsProvider)
                              .requestVoicePermission();
                          ref
                              .read(voicePermissionStatusProvider.notifier)
                              .set(granted);
                          return granted;
                        },
                        onOpenSystemSettings: () async {
                          final bool opened = await ref
                              .read(settingsUiActionsProvider)
                              .openSystemAppSettings();
                          if (!context.mounted || opened) {
                            return;
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                copy(
                                  'Open your device app settings and enable microphone access for Axiomara.',
                                  'Abre los ajustes de aplicaciones del dispositivo y permite el acceso al micrófono para Axiomara.',
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const VoiceConsentResetButton(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              _SettingsCategory(
                title: copy('Notifications', 'Notificaciones'),
                subtitle: copy(
                  'Reminders, quiet hours, and whether they can arrive',
                  'Recordatorios, horas de silencio y si pueden llegar',
                ),
                icon: Icons.notifications_rounded,
                accent: AppColors.neonCyan,
                child: const _NotificationSettingsArea(),
              ),
              const SizedBox(height: 12),

              _SettingsCategory(
                title: copy(
                  'Planning & guidance',
                  'Planificación y orientación',
                ),
                subtitle: copy(
                  'Context, planning preferences, memory, and tutorials',
                  'Contexto, preferencias de planificación, memoria y tutoriales',
                ),
                icon: Icons.auto_awesome_rounded,
                accent: AppColors.neonViolet,
                initiallyExpanded: openContextFromNexus,
                child: const Column(
                  children: <Widget>[
                    AdaptiveGuidanceSettingsSection(),
                    SizedBox(height: 10),
                    _PersonContextSection(),
                    SizedBox(height: 10),
                    _PersonalizationSection(),
                    SizedBox(height: 10),
                    _LearningLedgerSection(),
                    SizedBox(height: 10),
                    _MemoryGovernanceSection(),
                    _AssistantReleaseSection(),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _SettingsCategory(
                title: copy('Data & account', 'Datos y cuenta'),
                subtitle: Env.isLocalMode
                    ? copy(
                        'Local profile, device data, and privacy controls',
                        'Perfil local, datos del dispositivo y controles de privacidad',
                      )
                    : copy(
                        'Cloud backup, sign out, local data, and account controls',
                        'Copia en la nube, cierre de sesión, datos locales y controles de la cuenta',
                      ),
                icon: Icons.shield_outlined,
                accent: AppColors.neonCyan,
                child: Column(
                  children: <Widget>[
                    const _CloudDataControlSection(),
                    const SizedBox(height: 10),
                    if (telemetryAccountId != null &&
                        Env.cloudServicesEnabled) ...<Widget>[
                      _Section(
                        label: copy(
                          'PRIVATE DIAGNOSTICS',
                          'DIAGNÓSTICOS PRIVADOS',
                        ),
                        accentColor: AppColors.neonCyan,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              copy(
                                'Choose whether this account may share anonymous usage or crash diagnostics. Both services remain off in this release until their separate launch gates are approved.',
                                'Elige si esta cuenta puede compartir diagnósticos anónimos de uso o fallos. Ambos servicios permanecen desactivados en esta versión hasta que se aprueben sus controles de lanzamiento.',
                              ),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _NeonToggleTile(
                              title: copy(
                                'Anonymous usage diagnostics',
                                'Diagnósticos anónimos de uso',
                              ),
                              value: telemetryConsent.analytics,
                              onChanged:
                                  telemetryConsentAsync?.isLoading == true
                                  ? null
                                  : (bool value) => unawaited(
                                      saveTelemetryConsent(
                                        telemetryConsent.copyWith(
                                          analytics: value,
                                        ),
                                      ),
                                    ),
                            ),
                            _NeonToggleTile(
                              title: copy(
                                'Anonymous crash diagnostics',
                                'Diagnósticos anónimos de fallos',
                              ),
                              value: telemetryConsent.crashReporting,
                              onChanged:
                                  telemetryConsentAsync?.isLoading == true
                                  ? null
                                  : (bool value) => unawaited(
                                      saveTelemetryConsent(
                                        telemetryConsent.copyWith(
                                          crashReporting: value,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    _Section(
                      label: copy('ACCOUNT & DEVICE', 'CUENTA Y DISPOSITIVO'),
                      accentColor: AppColors.neonViolet,
                      child: Column(
                        children: <Widget>[
                          _NeonNavTile(
                            title: Env.isLocalMode
                                ? copy('Close Profile', 'Cerrar perfil')
                                : hasMockSignIn
                                ? copy(
                                    'Exit Tester Mode',
                                    'Salir del modo de prueba',
                                  )
                                : copy('Log Out', 'Cerrar sesión'),
                            subtitle: Env.isLocalMode
                                ? copy(
                                    'Close this profile and keep its data on this device.',
                                    'Cierra este perfil y conserva sus datos en este dispositivo.',
                                  )
                                : hasMockSignIn
                                ? copy(
                                    'Return to login and disable the current tester sign-in state.',
                                    'Vuelve al inicio de sesión y desactiva el estado actual de acceso de prueba.',
                                  )
                                : copy(
                                    'Sign out and return to login.',
                                    'Cierra la sesión y vuelve al inicio de sesión.',
                                  ),
                            onTap: () => unawaited(
                              _signOut(
                                context,
                                ref,
                                hasMockSignIn: hasMockSignIn,
                              ),
                            ),
                          ),
                          _NeonNavTile(
                            title: copy(
                              'Clear Local Data',
                              'Borrar datos locales',
                            ),
                            subtitle: copy(
                              'Remove saved planning data, offline actions, notifications, and local intelligence from this device.',
                              'Elimina de este dispositivo los datos de planificación guardados, las acciones sin conexión, las notificaciones y la inteligencia local.',
                            ),
                            onTap: () =>
                                unawaited(_confirmClearLocalData(context, ref)),
                          ),
                          if (access.hasTesterFullAccess)
                            _NeonNavTile(
                              title: copy(
                                'Reset Tester Data',
                                'Restablecer datos de prueba',
                              ),
                              subtitle: copy(
                                'Erase local test content and restart onboarding.',
                                'Borra el contenido local de prueba y reinicia la introducción.',
                              ),
                              onTap: () =>
                                  unawaited(_confirmTesterReset(context, ref)),
                            ),
                          if (!hasMockSignIn)
                            _NeonNavTile(
                              title: Env.isLocalMode
                                  ? copy(
                                      'Delete Local Profile',
                                      'Eliminar perfil local',
                                    )
                                  : copy('Delete Account', 'Eliminar cuenta'),
                              subtitle: Env.isLocalMode
                                  ? copy(
                                      'Permanently remove this profile and its data from this device.',
                                      'Elimina permanentemente este perfil y sus datos del dispositivo.',
                                    )
                                  : accountDeletionConfigured
                                  ? copy(
                                      'Permanent deletion of account and synced data.',
                                      'Elimina permanentemente la cuenta y los datos sincronizados.',
                                    )
                                  : copy(
                                      'Deletion endpoint unavailable in this build; request deletion via support.',
                                      'La eliminación no está disponible en esta versión; solicítala al equipo de soporte.',
                                    ),
                              onTap: () => unawaited(
                                Env.isLocalMode
                                    ? _confirmDeleteLocalProfile(context, ref)
                                    : accountDeletionConfigured
                                    ? _confirmDeleteAccount(context, ref)
                                    : _requestAccountDeletionSupport(
                                        context,
                                        ref,
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _SettingsCategory(
                title: copy('Help & legal', 'Ayuda y aspectos legales'),
                subtitle: copy(
                  'Support, privacy, terms, and account assistance',
                  'Soporte, privacidad, términos y ayuda con la cuenta',
                ),
                icon: Icons.help_outline_rounded,
                accent: AppColors.memoryAmber,
                child: _Section(
                  label: copy('HELP & LEGAL', 'AYUDA Y ASPECTOS LEGALES'),
                  accentColor: AppColors.memoryAmber,
                  child: Column(
                    children: [
                      const _HelpTile(),
                      _NeonNavTile(
                        title: copy('Rate Axiomara', 'Calificar Axiomara'),
                        subtitle: copy(
                          'Open Google Play to leave an honest review.',
                          'Abre Google Play para dejar una reseña honesta.',
                        ),
                        onTap: () => unawaited(
                          _openAppListing(
                            context,
                            ref,
                            copy(
                              'Google Play could not be opened.',
                              'No se pudo abrir Google Play.',
                            ),
                          ),
                        ),
                      ),
                      _NeonNavTile(
                        title: copy('Share app', 'Compartir aplicación'),
                        subtitle: copy(
                          'Share only the Google Play link.',
                          'Comparte solo el enlace de Google Play.',
                        ),
                        onTap: () => unawaited(
                          _shareAppLink(
                            context,
                            copy(
                              'Sharing is unavailable on this device.',
                              'No se puede compartir en este dispositivo.',
                            ),
                          ),
                        ),
                      ),
                      _NeonNavTile(
                        title: copy('Privacy Policy', 'Política de privacidad'),
                        subtitle: AppUrls.privacy,
                        onTap: () => unawaited(
                          _openExternalWithFallback(
                            context: context,
                            ref: ref,
                            url: AppUrls.privacy,
                            fallbackRoute: routes.privacy,
                            failureLabel: copy(
                              'Privacy policy link unavailable.',
                              'El enlace a la política de privacidad no está disponible.',
                            ),
                          ),
                        ),
                      ),
                      _NeonNavTile(
                        title: copy(
                          'Terms of Service',
                          'Términos del servicio',
                        ),
                        onTap: () => unawaited(
                          _openExternalWithFallback(
                            context: context,
                            ref: ref,
                            url: AppUrls.terms,
                            fallbackRoute: routes.terms,
                            failureLabel: copy(
                              'Terms link unavailable.',
                              'El enlace a los términos no está disponible.',
                            ),
                          ),
                        ),
                      ),
                      _NeonNavTile(
                        title: MaterialLocalizations.of(
                          context,
                        ).licensesPageTitle,
                        onTap: () => showLicensePage(
                          context: context,
                          applicationName: 'Axiomara',
                        ),
                      ),
                      _NeonNavTile(
                        title: copy('Support', 'Soporte'),
                        subtitle: copy(
                          'Help center: ${AppUrls.support}',
                          'Centro de ayuda: ${AppUrls.support}',
                        ),
                        onTap: () => unawaited(
                          _openExternalWithFallback(
                            context: context,
                            ref: ref,
                            url: AppUrls.support,
                            fallbackRoute: routes.support,
                            failureLabel: copy(
                              'Support link unavailable.',
                              'El enlace de soporte no está disponible.',
                            ),
                          ),
                        ),
                      ),
                      _NeonNavTile(
                        title: copy('Contact Support', 'Contactar con soporte'),
                        subtitle: copy(
                          'Review app/device context before sending; no stable device ID is included.',
                          'Revisa el contexto de la aplicación y del dispositivo antes de enviarlo; no se incluye ningún identificador estable del dispositivo.',
                        ),
                        onTap: () => unawaited(
                          _contactSupportWithDiagnostics(context, ref),
                        ),
                      ),
                      _NeonNavTile(
                        title: copy(
                          'Copy Support Email',
                          'Copiar correo para soporte',
                        ),
                        subtitle: copy(
                          'Copy prefilled support email template to clipboard',
                          'Copia al portapapeles una plantilla de correo para soporte.',
                        ),
                        onTap: () =>
                            unawaited(_copySupportEmailTemplate(context)),
                      ),
                      _NeonNavTile(
                        title: copy('Copy Diagnostics', 'Copiar diagnósticos'),
                        subtitle: copy(
                          'Copy a reviewable, identifier-free support summary',
                          'Copia un resumen revisable para soporte sin identificadores.',
                        ),
                        onTap: () =>
                            unawaited(_copyDiagnosticsToClipboard(context)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (kDebugMode) ...[
                _SettingsCategory(
                  title: 'Developer & diagnostics',
                  subtitle:
                      'Internal build details, backend health, and test tools',
                  icon: Icons.developer_mode_rounded,
                  accent: AppColors.neonViolet,
                  child: Column(
                    children: <Widget>[
                      _Section(
                        label: 'RUNTIME FLAGS',
                        accentColor: AppColors.neonCyan,
                        child: Column(
                          children: <Widget>[
                            _NeonStatusTile(
                              title: 'Flavor',
                              subtitle: intelligence.environment.appFlavor,
                            ),
                            _NeonStatusTile(
                              title: 'Mock Mode',
                              subtitle: intelligence.flags.mockMode
                                  ? 'Enabled (offline local mode)'
                                  : 'Disabled',
                            ),
                            _NeonStatusTile(
                              title: 'Paywall Disabled',
                              subtitle: intelligence.flags.paywallDisabled
                                  ? 'Enabled (dev-only bypass)'
                                  : 'Disabled',
                            ),
                            _NeonStatusTile(
                              title: 'Mock Login',
                              subtitle: intelligence.flags.mockLoginEnabled
                                  ? 'Enabled'
                                  : 'Disabled',
                            ),
                            _NeonStatusTile(
                              title: 'Extended Settings',
                              subtitle: '$extendedSettingsCount loaded',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      const _SupabaseBackendHealthSection(),
                      const SizedBox(height: 10),
                      _Section(
                        label: 'DEV TOOLS',
                        accentColor: AppColors.neonViolet,
                        child: _NeonNavTile(
                          title: 'Generate Test Data',
                          subtitle:
                              '20 tasks · XP 2400 · streak 14 · energy 75%',
                          onTap: () => unawaited(
                            TestDataGenerator.generate(ref, context),
                          ),
                        ),
                      ),
                      if (hasInternalAdvisorAccess) ...[
                        const SizedBox(height: 8),
                        _Section(
                          label: 'INTERNAL DIAGNOSTICS',
                          accentColor: AppColors.memoryAmber,
                          child: _NeonNavTile(
                            title: 'Advisor Diagnostics',
                            subtitle:
                                'Admin-only product health and optimizer state',
                            onTap: () => context.push(routes.advisor),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      const _GlobalMetricsDebugSection(),
                      const SizedBox(height: 10),
                      const _AdaptiveGuidanceDebugSection(),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref, {
    required bool hasMockSignIn,
  }) async {
    final routes = ref.read(routeSurfaceProvider);
    try {
      if (hasMockSignIn) {
        ref.read(mockSignInProvider.notifier).set(false);
      } else {
        await ref.read(authServiceProvider).signOut();
      }
      if (!context.mounted) {
        return;
      }
      context.go(routes.login);
    } on Object {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Could not log out. Please try again.',
              'No se pudo cerrar sesión. Inténtalo de nuevo.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _confirmTesterReset(BuildContext context, WidgetRef ref) async {
    final routes = ref.read(routeSurfaceProvider);
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              title: Text(
                journeyText(
                  context,
                  'Clear tester data?',
                  '¿Borrar datos de prueba?',
                ),
              ),
              content: Text(
                journeyText(
                  context,
                  'This permanently removes local tasks, goals, memories, schedule history, profile progress, recovery data, logs, Assistant state, and tester settings on this device.',
                  'Esto elimina permanentemente las tareas, metas, recuerdos, historial de la agenda, progreso del perfil, datos de recuperación, registros, estado del asistente y ajustes de prueba locales de este dispositivo.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(journeyText(context, 'Cancel', 'Cancelar')),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(
                    journeyText(context, 'Clear Data', 'Borrar datos'),
                  ),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed || !context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          journeyText(
            context,
            'Purging local tester runtime data...',
            'Borrando datos locales de prueba...',
          ),
        ),
      ),
    );

    try {
      await ref.read(testerDataResetControllerProvider).reset();
      if (context.mounted) {
        context.go(routes.onboarding);
      }
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Tester data could not be cleared. Restart and retry.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _confirmClearLocalData(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final SettingsSafetyCopy copy = SettingsSafetyCopy.of(context);
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            icon: const Icon(
              Icons.phonelink_erase_rounded,
              color: AppColors.memoryAmber,
            ),
            title: Text(copy.clearDeviceTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    Env.isLocalMode
                        ? (copy.isSpanish
                              ? 'Se conserva tu perfil local. Sus datos de planificación se eliminarán de este dispositivo.'
                              : 'Your local profile is kept. Its planning data will be removed from this device.')
                        : copy.cloudAccountRemains,
                    style: const TextStyle(
                      color: AppColors.neonCyan,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TemporalStatusRow(
                    icon: Icons.history_rounded,
                    text: copy.planningRecordsRemoved,
                    color: AppColors.memoryAmber,
                  ),
                  const SizedBox(height: 10),
                  TemporalStatusRow(
                    icon: Icons.notifications_off_outlined,
                    text: copy.offlineActionsRemoved,
                    color: AppColors.memoryAmber,
                  ),
                  const SizedBox(height: 10),
                  TemporalStatusRow(
                    icon: Icons.psychology_outlined,
                    text: copy.localIntelligenceRemoved,
                    color: AppColors.memoryAmber,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    copy.localRemovalDisclosure,
                    style: const TextStyle(color: Colors.white70, height: 1.4),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                icon: const Icon(Icons.shield_outlined),
                label: Text(copy.keepLocalData),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.memoryAmber,
                ),
                icon: const Icon(Icons.phonelink_erase_rounded),
                label: Text(copy.clearThisDevice),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    try {
      final String accountId =
          ref.read(authServiceProvider).currentUser?.id.trim() ?? '';
      if (accountId.isEmpty) {
        throw StateError('No authenticated account is available.');
      }
      await ref
          .read(authSessionBoundaryCoordinatorProvider)
          .clearLocalDataForCurrentAccount(accountId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(copy.localDataCleared)));
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(copy.localDataClearFailed)));
    }
  }

  Future<void> _confirmDeleteLocalProfile(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool spanish = Localizations.localeOf(context).languageCode == 'es';
    String copy(String en, String es) => spanish ? es : en;
    final AuthServiceContract service = ref.read(authServiceProvider);
    if (service is! LocalProfileAuthService || service.currentUser == null) {
      return;
    }
    final String login = ref.read(routeSurfaceProvider).login;
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              copy(
                'Delete local profile permanently?',
                '¿Eliminar el perfil local permanentemente?',
              ),
            ),
            content: Text(
              copy(
                'This removes this profile and its saved planning data, local intelligence, private keys, and scheduled notifications from this device. There is no cloud copy or account recovery. This cannot be undone.',
                'Se eliminarán este perfil, sus datos de planificación, inteligencia local, claves privadas y notificaciones programadas de este dispositivo. No hay copia en la nube ni recuperación de cuenta. Esta acción no se puede deshacer.',
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(copy('Keep profile', 'Conservar perfil')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(copy('Delete profile', 'Eliminar perfil')),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    try {
      await service.deleteCurrentAccount(password: '');
      if (context.mounted) context.go(login);
    } on Object {
      // The persisted deletion recovery record keeps partial data closed and exposes
      // an explicit retry from the profile entry screen, including on restart.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              copy(
                'Deletion is incomplete. Return to your profile screen and retry.',
                'La eliminación no terminó. Vuelve a la pantalla de perfil y reintenta.',
              ),
            ),
          ),
        );
        context.go(login);
      }
    }
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final SettingsSafetyCopy copy = SettingsSafetyCopy.of(context);
    final routes = ref.read(routeSurfaceProvider);
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              icon: const Icon(
                Icons.person_remove_outlined,
                color: AppColors.recallRed,
              ),
              title: Text(copy.deletePermanentlyTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      copy.deletePermanentlyBody,
                      style: const TextStyle(color: Colors.white, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    TemporalStatusRow(
                      icon: Icons.cloud_off_outlined,
                      text: copy.deletedCloudCannotRestore,
                      color: AppColors.recallRed,
                    ),
                    const SizedBox(height: 10),
                    TemporalStatusRow(
                      icon: Icons.play_arrow_rounded,
                      text: copy.subscriptionNotCanceled,
                      color: AppColors.memoryAmber,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      copy.nothingDeletedYet,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                FilledButton.icon(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(copy.keepMyAccount),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.recallRed,
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: Text(copy.continueLabel),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirmed || !context.mounted) {
      return;
    }

    final String provider =
        ref
            .read(authServiceProvider)
            .currentUser
            ?.appMetadata['provider']
            ?.toString()
            .trim()
            .toLowerCase() ??
        'email';
    if (provider == 'google' || provider == 'github') {
      final String providerLabel = provider == 'google' ? 'Google' : 'GitHub';
      final bool continueToHostedPath =
          await showDialog<bool>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              icon: const Icon(Icons.verified_user_outlined),
              title: Text(copy.verifyWith(providerLabel)),
              content: Text(copy.providerDeleteBody(providerLabel)),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(copy.cancel),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(copy.continueSecurely),
                ),
              ],
            ),
          ) ??
          false;
      if (!continueToHostedPath || !context.mounted) {
        return;
      }
      await _openExternalWithFallback(
        context: context,
        ref: ref,
        url: AppUrls.deleteAccount,
        fallbackRoute: routes.deleteAccount,
        failureLabel: copy.hostedDeleteOpenFailed,
      );
      return;
    }

    bool obscurePassword = true;
    final String? password = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => TextControllerScope(
        builder: (dialogContext, controllers) {
          final passwordController = controllers.single;
          return StatefulBuilder(
            builder: (BuildContext _, StateSetter setState) {
              return AlertDialog(
                title: Text(copy.confirmDeleteTitle),
                content: TextField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: copy.accountPassword,
                    suffixIcon: IconButton(
                      tooltip: obscurePassword
                          ? copy.showPassword
                          : copy.hidePassword,
                      onPressed: () => setState(() {
                        obscurePassword = !obscurePassword;
                      }),
                      icon: Icon(
                        obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                    ),
                  ),
                  onSubmitted: (String value) {
                    Navigator.of(dialogContext).pop(value.trim());
                  },
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(copy.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(
                      dialogContext,
                    ).pop(passwordController.text.trim()),
                    child: Text(copy.deleteAccount),
                  ),
                ],
              );
            },
          );
        },
      ),
    );

    final String secret = password?.trim() ?? '';
    if (secret.isEmpty || !context.mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(copy.deletingAccount)));

    try {
      final AccountDeletionResult result = await ref
          .read(authServiceProvider)
          .deleteCurrentAccount(password: secret);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accountDeletionOutcomeMessage(result, isSpanish: copy.isSpanish),
          ),
        ),
      );
      context.go(routes.login);
    } on FirebaseAuthException catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(copy.friendlyDeleteError(error.code))),
      );
    } on Exception {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(copy.deletionFailed)));
    }
  }

  Future<void> _openAppListing(
    BuildContext context,
    WidgetRef ref,
    String failureLabel,
  ) async {
    bool opened = false;
    try {
      opened = await ref
          .read(externalUrlServiceProvider)
          .open(Uri.parse(AppUrls.googlePlay));
    } on Exception {
      // A missing or unavailable external handler is recoverable.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failureLabel)));
    }
  }

  Future<void> _shareAppLink(
    BuildContext context,
    String failureLabel,
  ) async {
    try {
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          text: AppUrls.googlePlay,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failureLabel)));
      }
    }
  }

  Future<void> _openExternalWithFallback({
    required BuildContext context,
    required WidgetRef ref,
    required String url,
    required String fallbackRoute,
    required String failureLabel,
  }) async {
    final bool opened = await ref
        .read(externalUrlServiceProvider)
        .open(Uri.parse(url));
    if (opened || !context.mounted) {
      return;
    }
    unawaited(context.push<void>(fallbackRoute));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failureLabel)));
  }

  Future<void> _requestAccountDeletionSupport(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final SettingsSafetyCopy copy = SettingsSafetyCopy.of(context);
    final Uri mail = Uri(
      scheme: 'mailto',
      path: Env.supportEmail,
      queryParameters: <String, String>{
        'subject': 'Account deletion request',
        'body': 'Please delete my Axiomara account associated with this email.',
      },
    );
    final bool opened = await ref.read(externalUrlServiceProvider).open(mail);
    if (opened || !context.mounted) {
      return;
    }
    await Clipboard.setData(
      const ClipboardData(
        text:
            'To: ${Env.supportEmail}\nSubject: Account deletion request\n\nPlease delete my Axiomara account associated with this email.',
      ),
    );
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(copy.deleteTemplateCopied)));
  }

  Future<void> _contactSupportWithDiagnostics(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool isSpanish = ChronoSparkLocalizations.of(context).isSpanish;
    try {
      final DiagnosticsContext diagnostics =
          await DiagnosticsContextService.collect();
      final String body = _buildSupportEmailBody(isSpanish, diagnostics);
      final String subject = isSpanish
          ? 'Solicitud de ayuda de Axiomara'
          : 'Axiomara support request';

      final Uri mail = Uri(
        scheme: 'mailto',
        path: Env.supportEmail,
        queryParameters: <String, String>{'subject': subject, 'body': body},
      );

      final bool opened = await ref.read(externalUrlServiceProvider).open(mail);
      if (opened || !context.mounted) {
        return;
      }
      await Clipboard.setData(
        ClipboardData(
          text: 'To: ${Env.supportEmail}\nSubject: $subject\n\n$body',
        ),
      );
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'No email app found. Support email template copied to clipboard.',
              'No se encontró una aplicación de correo. La plantilla de ayuda se copió al portapapeles.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Failed to gather diagnostics for support.',
              'No se pudieron recopilar los datos de diagnóstico para solicitar ayuda.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _copyDiagnosticsToClipboard(BuildContext context) async {
    try {
      final DiagnosticsContext diagnostics =
          await DiagnosticsContextService.collect();
      final String payload = _buildDiagnosticsPayload(diagnostics);
      await Clipboard.setData(ClipboardData(text: payload));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Diagnostics copied to clipboard.',
              'Datos de diagnóstico copiados al portapapeles.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Could not copy diagnostics. Try Contact Support instead.',
              'No se pudieron copiar los datos de diagnóstico. Prueba la opción Contactar con ayuda.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _copySupportEmailTemplate(BuildContext context) async {
    final bool isSpanish = ChronoSparkLocalizations.of(context).isSpanish;
    try {
      final DiagnosticsContext diagnostics =
          await DiagnosticsContextService.collect();
      final String body = _buildSupportEmailBody(isSpanish, diagnostics);
      final String subject = isSpanish
          ? 'Solicitud de ayuda de Axiomara'
          : 'Axiomara support request';
      final String payload =
          'To: ${Env.supportEmail}\nSubject: $subject\n\n$body';
      await Clipboard.setData(ClipboardData(text: payload));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Support email template copied to clipboard.',
              'Plantilla de ayuda copiada al portapapeles.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            journeyText(
              context,
              'Could not copy support email template.',
              'No se pudo copiar la plantilla de ayuda.',
            ),
          ),
        ),
      );
    }
  }

  String _buildSupportEmailBody(
    bool isSpanish,
    DiagnosticsContext diagnostics,
  ) {
    return (isSpanish
            ? 'Resumen del problema:\n- Qué sucedió:\n- Qué esperaba:\n- Pasos para reproducirlo:\n\n'
            : 'Issue summary:\n- What happened:\n- What I expected:\n- Steps to reproduce:\n\n') +
        _buildDiagnosticsPayload(diagnostics);
  }

  String _buildDiagnosticsPayload(DiagnosticsContext diagnostics) {
    return 'Axiomara diagnostics\n'
        'App: ${diagnostics.appName}\n'
        'Version: ${diagnostics.appVersionLabel}\n'
        'Package: ${diagnostics.packageName}\n'
        'Platform: ${diagnostics.platform}\n'
        'OS: ${diagnostics.osVersion}\n'
        'Device: ${diagnostics.model}\n'
        'Physical device: ${diagnostics.isPhysicalDevice}\n'
        'Stable device identifier: omitted by default\n';
  }
}

bool _hasSecureHttpsEndpoint(String value) {
  final Uri? uri = Uri.tryParse(value.trim());
  return uri != null && uri.hasAuthority && uri.scheme == 'https';
}
