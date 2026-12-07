import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/seasonal/season.dart';

void main() {
  test('la période suit la date', () {
    Season? at(int month, int day) => Season.at(DateTime(2027, month, day));
    expect(at(12, 1), Season.christmas);
    expect(at(1, 1), Season.christmas);
    expect(at(1, 2), isNull);
    expect(at(1, 20), Season.oscars);
    expect(at(2, 10), Season.valentine);
    expect(at(3, 15), Season.oscars);
    expect(at(3, 16), isNull);
    expect(at(5, 20), Season.palme);
    expect(at(8, 31), Season.summer);
    expect(at(10, 31), Season.halloween);
    expect(at(11, 30), isNull);
  });
}
