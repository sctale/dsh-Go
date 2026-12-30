// Pictures for a shared conversation: the long side at most 1600, JPEG (PNG
// where they are see-through), so a conversation file stays small enough to
// send in a chat app.

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../state/attachments.dart' show inlineImageType;
import 'jpeg_encoder.dart';

/// Longest side of a shared picture.
const sharedImageMaxSide = 1600;

/// A picture that already fits and is at most this large goes as it is.
const _keepBytes = 360 * 1024;

const _quality = 82;

/// A picture ready for the file.
typedef ShrunkImage = ({Uint8List bytes, String mediaType, int width, int height});

/// [bytes] fitted to [sharedImageMaxSide]: kept when it already fits and is
/// small, else scaled and re-encoded. Null when it can't be decoded.
Future<ShrunkImage?> shrinkImage(Uint8List bytes, {int maxSide = sharedImageMaxSide}) async {
  final rawType = inlineImageType(bytes);
  final keepType = rawType == 'image/jpeg' || rawType == 'image/png' ? rawType : null;
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final w = descriptor.width;
    final h = descriptor.height;
    final long = math.max(w, h);
    if (keepType != null && long <= maxSide && bytes.length <= _keepBytes) {
      final clean = stripImageMetadata(bytes, keepType);
      if (clean != null) return (bytes: clean, mediaType: keepType, width: w, height: h);
    }
    final scale = long > maxSide ? maxSide / long : 1.0;
    final tw = math.max(1, (w * scale).round());
    final th = math.max(1, (h * scale).round());
    codec = await descriptor.instantiateCodec(targetWidth: tw, targetHeight: th);
    final frame = await codec.getNextFrame();
    image = frame.image;
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw == null) return null;
    final rgba = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    if (_seeThrough(rgba)) {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png != null && png.lengthInBytes <= 3 * _keepBytes) {
        return (
          bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          mediaType: 'image/png',
          width: tw,
          height: th,
        );
      }
    }
    final jpeg = await Isolate.run(() => encodeJpeg(rgba, tw, th, quality: _quality));
    // A small original that only failed the size test may still be smaller,
    // but never with its EXIF/XMP/PNG text metadata attached.
    if (keepType != null && long <= maxSide && bytes.length <= jpeg.length) {
      final clean = stripImageMetadata(bytes, keepType);
      if (clean != null && clean.length <= jpeg.length) {
        return (bytes: clean, mediaType: keepType, width: w, height: h);
      }
    }
    return (bytes: jpeg, mediaType: 'image/jpeg', width: tw, height: th);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// Any pixel less than opaque.
bool _seeThrough(Uint8List rgba) {
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) return true;
  }
  return false;
}


/// [bytes] without EXIF/XMP/IPTC/PNG text metadata; same picture and pixels.
/// Null when the container cannot be parsed (callers then re-encode).
Uint8List? stripImageMetadata(Uint8List bytes, String type) => switch (type) {
  'image/jpeg' => _stripJpeg(bytes),
  'image/png' => _stripPng(bytes),
  _ => null,
};

Uint8List? _stripJpeg(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  final out = <int>[0xFF, 0xD8];
  var i = 2;
  while (i + 1 < bytes.length) {
    final markerStart = i;
    if (bytes[i] != 0xFF) return null;
    while (i < bytes.length && bytes[i] == 0xFF) {
      i++;
    }
    if (i >= bytes.length) return null;
    final marker = bytes[i++];
    if (marker == 0xD9) {
      out.addAll(bytes.sublist(markerStart, i));
      return Uint8List.fromList(out);
    }
    if (marker == 0xDA) {
      out.addAll(bytes.sublist(markerStart));
      return Uint8List.fromList(out);
    }
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      out.addAll(bytes.sublist(markerStart, i));
      continue;
    }
    if (i + 2 > bytes.length) return null;
    final length = (bytes[i] << 8) | bytes[i + 1];
    if (length < 2 || i + length > bytes.length) return null;
    final drop = marker == 0xE1 || marker == 0xED || marker == 0xFE; // APP1 (Exif/XMP), APP13 (IPTC), COM
    if (!drop) out.addAll(bytes.sublist(markerStart, i + length));
    i += length;
  }
  return null;
}

Uint8List? _stripPng(Uint8List bytes) {
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length < 12) return null;
  for (var k = 0; k < signature.length; k++) {
    if (bytes[k] != signature[k]) return null;
  }
  const drop = {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'};
  final out = <int>[...signature];
  var i = 8;
  while (i + 12 <= bytes.length) {
    final length = (bytes[i] << 24) | (bytes[i + 1] << 16) | (bytes[i + 2] << 8) | bytes[i + 3];
    if (length < 0 || i + 12 + length > bytes.length) return null;
    final type = String.fromCharCodes(bytes.sublist(i + 4, i + 8));
    final end = i + 12 + length;
    if (!drop.contains(type)) out.addAll(bytes.sublist(i, end));
    i = end;
    if (type == 'IEND') break;
  }
  if (i != bytes.length) return null;
  return Uint8List.fromList(out);
}
