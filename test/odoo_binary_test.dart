import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_binary.dart';

// 1x1 PNG.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

// Byte-for-byte the shape Odoo 20's `AvatarMixin._avatar_generate_svg` emits.
final _svg = base64Encode(
  utf8.encode(
    '<?xml version="1.0" encoding="UTF-8" ?>'
    '<svg height="180" width="180" xmlns="http://www.w3.org/2000/svg" '
    'xmlns:xlink="http://www.w3.org/1999/xlink">'
    '<rect fill="#875a7b" height="180" width="180"/>'
    '<text fill="#ffffff" font-size="96" text-anchor="middle" x="90" y="125" '
    'font-family="sans-serif">A</text></svg>',
  ),
);

void main() {
  group('odooImageToBase64', () {
    test('reads the bare base64 string Odoo 16-19 return', () {
      expect(odooImageToBase64(_png), _png);
    });

    test('reads the {filename, content, size} map Odoo 20 returns', () {
      expect(
        odooImageToBase64({'filename': 'me.png', 'content': _png, 'size': 70}),
        _png,
      );
    });

    test('reads the map when Odoo 20 omits an empty filename', () {
      expect(odooImageToBase64({'content': _png, 'size': 70}), _png);
    });

    test('strips a data URI prefix', () {
      expect(odooImageToBase64('data:image/png;base64,$_png'), _png);
    });

    test('returns null for an empty field', () {
      expect(odooImageToBase64(false), isNull);
      expect(odooImageToBase64(null), isNull);
      expect(odooImageToBase64(''), isNull);
      expect(odooImageToBase64('false'), isNull);
      expect(odooImageToBase64({'content': '', 'size': 0}), isNull);
      expect(odooImageToBase64({'size': 0}), isNull);
    });

    test('returns null for a shape it does not recognise', () {
      expect(odooImageToBase64(42), isNull);
      expect(odooImageToBase64(['x']), isNull);
    });

    test('treats the Odoo 20 generated SVG avatar as no photo', () {
      // Bare string, and the map Odoo 20 actually sends (filename named).
      expect(odooImageToBase64(_svg), isNull);
      expect(
        odooImageToBase64({
          'filename': 'avatar_A.svg',
          'content': _svg,
          'size': 300,
        }),
        isNull,
      );
    });

    test('drops an SVG by filename even when the bytes are not sniffable', () {
      expect(
        odooImageToBase64({'filename': 'logo.SVG', 'content': _png}),
        isNull,
      );
    });

    test('does not mistake a raster photo for an SVG', () {
      expect(odooImageToBase64({'filename': 'a.jpg', 'content': _png}), _png);
    });

    test('tolerates a payload shorter than one base64 quantum', () {
      expect(odooImageToBase64('abc'), 'abc');
    });
  });

  group('odooImageToBytes', () {
    test('decodes both shapes to the same bytes', () {
      final fromString = odooImageToBytes(_png);
      final fromMap = odooImageToBytes({'content': _png, 'size': 70});
      expect(fromString, isNotNull);
      expect(fromString, base64Decode(_png));
      expect(fromMap, fromString);
    });

    test('returns null for no photo, an SVG, or invalid base64', () {
      expect(odooImageToBytes(false), isNull);
      expect(odooImageToBytes(_svg), isNull);
      expect(odooImageToBytes('not*base64!'), isNull);
    });
  });
}
