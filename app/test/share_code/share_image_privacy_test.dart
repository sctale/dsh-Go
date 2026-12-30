// Shared pictures lose metadata before leaving the app: no EXIF/GPS in JPEG,
// no text/EXIF/time chunks in PNG.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_app/share_code/image_shrink.dart';
import 'package:dsh_app/share_code/jpeg_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('small shared images lose EXIF/GPS and PNG text metadata', (tester) async {
    final rgba = Uint8List(8 * 8 * 4);
    for (var i = 0; i < rgba.length; i += 4) {
      rgba[i] = 40;
      rgba[i + 1] = 120;
      rgba[i + 2] = 220;
      rgba[i + 3] = 255;
    }
    final jpeg = encodeJpeg(rgba, 8, 8);
    expect(jpeg.length, lessThan(360 * 1024));
    final exif = [0x45, 0x78, 0x69, 0x66, 0, 0, ...'GPSLatitude=39.9'.codeUnits];
    final app1 = [0xFF, 0xE1, ((exif.length + 2) >> 8) & 0xFF, (exif.length + 2) & 0xFF, ...exif];
    final dirty = Uint8List.fromList([...jpeg.take(2), ...app1, ...jpeg.skip(2)]);
    expect(String.fromCharCodes(dirty), contains('Exif'));

    final cleaned = stripImageMetadata(dirty, 'image/jpeg')!;
    expect(cleaned.length, dirty.length - app1.length);
    expect(String.fromCharCodes(cleaned), isNot(contains('Exif')));
    final shrunk = await tester.runAsync(() => shrinkImage(dirty));
    expect(shrunk, isNotNull);
    expect(shrunk!.mediaType, 'image/jpeg');
    expect(String.fromCharCodes(shrunk.bytes), isNot(contains('Exif')));
    expect(shrunk.bytes.length, lessThan(dirty.length));

    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
    );
    final text = [...'Comment'.codeUnits, 0, ...'secret-note'.codeUnits];
    final chunk = [
      (text.length >> 24) & 0xFF,
      (text.length >> 16) & 0xFF,
      (text.length >> 8) & 0xFF,
      text.length & 0xFF,
      ...'tEXt'.codeUnits,
      ...text,
      0,
      0,
      0,
      0,
    ];
    final iend = png.length - 12;
    final dirtyPng = Uint8List.fromList([...png.sublist(0, iend), ...chunk, ...png.sublist(iend)]);
    expect(String.fromCharCodes(dirtyPng), contains('secret-note'));
    final cleanedPng = stripImageMetadata(dirtyPng, 'image/png')!;
    expect(String.fromCharCodes(cleanedPng), isNot(contains('secret-note')));
    expect(cleanedPng, png);
  });
}
