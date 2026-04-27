import 'dart:typed_data';

import 'frame.dart';

/// Encodes and decodes XOR-checksummed framed-byte protocols.
///
/// Frame layout:
///
/// ```
/// [HEADER bytes ...][CMD][LEN_H][LEN_L][PAYLOAD ...LEN bytes][XOR][TRAILER bytes ...]
/// ```
///
/// - **Header** — fixed magic bytes, default `[0xAA, 0xBB]`.
/// - **CMD** — single command byte, caller-defined.
/// - **LEN** — big-endian 16-bit unsigned length of `PAYLOAD`.
/// - **PAYLOAD** — `LEN` arbitrary bytes.
/// - **XOR** — XOR of every byte from the start of the frame up to (but not
///   including) the checksum byte.
/// - **Trailer** — fixed magic bytes, default `[0x0D, 0x0A]` (CRLF).
///
/// This layout is shared by a surprising number of Chinese-OEM industrial
/// BLE devices (electronic locks, GPS trackers, smart-meter dongles). If
/// your device uses different header/trailer bytes, configure them via the
/// constructor.
class FramedProtocol {
  /// Creates a [FramedProtocol] with custom magic bytes.
  ///
  /// [headerBytes] and [trailerBytes] must each be non-empty.
  FramedProtocol({
    List<int> headerBytes = const [0xAA, 0xBB],
    List<int> trailerBytes = const [0x0D, 0x0A],
  })  : assert(headerBytes.isNotEmpty, 'headerBytes must not be empty'),
        assert(trailerBytes.isNotEmpty, 'trailerBytes must not be empty'),
        _header = Uint8List.fromList(headerBytes),
        _trailer = Uint8List.fromList(trailerBytes);

  /// The default `[0xAA, 0xBB] / [0x0D, 0x0A]` codec.
  static final FramedProtocol standard = FramedProtocol();

  final Uint8List _header;
  final Uint8List _trailer;

  /// Bytes used as the frame's leading magic.
  Uint8List get headerBytes => Uint8List.fromList(_header);

  /// Bytes used as the frame's trailing magic.
  Uint8List get trailerBytes => Uint8List.fromList(_trailer);

  // Frame overhead =
  //   header + cmd(1) + len(2) + checksum(1) + trailer
  int get _overhead => _header.length + 1 + 2 + 1 + _trailer.length;

  /// Maximum payload size (`0xFFFF` — limited by the 16-bit length field).
  static const int maxPayloadSize = 0xFFFF;

  /// Encodes [frame] as a fully-formed byte sequence ready to write to the
  /// BLE characteristic.
  ///
  /// Throws [ArgumentError] if [Frame.cmdId] is outside `0..0xFF` or
  /// [Frame.payload] is longer than [maxPayloadSize].
  Uint8List encode(Frame frame) {
    if (frame.cmdId < 0 || frame.cmdId > 0xFF) {
      throw ArgumentError.value(
        frame.cmdId,
        'cmdId',
        'must fit in a single byte (0..0xFF)',
      );
    }
    final payloadLen = frame.payload.length;
    if (payloadLen > maxPayloadSize) {
      throw ArgumentError.value(
        payloadLen,
        'payload.length',
        'must be at most $maxPayloadSize bytes',
      );
    }

    final out = Uint8List(_overhead + payloadLen);
    var i = 0;

    // Header.
    for (final b in _header) {
      out[i++] = b;
    }
    // CMD.
    out[i++] = frame.cmdId;
    // LEN (big-endian 16-bit).
    out[i++] = (payloadLen >> 8) & 0xFF;
    out[i++] = payloadLen & 0xFF;
    // Payload.
    for (var p = 0; p < payloadLen; p++) {
      out[i++] = frame.payload[p];
    }

    // XOR checksum over everything up to (but not including) this byte.
    var xor = 0;
    for (var k = 0; k < i; k++) {
      xor ^= out[k];
    }
    out[i++] = xor & 0xFF;

    // Trailer.
    for (final b in _trailer) {
      out[i++] = b;
    }

    return out;
  }

  /// Decodes [bytes] into a [Frame], or returns `null` if the input is
  /// malformed in any way:
  ///
  /// - too short to fit the framing overhead;
  /// - header magic mismatch;
  /// - trailer magic mismatch;
  /// - declared length disagrees with the actual byte count;
  /// - XOR checksum doesn't match.
  Frame? decode(Uint8List bytes) {
    if (bytes.length < _overhead) return null;

    // Header.
    for (var k = 0; k < _header.length; k++) {
      if (bytes[k] != _header[k]) return null;
    }
    // Trailer.
    final trailerStart = bytes.length - _trailer.length;
    for (var k = 0; k < _trailer.length; k++) {
      if (bytes[trailerStart + k] != _trailer[k]) return null;
    }

    var i = _header.length;
    final cmdId = bytes[i++];
    final lenHigh = bytes[i++];
    final lenLow = bytes[i++];
    final declaredLen = (lenHigh << 8) | lenLow;

    final expectedTotal = _overhead + declaredLen;
    if (bytes.length != expectedTotal) return null;

    final payloadStart = i;
    final payloadEnd = payloadStart + declaredLen;
    final checksumIndex = payloadEnd;

    var expectedXor = 0;
    for (var k = 0; k < checksumIndex; k++) {
      expectedXor ^= bytes[k];
    }
    if ((expectedXor & 0xFF) != bytes[checksumIndex]) return null;

    return Frame(
      cmdId: cmdId,
      payload: Uint8List.fromList(
        bytes.sublist(payloadStart, payloadEnd),
      ),
    );
  }

  /// Returns true when [bytes] is a structurally valid frame with a correct
  /// checksum.
  ///
  /// Equivalent to `decode(bytes) != null` but cheaper because it does not
  /// allocate a [Frame] or copy the payload.
  bool verifyChecksum(Uint8List bytes) {
    if (bytes.length < _overhead) return false;

    for (var k = 0; k < _header.length; k++) {
      if (bytes[k] != _header[k]) return false;
    }
    final trailerStart = bytes.length - _trailer.length;
    for (var k = 0; k < _trailer.length; k++) {
      if (bytes[trailerStart + k] != _trailer[k]) return false;
    }

    final lenHigh = bytes[_header.length + 1];
    final lenLow = bytes[_header.length + 2];
    final declaredLen = (lenHigh << 8) | lenLow;
    if (bytes.length != _overhead + declaredLen) return false;

    final checksumIndex = _header.length + 3 + declaredLen;
    var xor = 0;
    for (var k = 0; k < checksumIndex; k++) {
      xor ^= bytes[k];
    }
    return (xor & 0xFF) == bytes[checksumIndex];
  }
}
