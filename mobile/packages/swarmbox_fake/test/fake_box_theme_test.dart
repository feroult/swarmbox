import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

/// The demo box's theme family of 1.12 (04 §4.9): meta says it, and a change is one box.theme.
void main() {
  test('the box shows the Studio\'s default family, and a change is in meta and on the journal', () async {
    final box = FakeBox.design();
    addTearDown(box.close);
    expect(box.meta.theme, BoxTheme.catppuccin);
    final heard = <BoxEvent>[];
    box.events.listen(heard.add);
    box.setTheme(BoxTheme.tokyoNight);
    expect(box.meta.theme, BoxTheme.tokyoNight);
    expect(heard.single.data, const EventData.boxTheme(BoxThemeChanged(theme: BoxTheme.tokyoNight)));
  });
}
