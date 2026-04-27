import 'dart:typed_data';

import 'package:ble_framed_protocol/ble_framed_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('FramedProtocol.standard', () {
    final codec = FramedProtocol.standard;

    test('encodes a frame with the expected byte sequence', () {
      // CMD=0x01, payload=[0x10, 0x20, 0x30] (3 bytes).
      // Header [0xAA, 0xBB] + CMD 0x01 + LEN [0x00, 0x03] + payload.
      // XOR = 0xAA ^ 0xBB ^ 0x01 ^ 0x00 ^ 0x03 ^ 0x10 ^ 0x20 ^ 0x30 = 0x33
      //   0xAA ^ 0xBB = 0x11
      //   0x11 ^ 0x01 = 0x10
      //   0x10 ^ 0x00 = 0x10
      //   0x10 ^ 0x03 = 0x13
      //   0x13 ^ 0x10 = 0x03
      //   0x03 ^ 0x20 = 0x23
      //   0x23 ^ 0x30 = 0x13
      final encoded = codec.encode(
        Frame(cmdId: 0x01, payload: Uint8List.fromList([0x10, 0x20, 0x30])),
      );

      expect(
        encoded,
        Uint8List.fromList([
          0xAA, 0xBB, // header
          0x01, // cmd
          0x00, 0x03, // length (big-endian)
          0x10, 0x20, 0x30, // payload
          0x13, // xor checksum
          0x0D, 0x0A, // trailer
        ]),
      );
    });

    test('round-trips arbitrary payloads', () {
      for (final size in [0, 1, 16, 255, 1024]) {
        final payload =
            Uint8List.fromList(List<int>.generate(size, (i) => i & 0xFF));
        final encoded = codec.encode(Frame(cmdId: 0x42, payload: payload));
        final decoded = codec.decode(encoded);

        expect(decoded, isNotNull, reason: 'size=$size');
        expect(decoded!.cmdId, 0x42, reason: 'size=$size');
        expect(decoded.payload, payload, reason: 'size=$size');
      }
    });

    test('encode rejects out-of-range cmdId', () {
      expect(
        () => codec.encode(Frame(cmdId: 0x100, payload: Uint8List(0))),
        throwsArgumentError,
      );
      expect(
        () => codec.encode(Frame(cmdId: -1, payload: Uint8List(0))),
        throwsArgumentError,
      );
    });

    test('encode rejects oversized payloads', () {
      final huge = Uint8List(FramedProtocol.maxPayloadSize + 1);
      expect(
        () => codec.encode(Frame(cmdId: 0x01, payload: huge)),
        throwsArgumentError,
      );
    });

    test('decode returns null when input is too short', () {
      expect(codec.decode(Uint8List(0)), isNull);
      expect(codec.decode(Uint8List.fromList([0xAA, 0xBB])), isNull);
    });

    test('decode rejects bad header', () {
      final bytes = codec.encode(Frame(cmdId: 0x01, payload: Uint8List(0)));
      bytes[0] = 0x00;
      expect(codec.decode(bytes), isNull);
    });

    test('decode rejects bad trailer', () {
      final bytes = codec.encode(Frame(cmdId: 0x01, payload: Uint8List(0)));
      bytes[bytes.length - 1] = 0x00;
      expect(codec.decode(bytes), isNull);
    });

    test('decode rejects mismatched length field', () {
      final bytes = codec.encode(
        Frame(cmdId: 0x01, payload: Uint8List.fromList([0x10, 0x20])),
      );
      // Bump the declared length by one without resizing the buffer.
      bytes[4] = 0x03;
      expect(codec.decode(bytes), isNull);
    });

    test('decode rejects bad checksum', () {
      final bytes = codec.encode(
        Frame(cmdId: 0x01, payload: Uint8List.fromList([0x10, 0x20])),
      );
      // checksum is at length-3 (before CR LF).
      bytes[bytes.length - 3] ^= 0xFF;
      expect(codec.decode(bytes), isNull);
    });

    test('verifyChecksum agrees with decode', () {
      final ok = codec.encode(
        Frame(cmdId: 0x01, payload: Uint8List.fromList([0x10, 0x20])),
      );
      expect(codec.verifyChecksum(ok), isTrue);

      final corrupted = Uint8List.fromList(ok)..[5] ^= 0xFF;
      expect(codec.verifyChecksum(corrupted), isFalse);
    });
  });

  group('FramedProtocol with custom magic bytes', () {
    final codec = FramedProtocol(
      headerBytes: const [0x55, 0x55, 0x55],
      trailerBytes: const [0xFF],
    );

    test('round-trips through the custom codec', () {
      final encoded = codec.encode(
        Frame(cmdId: 0x09, payload: Uint8List.fromList([1, 2, 3, 4, 5])),
      );

      expect(encoded.first, 0x55);
      expect(encoded.last, 0xFF);

      final decoded = codec.decode(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.cmdId, 0x09);
      expect(decoded.payload, Uint8List.fromList([1, 2, 3, 4, 5]));
    });

    test('rejects frames using the standard magic', () {
      final stdEncoded = FramedProtocol.standard.encode(
        Frame(cmdId: 0x01, payload: Uint8List(0)),
      );
      expect(codec.decode(stdEncoded), isNull);
    });
  });
}
