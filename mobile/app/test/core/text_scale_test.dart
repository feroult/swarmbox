import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/main.dart' show debugTextScale, withTextScale;

void main() {
  test('?textScale= forces a positive text scale and ignores anything else', () {
    expect(debugTextScale({'textScale': '2'}), 2);
    expect(debugTextScale({'textScale': '0'}), isNull);
    expect(debugTextScale({'textScale': 'big'}), isNull);
    expect(debugTextScale({}), isNull);
  });

  testWidgets('the forced scale reaches the widgets below, which still follow the window', (tester) async {
    TextScaler? scaler;
    Size? size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      withTextScale(
        2,
        Builder(
          builder: (context) {
            scaler = MediaQuery.textScalerOf(context);
            size = MediaQuery.sizeOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scaler?.scale(10), 20);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 844);
    await tester.pump();
    expect(size, const Size(390, 844));
  });
}
