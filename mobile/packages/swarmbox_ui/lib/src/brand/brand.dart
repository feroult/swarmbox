import 'dart:ui' show Color;

/// The colours of the SwarmBox logo (swarmbox.dev's favicon, `site/favicon.svg`): the cube's faces and the four agents
/// on its top. They are the brand's, the same in every theme, and only the cube uses them (05-design-system: colour
/// means state everywhere else).
abstract final class SbBrand {
  /// The top face.
  static const Color lilac = Color(0xFFC4B5FD);

  /// The left face.
  static const Color violet = Color(0xFF7C3AED);

  /// The right face.
  static const Color indigo = Color(0xFF4C1D95);

  /// The well on the top face, where the agents sit.
  static const Color ink = Color(0xFF140C24);

  /// The four agents, back to front: cyan, peach, mint, amber.
  static const Color agentCyan = Color(0xFF67E8F9);
  static const Color agentPeach = Color(0xFFF4A27F);
  static const Color agentMint = Color(0xFF6EE7B7);
  static const Color agentAmber = Color(0xFFFBBF24);
}
