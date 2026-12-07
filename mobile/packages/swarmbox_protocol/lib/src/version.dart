/// The path prefix of the Mobile API this app speaks.
const String apiBasePath = '/m/v1';

/// The version of the Mobile API this app implements, `major.minor`.
///
/// The major is the one in [apiBasePath]; a minor adds fields and endpoints
/// and never breaks an older app (04-contracts.md §4.1).
const String protocolVersion = '1.15';
