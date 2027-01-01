# Changelog

All notable changes to this package are documented in this file.
The format follows Keep a Changelog, and versions follow semantic versioning.

## [Unreleased]

- JPEG and GIF pixel decoding: `decode_jpeg` decodes baseline /
  extended-sequential Huffman DCT frames (SOF0/SOF1, 8-bit,
  greyscale and 3-component YCbCr/RGB, any 1..4 chroma
  subsampling with nearest upsampling, DQT/DHT/DRI restart
  markers, multiple sequential scans, float IDCT) and
  `decode_gif` decodes the first GIF frame (real LZW, interlace,
  transparency, offset compositing on the background colour);
  `decode()` dispatches to both. Progressive/arithmetic/12-bit/
  CMYK JPEGs and later GIF frames remain metadata-only. Caps are
  fail-closed before allocation (64 MiB input, shared pixel cap,
  64 MiB JPEG planes); truncated scans, invalid Huffman/LZW
  codes, giant-dimension headers and trailing payloads are
  errors. Breaking: `decode()` on a JPEG or GIF now returns
  pixels (or a decode error) instead of the former
  "not supported" error.

- Audit 2026-12-31 fixer round (BLOODSTACK-IMAGE-01..08 + Rumi
  Batch4 P2): pixel cap lowered from 268435456 (1 GiB RGBA) to
  16777216 pixels / 32768 per axis (64 MiB RGBA) so decoder peak
  memory (input + inflated raster + output) stays bounded;
  metadata readers enforce the same dimension cap. BMP 32bpp
  reserved byte now reads as opaque unless an explicit alpha
  mask declares it, and `encode_bmp32` writes a BITMAPV4HEADER
  with standard masks. PNG `tEXt` is treated as Latin-1 end to
  end (UTF-8 transcoded on encode, Latin-1 transcoded back in
  metadata, C1 controls rejected, beyond-Latin-1 refused);
  `iTXt` is validated as strict UTF-8. Bilinear resize is
  alpha-premultiplied. BMP metadata reports palette bit depth.
  Breaking: images over the new cap, `tEXt` text beyond Latin-1,
  and BMP32 files relying on reserved-byte alpha now error or
  read opaque.

- Audit fix (pinned by tests): a two-byte Netpbm magic such as
  `P\0`/`P ` is an error, not a `u8` underflow trap, and binary
  (8/16-bit) and ASCII samples above `maxval` are all rejected.

- Library shape for registry listing (bloodbank): removed `entry` from the
  library manifest, declared `caps: []` (smallest true set; see manifest),
  moved the example program to the `examples/` workspace member, and pinned
  the toolchain in `workspace.blood`.
- Hostile-input hardening (differential review): PNG inflate output is
  capped at exactly the raster the header implies (decompression bombs
  rejected; legitimate rasters over the stdlib 64 MiB default now decode
  up to the pixel cap); PPM/BMP/PNG validate dimensions and raster
  presence before allocating; `is_valid()`/`get`/`set`/`pixel_count()`
  reject hand-built overflow dimensions instead of trapping; box blur is
  sliding-window O(pixels) with a 10^12 radius cap; duplicate
  IHDR/PLTE/tRNS and JPEG frame/JFIF/EXIF segments, unknown critical PNG
  chunks, non-consecutive IDAT, BMP header/palette overlap, Netpbm
  magic/separator differentials, binary samples above maxval, forged
  EXIF orientation types, and trailing polyglot payloads are rejected;
  `png_metadata` verifies CRCs and reported fields, metadata text is
  printable-ASCII and capped at 1 MiB, and `encode_png_with_text`
  refuses injection-shaped keywords/text.
  Breaking: files with trailing data after the image, duplicate or
  out-of-order PNG chunks, unknown critical chunks, overlapping BMP
  pixel data, or metadata that only a lenient parser accepted now
  return errors (including `format_name` returning `""` for them);
  blur radii above 10^12 and tEXt keywords with leading/trailing/
  consecutive spaces or non-printable bytes are errors.
- Hostile-input hardening, round 2 (differential probe): malformed
  `tEXt`/`zTXt` ancillary chunks, duplicate/malformed
  `gAMA`/`pHYs`/`sRGB` singletons, reserved-bit chunk names and
  `tRNS`-before-`PLTE` are rejected by the PNG decoder as well as
  `png_metadata`, which now also requires `IDAT`/`IEND` presence
  and `PLTE`/`tRNS` order; BMP gap payloads between header/palette
  and pixels and forged file-size/reserved/DIB-size/palette-count
  fields are rejected.
  Breaking: PNGs with malformed ancillary text or singleton
  chunks, metadata reads of truncated PNGs, and BMPs with a pixel
  gap or disagreeing header fields now return errors.

- Differential round 3: PNG row unfiltering is in place inside the
  inflated buffer (no second raster allocation); known PNG
  ancillary chunks must sit in their spec positions with valid
  lengths/fields in decoder and metadata alike; APNG is reported
  by metadata (`animated`/`frames`, sequence/rectangle/count
  validated) and rejected by the decoder instead of being silently
  flattened; `iCCP` profiles are inflate-capped at 16 MiB and
  ICC-header-checked, with duplicate `iCCP` and `iCCP`+`sRGB`
  rejected; JPEG arithmetic coding is reported (`arithmetic`,
  named `DAC`) and entropy tables disagreeing with the frame
  coding are rejected; GIF metadata walks the full block structure
  and counts each frame's LZW expansion exactly (no raster), so
  header-only GIFs, LZW bombs/underruns, frames past the canvas
  and trailing payloads are errors; BMP `BI_RLE8`/`BI_RLE4` and
  4bpp palette images decode, with strict run bounds, required
  end-of-bitmap escape, and image-size agreement; a Netpbm kind
  byte below '0' is an error instead of a trap, and 16-bit
  `maxval` 65535 samples are pinned by tests. Resize output keeps
  the shared pixel cap with no ratio limit (documented
  decision: destination dimensions are the caller's choice).
  Breaking: `Metadata` gains `animated`, `frames` and `arithmetic`
  fields; APNG no longer decodes as a static image; PNGs with
  misplaced/malformed ancillary chunks or oversized/forged `iCCP`
  profiles, JPEGs with coding/table disagreement, and GIFs that
  are header-only, structurally truncated, or whose LZW streams do
  not expand to exactly their frames now return errors (including
  `format_name` returning `""` for them). BMP RLE/4bpp files that
  previously errored now decode.

- Differential round 4: PNG `tRNS` samples must lie inside the
  bit depth and its length must fit the colour type, a palette
  image needs `PLTE` before `IDAT`, `PLTE` is refused for
  greyscale types and palette entries are bounded by the bit
  depth in `png_metadata` as in the decoder; `zTXt`/compressed
  `iTXt` text is inflated under the shared 1 MiB text cap in
  both paths (text bombs and non-zlib `zTXt` rejected); GIF
  graphic control extensions are validated (one per image,
  disposal 0..3, no reserved bits, none dangling before the
  trailer); JPEG restart markers, stuffed `FF00` and a second
  `SOI` in the header, trailing data after `EOI`, a header with
  neither `SOS` nor `EOI`, and malformed/duplicate `DRI`
  segments are rejected; BMP `BITMAPV4`/`V5` channel masks must
  be all-zero or the standard BGR(A) masks, and BMP metadata
  checks the file-size field. 1px resize, crop coordinate
  overflow, blur at the 10^12 radius cap and PNG encode
  determinism are pinned by tests.
  Breaking: PNGs with out-of-range `tRNS` samples, `PLTE`/`tRNS`
  shapes only a lenient parser accepted, or text expanding past
  1 MiB; GIFs with reserved disposal methods or doubled/dangling
  graphic control extensions; JPEG headers with restart/stuffed
  markers, trailing data, no scan/end marker or duplicate `DRI`;
  and BMPs with nonstandard channel masks or a disagreeing
  file-size field now return errors (including `format_name`
  returning `""` for them).

- Differential round 5: a second EXIF orientation entry in IFD0
  is an error (first-wins and last-wins readers rotate the same
  file differently); the JFIF segment must be at least its fixed
  14-byte header, carry exactly `3 * Xthumb * Ythumb` thumbnail
  bytes and nonzero density; JPEG frame components are validated
  (at most four, unique IDs, sampling factors 1..4 per axis,
  quantisation selectors 0..3); PNG `gAMA` zero and `pHYs` zero
  on either axis are rejected in decoder and metadata alike; BMP
  palette entries must carry a zero reserved byte, including
  entries past the declared-used count, and BMP metadata checks
  the palette (presence, end at the pixel data, reserved bytes,
  none declared on direct-colour images) as the decoder does.
  Netpbm VT/FF rejection (only blank/TAB/CR/LF are whitespace)
  is pinned by tests; it already held in every separator
  position.
  Breaking: JPEGs with duplicate EXIF orientation entries, a
  JFIF thumbnail that does not fill its segment exactly, zero
  JFIF density, or frame components outside the limits above;
  PNGs with zero `gAMA`/`pHYs` values; and BMPs with nonzero
  palette reserved bytes or a palette shape only a lenient
  reader accepted now return errors (including `format_name`
  returning `""` for them).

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
