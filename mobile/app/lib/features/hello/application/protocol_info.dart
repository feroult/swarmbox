import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// What the app knows of the protocol it speaks, for the screens (which never
/// import swarmbox_protocol themselves: 02-project-structure.md).
typedef ProtocolInfo = ({String version, String basePath});

final protocolInfoProvider = Provider<ProtocolInfo>((ref) => (version: protocolVersion, basePath: apiBasePath));
