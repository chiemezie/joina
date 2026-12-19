import 'package:flutter_test/flutter_test.dart';
import 'package:joina/auth/validators.dart';

void main() {
  test('full name needs first and last name', () {
    expect(Validators.fullName('Ada'), isNotNull);
    expect(Validators.fullName('  Ada   Okafor '), isNull);
  });

  test('password needs 8 characters with letters and numbers', () {
    expect(Validators.password('abcdefgh'), isNotNull);
    expect(Validators.password('12345678'), isNotNull);
    expect(Validators.password('abc123'), isNotNull);
    expect(Validators.password('abcd1234'), isNull);
  });

  test('code is exactly 6 digits', () {
    expect(Validators.code('12345'), isNotNull);
    expect(Validators.code('12345a'), isNotNull);
    expect(Validators.code('123456'), isNull);
  });

  test('email shape', () {
    expect(Validators.email('a@b'), isNotNull);
    expect(Validators.email('ada@example.com'), isNull);
  });
}
