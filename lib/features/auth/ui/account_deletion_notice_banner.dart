import 'package:fantastic_guacamole/state/providers/account_deletion_notice_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the pending account-deletion outcome on the sign-in screen.
///
/// It reads the message from [accountDeletionNoticeProvider], so every
/// sign-in screen instance shows the same message until the user taps OK.
class AccountDeletionNoticeBanner extends ConsumerWidget {
  const AccountDeletionNoticeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? message = ref.watch(accountDeletionNoticeProvider);
    if (message == null) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Material(
          key: const ValueKey('account-deletion-outcome-banner'),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded),
                      const SizedBox(width: 12),
                      Expanded(child: Text(message)),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const ValueKey('account-deletion-outcome-dismiss'),
                    onPressed: () => ref
                        .read(accountDeletionNoticeProvider.notifier)
                        .dismiss(),
                    child: Text(
                      MaterialLocalizations.of(context).okButtonLabel,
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
