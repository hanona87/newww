import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/features/device/camera/mjpeg_stream_parser.dart';

void main() {
  Uint8List frame(List<int> payload) =>
      Uint8List.fromList([0xFF, 0xD8, ...payload, 0xFF, 0xD9]);

  group('MjpegStreamParser', () {
    test('extracts a whole frame delivered in one chunk', () {
      final parser = MjpegStreamParser();
      final expected = frame([1, 2, 3]);
      expect(parser.add(expected), [expected]);
    });

    test('extracts multiple back-to-back frames in one chunk', () {
      final parser = MjpegStreamParser();
      final a = frame([10]);
      final b = frame([20, 21]);
      expect(parser.add([...a, ...b]), [a, b]);
    });

    test('buffers a frame split across chunks', () {
      final parser = MjpegStreamParser();
      final whole = frame([5, 6, 7]);
      expect(parser.add(whole.sublist(0, 3)), isEmpty);
      expect(parser.add(whole.sublist(3)), [whole]);
    });

    test('skips multipart headers before the JPEG start marker', () {
      final parser = MjpegStreamParser();
      final header =
          '\r\n--boundary\r\nContent-Type: image/jpeg\r\n\r\n'.codeUnits;
      final whole = frame([9]);
      expect(parser.add([...header, ...whole]), [whole]);
    });

    test('retains an incomplete trailing frame until its EOI arrives', () {
      final parser = MjpegStreamParser();
      final a = frame([1]);
      final partialTail = <int>[0xFF, 0xD8, 2, 3];
      expect(parser.add([...a, ...partialTail]), [a]);
      expect(parser.add([0xFF, 0xD9]), [
        Uint8List.fromList([...partialTail, 0xFF, 0xD9]),
      ]);
    });

    test('reset drops buffered partial data', () {
      final parser = MjpegStreamParser();
      parser.add([0xFF, 0xD8, 1, 2]);
      parser.reset();
      expect(parser.add([0xFF, 0xD9]), isEmpty);
    });

    test('throws when a partial frame exceeds the buffer limit', () {
      final parser = MjpegStreamParser(maxBufferBytes: 8);
      parser.add([0xFF, 0xD8, 1, 2, 3, 4]);
      expect(() => parser.add([5, 6, 7, 8]), throwsFormatException);
    });
  });
}
