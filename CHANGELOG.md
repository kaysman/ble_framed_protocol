# Changelog

## 0.1.0

- Initial release.
- `Frame` value type (cmdId + payload).
- `FramedProtocol` encoder/decoder with configurable header and trailer
  bytes, XOR checksum, and 16-bit big-endian payload length.
- `FramedProtocol.standard` constant for the default
  `[0xAA, 0xBB] / [0x0D, 0x0A]` byte magic.
- `verifyChecksum` zero-allocation validator.
