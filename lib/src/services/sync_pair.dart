/// Payload used by the Wi-Fi sync pairing QR code.
///
/// The QR is only a convenience for typing the PC address and the one-time
/// code. Authorization on the PC is still required before any transfer.
const String syncPairScheme = 'auramedia';

final RegExp _syncCodePattern = RegExp(r'^\d{6}$');

/// Builds the string encoded by the QR displayed on the sync server.
String buildSyncPairQr(String host, String code) {
  return Uri(
    scheme: syncPairScheme,
    host: 'pair',
    queryParameters: <String, String>{'host': host.trim(), 'code': code.trim()},
  ).toString();
}

/// Reads a pairing QR, accepting both the AuraMedia scheme and a plain URL.
///
/// Returns `null` when the payload is not a valid pairing code.
({String host, String code})? parseSyncPairQr(String raw) {
  final Uri? uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;

  final String code = uri.queryParameters['code']?.trim() ?? '';
  if (!_syncCodePattern.hasMatch(code)) return null;

  if (uri.scheme == syncPairScheme && uri.host == 'pair') {
    final String host = uri.queryParameters['host']?.trim() ?? '';
    if (host.isEmpty) return null;
    return (host: host, code: code);
  }

  if ((uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
    final String host = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    return (host: host, code: code);
  }

  return null;
}
