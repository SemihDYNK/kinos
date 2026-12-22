import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/widgets/shared/smooth_wheel.dart';

const frame = Duration(milliseconds: 16);

Widget app(Widget child, {bool still = false}) => MaterialApp(
    scrollBehavior: const SmoothScrollBehavior(),
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!),
    home: Scaffold(body: child));

Widget list(ScrollController controller,
        {Widget? first, double extent = 100, int count = 60}) =>
    ListView.builder(
        controller: controller,
        itemExtent: extent,
        itemCount: count,
        itemBuilder: (_, i) => i == 0 && first != null ? first : Text('$i'));

Future<void> wheel(WidgetTester tester, Offset at, double dy,
        {PointerDeviceKind kind = PointerDeviceKind.mouse}) =>
    tester.sendEventToBinding(PointerScrollEvent(
        position: at, scrollDelta: Offset(0, dy), kind: kind));

void main() {
  test('the glide covers the same distance at any refresh rate', () {
    double after(int hertz) {
      final glide = WheelGlide(0)..target = 300;
      for (var i = 0; i < hertz ~/ 10; i++) {
        glide.advance(1 / hertz);
      }
      return glide.position;
    }

    expect(after(240), closeTo(after(60), 0.01));
    expect(after(60), inExclusiveRange(200, 300));
  });

  testWidgets('a notch glides to where it used to jump, notches add up',
      (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(app(list(page)));
    await wheel(tester, const Offset(100, 200), 100);
    await tester.pump();
    final seen = <double>[page.offset];
    for (var i = 0; i < 4; i++) {
      await tester.pump(frame);
      seen.add(page.offset);
    }
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThan(seen[i - 1]));
    }
    expect(seen.last, lessThan(100));
    await wheel(tester, const Offset(100, 200), 100);
    await tester.pumpAndSettle();
    expect(page.offset, 200);

    // En sens inverse, la page repart de là où elle est.
    await wheel(tester, const Offset(100, 200), 300);
    await tester.pump();
    await tester.pump(frame * 2);
    final turn = page.offset;
    await wheel(tester, const Offset(100, 200), -100);
    await tester.pumpAndSettle();
    expect(page.offset, closeTo(turn - 100, 1));
  });

  testWidgets('it stops at both ends', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(app(list(page)));
    await wheel(tester, const Offset(100, 200), 99999);
    await tester.pumpAndSettle();
    expect(page.offset, page.position.maxScrollExtent);
    await wheel(tester, const Offset(100, 200), -99999);
    await tester.pumpAndSettle();
    expect(page.offset, 0);
  });

  testWidgets('the inner list first, then the page once it is at its end',
      (tester) async {
    final page = ScrollController();
    final inner = ScrollController();
    addTearDown(page.dispose);
    addTearDown(inner.dispose);
    await tester.pumpWidget(app(list(page,
        extent: 300, first: list(inner, extent: 100, count: 5))));
    await wheel(tester, const Offset(100, 100), 500);
    await tester.pumpAndSettle();
    expect(inner.offset, 200);
    expect(page.offset, 0);
    await wheel(tester, const Offset(100, 100), 50);
    await tester.pumpAndSettle();
    expect(page.offset, 50);
  });

  testWidgets('a horizontal row lets the page scroll', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(app(list(page,
        extent: 300,
        first: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: 50,
            itemBuilder: (_, i) => SizedBox(width: 100, child: Text('r$i'))))));
    await wheel(tester, const Offset(100, 100), 100);
    await tester.pumpAndSettle();
    expect(page.offset, 100);
  });

  testWidgets('another scroll takes over, a closed page leaves no error',
      (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(app(list(page)));
    await wheel(tester, const Offset(100, 200), 400);
    await tester.pump();
    await tester.pump(frame);
    page.animateTo(1000,
        duration: const Duration(milliseconds: 200), curve: Curves.linear);
    await tester.pumpAndSettle();
    expect(page.offset, 1000);
    await wheel(tester, const Offset(100, 200), 400);
    await tester.pump();
    await tester.pump(frame);
    await tester.pumpWidget(app(const SizedBox()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('trackpad and reduced motion stay immediate', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(app(list(page)));
    await wheel(tester, const Offset(100, 200), 40,
        kind: PointerDeviceKind.trackpad);
    expect(page.offset, 40);
    await tester.pumpWidget(app(list(page), still: true));
    await wheel(tester, const Offset(100, 200), 100);
    expect(page.offset, 140);
  });

  testWidgets('a text field scrolls before the page', (tester) async {
    final page = ScrollController();
    final text = TextEditingController(text: 'ligne\n' * 40);
    addTearDown(page.dispose);
    addTearDown(text.dispose);
    await tester.pumpWidget(app(list(page,
        extent: 200, first: TextField(controller: text, maxLines: 5))));
    await wheel(tester, const Offset(100, 50), 60);
    await tester.pumpAndSettle();
    expect(page.offset, 0);
  });
}
