import 'dart:typed_data';

import 'package:ble_framed_protocol/ble_framed_protocol.dart';

/// Demonstrates the standard codec round-tripping a typical command frame.
///
/// Run with:
/// ```
/// dart run example/encode_decode.dart
/// ```
void main() {
  final codec = FramedProtocol.standard;

  // CMD 0x01 with a 13-byte payload (e.g. deviceId(6) + password(6) + ctl(1)).
  final payload = Uint8List(13)
    ..setRange(0, 6, [0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC])
    ..setRange(6, 12, [0x11, 0x22, 0x33, 0x44, 0x55, 0x66])
    ..[12] = 0x01;

  final encoded = codec.encode(Frame(cmdId: 0x01, payload: payload));

  print('Wire bytes (${encoded.length}):');
  print('  ${encoded.map(_hex).join(' ')}');

  final decoded = codec.decode(encoded);
  print('Decoded: $decoded');
  print('Checksum valid: ${codec.verifyChecksum(encoded)}');

  // Custom magic bytes — same code, different framing.
  final custom = FramedProtocol(
    headerBytes: const [0x55, 0xAA],
    trailerBytes: const [0xFF],
  );
  final customEncoded =
      custom.encode(Frame(cmdId: 0x09, payload: Uint8List(0)));
  print('\nCustom-codec frame:');
  print('  ${customEncoded.map(_hex).join(' ')}');
}

String _hex(int b) =>
    '0x${b.toRadixString(16).padLeft(2, '0').toUpperCase()}';
