import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/known.dart';

void main() {
  test('unknown, absent and present are told apart', () {
    const Known<int> unknown = Known.unknown();
    const Known<int> absent = Known.absent();
    const Known<int> present = Known.present(3);
    expect([unknown.isUnknown, unknown.isAbsent, unknown.isPresent], [true, false, false]);
    expect([absent.isUnknown, absent.isAbsent, absent.isPresent], [false, true, false]);
    expect([present.isUnknown, present.isAbsent, present.isPresent], [false, false, true]);
    expect(present.valueOrNull, 3);
    expect(unknown.valueOrNull, isNull);
    expect(absent.valueOrNull, isNull);
  });

  test('of: a null value is a known absence', () {
    expect(Known<int>.of(null), const Known<int>.absent());
    expect(Known<int>.of(2), const Known<int>.present(2));
  });

  test('map turns only a present value', () {
    expect(const Known<int>.present(2).map((v) => '$v'), const Known<String>.present('2'));
    expect(const Known<int>.unknown().map((v) => '$v'), const Known<String>.unknown());
    expect(const Known<int>.absent().map((v) => '$v'), const Known<String>.absent());
  });

  test('then keeps unknown unknown, and lets a present value decide', () {
    Known<String> look(int v) => v > 0 ? Known.present('$v') : const Known.absent();
    expect(const Known<int>.unknown().then(look), const Known<String>.unknown());
    expect(const Known<int>.absent().then(look), const Known<String>.absent());
    expect(const Known<int>.present(1).then(look), const Known<String>.present('1'));
    expect(const Known<int>.present(0).then(look), const Known<String>.absent());
  });

  test('equal values are equal', () {
    expect(const Known<int>.present(1), const Known<int>.present(1));
    expect(const Known<int>.present(1), isNot(const Known<int>.present(2)));
    expect(const Known<int>.unknown(), isNot(const Known<int>.absent()));
  });
}
