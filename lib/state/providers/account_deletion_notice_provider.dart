import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds the account-deletion outcome message across sign-out.
///
/// Deleting an account signs the user out, which replaces the settings
/// screen before the outcome can be shown there. The settings screen
/// publishes the message here and the sign-in screen keeps showing it until
/// the user taps OK or starts signing in again.
final accountDeletionNoticeProvider =
    NotifierProvider<AccountDeletionNotice, String?>(AccountDeletionNotice.new);

class AccountDeletionNotice extends Notifier<String?> {
  @override
  String? build() => null;

  void publish(String message) {
    final String trimmed = message.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state = trimmed;
  }

  void dismiss() => state = null;
}
