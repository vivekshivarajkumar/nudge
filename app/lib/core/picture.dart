import 'dart:typed_data';
import 'dart:ui' as ui;

/// Whether a picture is a sensible size. A file of a hundred bytes can claim to
/// be 12000 pixels wide and take a gigabyte to show, so pictures from other
/// people are measured first. This reads the size without decoding.
Future<bool> isSafePicture(Uint8List bytes, {int most = 2048}) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? picture;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    picture = await ui.ImageDescriptor.encoded(buffer);
    return picture.width > 0 &&
        picture.height > 0 &&
        picture.width <= most &&
        picture.height <= most;
  } catch (_) {
    return false; // not a picture
  } finally {
    picture?.dispose();
    buffer?.dispose();
  }
}
