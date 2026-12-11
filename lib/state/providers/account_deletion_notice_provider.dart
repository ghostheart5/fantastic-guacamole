import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds the account-deletion outcome message across sign-out.
///
/// Deleting an account signs the user out, which replaces the settings
/// screen (and its messenger) before the outcome can be shown there. The
/// settings screen publishes the message here and the sign-in screen shows
/// it until the user dismisses it.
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

  /// Returns the pending message once and clears it.
  String? take() {
    final String? message = state;
    state = null;
    return message;
  }
}
