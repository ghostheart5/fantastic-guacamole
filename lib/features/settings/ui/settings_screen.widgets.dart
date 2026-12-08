part of 'settings_screen.dart';

String _localizedPlanStatus(BuildContext context, String status) {
  final String spanish = switch (status) {
    'Local profile' => 'Perfil local',
    'Test subscription active' => 'Suscripción de prueba activa',
    'Billing test ready' => 'Prueba de facturación lista',
    'Plans unavailable' => 'Planes no disponibles',
    'Unlocked for testing' => 'Desbloqueado para pruebas',
    'Premium active' => 'Premium activo',
    'No active subscription' => 'Sin suscripción activa',
    _ => status,
  };
  return journeyText(context, status, spanish);
}

String _localizedPlanDetail(BuildContext context, String detail) {
  final String spanish = switch (detail) {
    'Google Play license testing. Use a test payment method. Choose a step and the Assistant can use AI chat after you review the app context and confirm the credit price. On this device · free stays available.' =>
      'Pruebas de licencia de Google Play. Usa un método de pago de prueba. Elegir un paso y el asistente pueden usar el chat con IA después de que revises el contexto y confirmes el precio en créditos. «En este dispositivo · gratis» sigue disponible.',
    'Google Play license testing. Use a test payment method. AI and credit spending remain unavailable.' =>
      'Pruebas de licencia de Google Play. Usa un método de pago de prueba. La IA y el gasto de créditos siguen sin estar disponibles.',
    'Your profile and plans are stored on this device. No subscription is required.' =>
      'Tu perfil y tus planes se guardan en este dispositivo. No se requiere suscripción.',
    'Subscriptions are disabled while launch-readiness work is completed.' =>
      'Las suscripciones están desactivadas mientras finaliza la preparación del lanzamiento.',
    'This QA build bypasses premium restrictions and does not use live billing.' =>
      'Esta compilación de pruebas omite las restricciones premium y no usa facturación real.',
    'Premium features are currently unlocked for this account.' =>
      'Las funciones premium están desbloqueadas para esta cuenta.',
    'You have no active subscription. Review available plans and Google Play pricing before purchasing.' =>
      'No tienes una suscripción activa. Revisa los planes disponibles y los precios de Google Play antes de comprar.',
    _ => detail,
  };
  return journeyText(context, detail, spanish);
}

class _Section extends StatelessWidget {
  const _Section({
    required this.label,
    required this.child,
    required this.accentColor,
  });
  final String label;
  final Widget child;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF050D1A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.06),
            blurRadius: 16,
            spreadRadius: -2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                Container(
                  width: 2,
                  height: 12,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0,
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          child,
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _PlanAndCreditsCard extends StatelessWidget {
  const _PlanAndCreditsCard({
    required this.planStatus,
    required this.planDetail,
    required this.creditLabel,
    required this.creditValue,
    required this.creditDetail,
    required this.onOpenPlan,
    required this.onOpenCredits,
  });

  final String planStatus;
  final String planDetail;
  final String creditLabel;
  final String creditValue;
  final String creditDetail;
  final VoidCallback onOpenPlan;
  final VoidCallback onOpenCredits;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            AppColors.neonViolet.withValues(alpha: .18),
            const Color(0xEE071326),
            AppColors.neonCyan.withValues(alpha: .13),
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.neonViolet.withValues(alpha: .42)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.neonViolet.withValues(alpha: .1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            journeyText(context, 'PLAN & CREDITS', 'PLANES Y CRÉDITOS'),
            style: const TextStyle(
              color: AppColors.neonCyan,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            journeyText(context, 'Access and usage', 'Acceso y uso'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 14),
          _SettingsAccessEntry(
            key: const Key('settings_manage_plan'),
            icon: Icons.workspace_premium_rounded,
            accent: AppColors.memoryAmber,
            eyebrow: journeyText(context, 'SUBSCRIPTION', 'SUSCRIPCIÓN'),
            title: planStatus,
            subtitle: planDetail,
            actionLabel: journeyText(
              context,
              'Manage plan',
              'Administrar plan',
            ),
            onTap: onOpenPlan,
          ),
          const SizedBox(height: 9),
          _SettingsAccessEntry(
            key: const Key('settings_view_credits'),
            icon: Icons.auto_awesome_rounded,
            accent: AppColors.neonCyan,
            eyebrow: creditLabel.toUpperCase(),
            title: creditValue,
            subtitle: creditDetail,
            actionLabel: journeyText(context, 'View credits', 'Ver créditos'),
            onTap: onOpenCredits,
          ),
        ],
      ),
    );
  }
}

class _SettingsAccessEntry extends StatelessWidget {
  const _SettingsAccessEntry({
    super.key,
    required this.icon,
    required this.accent,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String eyebrow;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: .3)),
                ),
                child: Icon(icon, color: accent, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      eyebrow,
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF95A3BF),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: <Widget>[
                  Icon(Icons.arrow_forward_rounded, color: accent, size: 18),
                  const SizedBox(height: 3),
                  Text(
                    actionLabel,
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsCategory extends StatelessWidget {
  const _SettingsCategory({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.child,
    this.initiallyExpanded = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Widget child;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE8050D1A),
      borderRadius: BorderRadius.circular(8),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: accent.withValues(alpha: .35)),
          ),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: accent.withValues(alpha: .2)),
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          title: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(
              color: Color(0xFF8C99B5),
              fontSize: 12,
              height: 1.3,
            ),
          ),
          iconColor: accent,
          collapsedIconColor: const Color(0xFF8390AA),
          children: <Widget>[child],
        ),
      ),
    );
  }
}

class _FormAppearanceSetting extends ConsumerStatefulWidget {
  const _FormAppearanceSetting();

  @override
  ConsumerState<_FormAppearanceSetting> createState() =>
      _FormAppearanceSettingState();
}

class _FormAppearanceSettingState
    extends ConsumerState<_FormAppearanceSetting> {
  bool _saving = false;

  Future<void> _save(AppThemeEntity theme) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(themeActionsProvider).save(theme);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              journeyText(
                context,
                'Appearance could not be saved. Your previous setting is unchanged.',
                'No se pudo guardar la apariencia. Se conserva el ajuste anterior.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String copy(String english, String spanish) =>
        journeyText(context, english, spanish);
    final AppThemeEntity? saved = ref.watch(currentThemeProvider).asData?.value;
    final List<AppThemeEntity> choices = <AppThemeEntity>[
      AppThemeEntity.dark(),
      AppThemeEntity.light(),
      AppThemeEntity.matchDevice,
    ];
    final String selected = (saved?.followsDevice ?? false)
        ? AppThemeEntity.matchDevice.id
        : (saved?.isDark ?? true)
        ? 'dark'
        : 'light';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  copy('Appearance', 'Apariencia'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey((selected, _saving)),
                  initialValue: selected,
                  isExpanded: true,
                  itemHeight: null,
                  items: <DropdownMenuItem<String>>[
                    for (final AppThemeEntity choice in choices)
                      DropdownMenuItem<String>(
                        value: choice.id,
                        child: Text(switch (choice.id) {
                          'dark' => copy('Dark', 'Oscura'),
                          'light' => copy('Light', 'Clara'),
                          _ => copy('Match device', 'Igual que el dispositivo'),
                        }),
                      ),
                  ],
                  onChanged: _saving || saved == null
                      ? null
                      : (String? id) {
                          if (id == null || id == selected) return;
                          unawaited(
                            _save(
                              choices.firstWhere((choice) => choice.id == id),
                            ),
                          );
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            copy(
              'Forms and cards follow your choice. The navy page backgrounds stay dark.',
              'Los formularios y las tarjetas siguen tu elección. Los fondos azul marino siguen oscuros.',
            ),
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _NeonToggleTile extends StatelessWidget {
  const _NeonToggleTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: value,
                onChanged: onChanged,
                activeThumbColor: AppColors.neonCyan,
                activeTrackColor: AppColors.neonCyan.withValues(alpha: 0.3),
                inactiveTrackColor: Colors.white12,
                inactiveThumbColor: Colors.white38,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the in-app Help screen; Back returns to Settings.
List<Widget> _appListingTiles(
  BuildContext context,
  WidgetRef ref,
  String Function(String, String) copy,
) => [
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
];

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

Future<void> _shareAppLink(BuildContext context, String failureLabel) async {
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

class _HelpTile extends StatelessWidget {
  const _HelpTile();

  @override
  Widget build(BuildContext context) => _NeonNavTile(
    title: journeyText(context, 'Help', 'Ayuda'),
    subtitle: journeyText(
      context,
      'How each screen and reminders work. You can search.',
      'Cómo funcionan cada pantalla y los recordatorios. Puedes buscar.',
    ),
    onTap: () => openHelpScreen(context),
  );
}

class _NeonNavTile extends StatelessWidget {
  const _NeonNavTile({required this.title, required this.onTap, this.subtitle});
  final String title;
  final VoidCallback onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return SmartPressable(
      semanticLabel: subtitle == null ? title : '$title. $subtitle',
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle ?? '',
                        maxLines: 3,
                        softWrap: true,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white38, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _NeonStatusTile extends StatelessWidget {
  const _NeonStatusTile({
    required this.title,
    required this.subtitle,
    this.subtitleMaxLines = 2,
  });

  final String title;
  final String subtitle;
  final int? subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                Text(
                  subtitle,
                  maxLines: subtitleMaxLines,
                  softWrap: true,
                  overflow: subtitleMaxLines == null
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
