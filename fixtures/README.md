# Fixtures

The test suite generates most of its fixtures in code: images are
built pixel by pixel in `tests.blood`, encoded with this package,
and decoded back for comparison (PPM, BMP and PNG round trips,
transform arithmetic with hand-computed expected values).

A few fixtures are embedded as hex strings in `tests.blood` so the
decoders are also checked against bytes produced outside this
package:

- A 3x2 RGB PNG written by a reference encoder, zlib level 9, with
  a Sub-filtered first row, a Paeth-filtered second row and a
  `tEXt` chunk.
- A 2x1 palette PNG with a `tRNS` alpha entry.
- An 8x1 1-bit greyscale PNG (pattern `10110010`).
- A 1x1 16-bit greyscale PNG (sample `0x8000`).
- A JPEG header: JFIF `APP0` at 72 dpi and an `SOF0` frame at
  640x480, plus a variant flipped to `SOF2` for the progressive flag.
- A JPEG header carrying EXIF orientation 6 in an `APP1` segment.
- A hand-built 2x1 8-bit palette BMP and a GIF89a header.
- Baseline JPEGs from a reference encoder (Pillow/libjpeg):
  a 16x16 gradient at 4:4:4, 4:2:2, 4:2:0 and 4:1:1, solid
  4:2:0 frames (including odd 13x11), a greyscale gradient, and
  a hand-built 16x8 greyscale frame with DRI/RST0 restart
  markers. Expected pixels are the reference decoder's.
- GIFs from a reference encoder: an 8x8 four-colour pattern and
  a 64x64 pseudo-random stream whose LZW dictionary grows
  through several code sizes, plus hand-built interlaced,
  offset-with-transparency, and invalid-LZW-code streams.

The same reference PNG and JPEG header are kept here as hex text
for inspection: `reference-rgb.png.hex` and `jpeg-header.hex`.
