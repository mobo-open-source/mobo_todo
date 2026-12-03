import 'dart:io';

/// Whether [host] only means something inside a local network: a private,
/// loopback or link-local address, `localhost`, a `.local`-style name, or a
/// bare hostname with no dot in it.
bool isLocalNetworkHost(String host) {
  final name = host.toLowerCase();
  if (name == 'localhost' || (!name.contains('.') && !name.contains(':'))) {
    return true;
  }
  for (final suffix in const ['.local', '.lan', '.internal', '.home.arpa']) {
    if (name.endsWith(suffix)) return true;
  }

  final address = InternetAddress.tryParse(name);
  if (address == null) return false;
  if (address.isLoopback || address.isLinkLocal) return true;

  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv6) {
    return (bytes[0] & 0xfe) == 0xfc; // fc00::/7, unique local
  }
  return bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] == 192 && bytes[1] == 168);
}

/// The message for a socket error that says the server's address cannot be
/// reached at all — "network is unreachable" ([networkDown]) or "no route to
/// host".
///
/// Neither means the internet is down. A server on a local address is out of
/// reach whenever the device is on another network (mobile data, a guest
/// Wi-Fi) or the server is off, however good the internet is; and "no route to
/// host" is the network telling the device that *that host* does not answer.
/// Only "network is unreachable" towards an address on the internet means the
/// device has no connection to speak of.
String serverUnreachableMessage(String serverUrl, {required bool networkDown}) {
  final uri = Uri.tryParse(serverUrl);
  final host = uri?.host ?? '';
  final shown = host.isEmpty
      ? serverUrl
      : (uri!.hasPort ? '$host:${uri.port}' : host);

  if (isLocalNetworkHost(host)) {
    return 'Cannot reach $shown. Make sure the server is running and that '
        'your device is on the same Wi-Fi or VPN as the server.';
  }
  if (networkDown) {
    return 'No internet connection. Please check your network settings and '
        'try again.';
  }
  return 'Cannot reach $shown. The server may be down or the address may '
      'be wrong. Please check the URL and try again.';
}
