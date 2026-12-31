# Changelog

All notable changes to this package are documented in this file.
The format follows Keep a Changelog, and versions follow semantic versioning.

## [Unreleased]

- Library shape for registry listing (bloodbank): removed `entry` from the
  library manifest, declared `caps: []` (smallest true set; see manifest),
  moved the example program to the `examples/` workspace member, and pinned
  the toolchain in `workspace.blood`.

## [0.1.0] - 2026-12-31

### Added

- RGBA `Image` buffer with crop, nearest and bilinear resize,
  Rec. 601 grayscale, separable box blur, invert and flips.
- PPM/PGM decode (P6/P3/P5/P2, comments, maxval scaling to 16-bit
  samples) and P6/P5 encode.
- BMP decode (8-bit palette, 24-bit, 32-bit, both row orders) and
  24/32-bit encode.
- PNG decode (colour types 0/2/3/4/6, bit depths 1/2/4/8/16, all
  row filters, PLTE/tRNS, CRC verification) and 8-bit RGB/RGBA
  encode with optional tEXt chunk.
- Header metadata for PNG and JPEG (dimensions, density, EXIF
  orientation, text/comments, chunk/marker lists), plus BMP,
  PPM/PGM and GIF headers, behind one `metadata()` sniffer.

Tested with Blood toolchain 0.0.28.
