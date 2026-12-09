import 'package:fantastic_guacamole/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Google and GitHub accounts delete without an Axiomara password', () {
    expect(AuthService.isExternalSignInMethod('google'), isTrue);
    expect(AuthService.isExternalSignInMethod(' GitHub '), isTrue);
  });

  test('email and unknown accounts still need their password', () {
    expect(AuthService.isExternalSignInMethod('email'), isFalse);
    expect(AuthService.isExternalSignInMethod(null), isFalse);
    expect(AuthService.isExternalSignInMethod(''), isFalse);
    expect(AuthService.isExternalSignInMethod('apple'), isFalse);
  });
}
