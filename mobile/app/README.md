# SwarmBox app

The Flutter application (Android, iOS, web, Linux desktop), identifier `dev.swarmbox.app`. For now one route, `/`: a hello
screen in the Studio's theme (Mocha / Latte), wired through Riverpod and go_router to `../packages/swarmbox_ui` and
`../packages/swarmbox_protocol`.

- Test: `flutter test` · analyze: `flutter analyze`
- Web: `flutter build web` (`?theme=latte` opens in Latte) · Android: `flutter build apk --debug`
