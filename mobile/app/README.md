# SwarmBox app

The Flutter application (Android, iOS, web, Linux desktop), identifier `dev.swarmbox.app`. For now one route, `/`: a hello
screen in the Studio's theme (Mocha / Latte), wired through Riverpod and go_router to `../packages/swarmbox_ui` and
`../packages/swarmbox_protocol`.

- Test: `flutter test` · analyze: `flutter analyze`
- Live on the web with hot reload: `sh ../scripts/dev-web.sh [PORT]` (default 9898; the box must publish the port:
  `swarmbox config set PORTS 9898` and `swarmbox reset` on the host), then http://localhost:9898/phone.html (in a phone frame:
  iPhone and Android sizes) or http://localhost:9898
- Web: `flutter build web` (`?theme=latte` opens in Latte) · Android: `flutter build apk --debug`
