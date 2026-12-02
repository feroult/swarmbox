import 'dart:ui' show Color;

/// The colours of the SwarmBox logo (swarmbox.dev's favicon, `site/favicon.svg`): the 3D cockpit box and the four
/// agents inside its visor. They are the brand's, the same in every theme, and only the logo uses them
/// (05-design-system: colour means state everywhere else).
abstract final class SbBrand {
  /// The top bevel highlight lilac.
  static const Color lilac = Color(0xFFC4B5FD);

  /// The front face of the box.
  static const Color violet = Color(0xFF7C3AED);

  /// The 3D lower chassis shadow.
  static const Color indigo = Color(0xFF3B1775);

  /// The recessed dark visor where the four agents sit.
  static const Color ink = Color(0xFF11111B);

  /// The four agents inside the visor: peach, cyan, mint, amber.
  static const Color agentCyan = Color(0xFF67E8F9);
  static const Color agentPeach = Color(0xFFF4A27F);
  static const Color agentMint = Color(0xFF6EE7B7);
  static const Color agentAmber = Color(0xFFFBBF24);
}
