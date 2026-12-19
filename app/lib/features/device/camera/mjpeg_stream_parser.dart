import 'dart:typed_data';

/// Extracts complete JPEG frames from a byte stream.
///
/// ESP32-CAM MJPEG firmware emits `multipart/x-mixed-replace` parts whose
/// payload is a normal JPEG. Rather than depend on the multipart boundary
/// format (which varies between firmware builds), this parser scans for the
/// JPEG start-of-image (`FF D8`) and end-of-image (`FF D9`) markers, which
/// reliably delimit every frame regardless of the surrounding headers.
///
/// The parser is transport-agnostic and pure, so it is unit tested without a
/// network. It does not validate JPEG internals beyond the markers; callers
/// still decode the frame before inference.
class MjpegStreamParser {
  MjpegStreamParser({this.maxBufferBytes = 8 * 1024 * 1024});

  /// Caps the retained partial-frame buffer so a malformed stream (for example
  /// one that never sends an EOI) cannot grow memory without bound.
  final int maxBufferBytes;

  final BytesBuilder _pending = BytesBuilder(copy: true);

  /// Feeds [chunk] and returns every complete JPEG frame it completes,
  /// in stream order.
  List<Uint8List> add(List<int> chunk) {
    _pending.add(chunk);
    final buffer = _pending.takeBytes();
    final frames = <Uint8List>[];
    var cursor = 0;
    while (true) {
      final start = _indexOfJpegMarker(buffer, 0xD8, cursor);
      if (start < 0) {
        // Keep only a possible trailing 0xFF (a start marker split across
        // chunks); everything before it cannot begin a frame.
        cursor = buffer.isNotEmpty && buffer.last == 0xFF
            ? buffer.length - 1
            : buffer.length;
        break;
      }
      final end = _indexOfJpegMarker(buffer, 0xD9, start + 2);
      if (end < 0) {
        cursor = start;
        break;
      }
      frames.add(Uint8List.fromList(buffer.sublist(start, end + 2)));
      cursor = end + 2;
    }
    final remainder = buffer.sublist(cursor);
    if (remainder.length > maxBufferBytes) {
      throw const FormatException(
        'MJPEG frame exceeded the buffered size limit; the stream is malformed.',
      );
    }
    _pending.add(remainder);
    return frames;
  }

  /// Drops any buffered partial frame, for example after a reconnect.
  void reset() => _pending.clear();

  static int _indexOfJpegMarker(List<int> bytes, int marker, int from) {
    for (var i = from; i + 1 < bytes.length; i++) {
      if (bytes[i] == 0xFF && bytes[i + 1] == marker) return i;
    }
    return -1;
  }
}
