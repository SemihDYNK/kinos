import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/screens/video_player/components/pointer_clicks.dart';
import 'package:kinos/theme/app_theme.dart';

void main() {
  testWidgets('a double click never triggers the single click', (tester) async {
    var clicks = 0;
    var doubles = 0;
    final pointer =
        PointerClicks(onClick: () => clicks++, onDoubleClick: () => doubles++);
    const wait = Duration(milliseconds: 20);

    pointer.press();
    expect(clicks, 0);
    await tester.pump(AppDurations.doubleClick + wait);
    expect((clicks, doubles), (1, 0));

    pointer.press();
    await tester.pump(const Duration(milliseconds: 120));
    pointer.press();
    await tester.pump(AppDurations.doubleClick + wait);
    expect((clicks, doubles), (1, 1));

    pointer.press();
    pointer.dispose();
    await tester.pump(AppDurations.doubleClick + wait);
    expect((clicks, doubles), (1, 1));
  });
}
