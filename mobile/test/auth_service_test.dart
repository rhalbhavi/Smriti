import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/auth_service.dart';

void main() {
  group('AuthService phone formatting', () {
    test('normalizes an Indian national number to E.164', () {
      expect(AuthService.normalizePhone('+91', '98765 43210'), '+919876543210');
    });

    test('accepts a complete number that matches the selected code', () {
      expect(AuthService.normalizePhone('+91', '+91 98765-43210'),
          '+919876543210');
    });

    test('rejects an invalid Indian mobile number', () {
      expect(
        () => AuthService.normalizePhone('+91', '1234567890'),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a number with a mismatched country code', () {
      expect(
        () => AuthService.normalizePhone('+91', '+44 7700 900123'),
        throwsA(isA<FormatException>()),
      );
    });

    test('normalizes a UK trunk prefix', () {
      expect(
          AuthService.normalizePhone('+44', '07700 900123'), '+447700900123');
    });

    test('normalizes phone changes only with an international prefix', () {
      expect(AuthService.normalizeInternationalPhone('+1 (415) 555-0123'),
          '+14155550123');
      expect(
        () => AuthService.normalizeInternationalPhone('4155550123'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
