import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/util/request_trace.dart';

void main() {
  test('le chemin relevé ne garde ni identifiant ni paramètre', () {
    final url = Uri.parse('https://media.example/jellyfin/Items/'
        '0123456789abcdef0123456789abcdef/Images/Primary'
        '?tag=abc&api_key=secret&fillHeight=520');
    final shape = RequestTrace.shape(url);
    expect(shape, '/jellyfin/Items/{id}/Images/Primary');
    expect(shape, isNot(contains('secret')));
  });

  test('les identifiants avec tirets sont masqués aussi', () {
    expect(
        RequestTrace.shape(Uri.parse(
            'https://media.example/Users/01234567-89ab-cdef-0123-456789abcdef/Items/Resume')),
        '/Users/{id}/Items/Resume');
  });
}
