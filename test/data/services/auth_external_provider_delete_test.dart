import 'package:fantastic_guacamole/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Google and GitHub accounts delete without an Axiomara password', () {
    expect(AuthService.isExternalSignInProvider('google'), isTrue);
    expect(AuthService.isExternalSignInProvider(' GitHub '), isTrue);
  });

  test('email and unknown accounts still need their password', () {
    expect(AuthService.isExternalSignInProvider('email'), isFalse);
    expect(AuthService.isExternalSignInProvider(null), isFalse);
    expect(AuthService.isExternalSignInProvider(''), isFalse);
    expect(AuthService.isExternalSignInProvider('apple'), isFalse);
  });
}
