import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:swarmbox_client/swarmbox_client.dart';

/// Where Access sends the sign-in back (plan D-m): the app's own scheme, which the Access application allows exactly
/// (`AndroidManifest.xml` routes it to flutter_web_auth_2's callback activity; iOS needs nothing for
/// ASWebAuthenticationSession).
final accessRedirect = Uri.parse('dev.swarmbox.app:/oauth/callback');

/// The system browser for the Access sign-in: ASWebAuthenticationSession on iOS, Custom Tabs on Android (a test gives
/// one that signs in by itself).
final browserLoginProvider = Provider<BrowserLogin>(
  (ref) =>
      (url, {required callbackScheme}) async =>
          Uri.parse(await FlutterWebAuth2.authenticate(url: url.toString(), callbackUrlScheme: callbackScheme)),
);
