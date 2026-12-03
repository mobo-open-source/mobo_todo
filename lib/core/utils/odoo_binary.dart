import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Normalizes the value Odoo returns for an image field (`image_1920`, ...).
///
/// Odoo 16–19 return a binary field over RPC as a bare base64 string, or
/// `false` when empty. Odoo 20 rewrote `Binary` (`odoo/orm/fields_binary.py`):
/// `read` / `search_read` now return
/// `{'filename': 'x.png', 'content': '<base64>', 'size': 1234}`, and
/// `filename` is left out when it is empty. Reading the value as a `String`
/// therefore throws on 20 and, inside the callers' catch blocks, silently
/// leaves the avatar on its placeholder.
///
/// Checking the shape instead of the server version keeps this right for a
/// session whose version was never resolved. Writing is unaffected: Odoo 20
/// still accepts a bare base64 string.
///
/// Returns the base64 payload of a raster image, or `null` when there is no
/// usable photo: `false`, empty, an unrecognised shape, or an SVG. Odoo 20
/// stores a generated initials avatar (`avatar_X.svg`) in `image_1920` for
/// every internal user who has not uploaded a photo, where earlier releases
/// left the field `false`. `MemoryImage` cannot decode SVG and would paint a
/// blank circle, so it counts as "no photo" and shows the placeholder, exactly
/// as it did on 16–19.
String? odooImageToBase64(dynamic value) {
  var data = value;
  var filename = '';
  if (data is Map) {
    filename = data['filename']?.toString() ?? '';
    data = data['content'];
  }
  if (data is! String) return null;

  var base64 = data.trim();
  if (base64.isEmpty || base64 == 'false') return null;
  // Tolerate a data URI; base64 itself never contains a comma.
  if (base64.startsWith('data:')) {
    base64 = base64.substring(base64.indexOf(',') + 1);
    if (base64.isEmpty) return null;
  }

  if (filename.toLowerCase().endsWith('.svg') || _looksLikeSvg(base64)) {
    return null;
  }
  return base64;
}

/// Decoded bytes of [odooImageToBase64], or `null` when there is no usable
/// photo or the payload is not valid base64.
Uint8List? odooImageToBytes(dynamic value) {
  final base64 = odooImageToBase64(value);
  if (base64 == null) return null;
  try {
    final bytes = base64Decode(base64);
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

/// Whether the base64 payload starts like an SVG document.
///
/// Decodes only the first few dozen bytes: the avatar is megabytes of base64
/// and this runs from widget builds.
bool _looksLikeSvg(String base64) {
  // A base64 quantum is 4 characters; trim so the prefix decodes cleanly.
  var length = math.min(base64.length, 160);
  length -= length % 4;
  if (length == 0) return false;
  try {
    final head = utf8.decode(
      base64Decode(base64.substring(0, length)),
      allowMalformed: true,
    );
    return head.contains('<svg') || head.trimLeft().startsWith('<?xml');
  } catch (_) {
    return false;
  }
}
