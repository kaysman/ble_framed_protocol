import 'dart:typed_data';

/// A decoded framed message.
///
/// Just two pieces: the command byte and everything between the length field
/// and the checksum. Higher-level protocols typically split the first byte
/// of [payload] off as a response code or status — but that's caller domain
/// knowledge, not framing concern.
class Frame {
  /// Creates a [Frame].
  const Frame({required this.cmdId, required this.payload});

  /// The single-byte command identifier.
  final int cmdId;

  /// The bytes between the length field and the checksum (exclusive).
  ///
  /// May be empty.
  final Uint8List payload;

  @override
  String toString() =>
      'Frame(cmdId: 0x${cmdId.toRadixString(16).padLeft(2, '0')}, '
      'payload: ${payload.length} bytes)';
}
