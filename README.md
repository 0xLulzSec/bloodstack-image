# bloodstack-image

Image processing for **Blood Lang**, written in pure Blood: one RGBA
pixel buffer, resize/crop/grayscale/blur transforms, PPM/PGM and BMP
codecs, a PNG decoder and encoder, baseline JPEG and first-frame GIF
decoders, and header metadata readers for PNG, JPEG, BMP, PPM/PGM
and GIF. No FFI and no dependencies
beyond the Blood standard library — its zlib/deflate support inflates
PNG `IDAT` data, everything else is in this package.

## Install

No release tag exists yet for this package (local development version 0.1.0), so there is no pinned `blood pkg add github:…@vX.Y.Z` install to copy today. Clone the repository next to your project and vendor it as a path dependency in `package.blood`:

```blood
Dep { name: "bloodstack_image", source: .Path { path: "../bloodstack-image" }, caps: [] }
```

## Quick start

```blood
namespace app

pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {
    let img = match bloodstack_image.Image.solid(64, 64,
        bloodstack_image.pixel(200, 80, 40)) {
        .Ok(v) => v, .Err(_) => bloodstack_image.Image {},
    }
    let thumb = match img.resize_bilinear(16, 16) {
        .Ok(v) => v, .Err(_) => bloodstack_image.Image {},
    }
    let png = match bloodstack_image.encode_png(thumb) {
        .Ok(v) => v, .Err(_) => Vec.new<u8>(),
    }
    std.sys.Stdio.write_out("thumbnail png is ${png.len()} bytes\n")?
}
```

Inside this package the `bloodstack_image.` prefix can be dropped,
as in `main.blood`.

## The image model

`Image` is 8-bit RGBA, row-major, top-left origin: `width`,
`height`, and `pixels` (`Vec<u8>`, four bytes per pixel). Every
decoder produces it and every encoder and transform consumes it, so
formats and operations compose directly. `Pixel` carries `r`, `g`,
`b`, `a` channels as `u64` values clamped to 0..255 by the `pixel()`
and `rgba()` constructors.

| Call | Result |
|---|---|
| `Image.new(w, h)` | Transparent-black image, or an error for zero/huge sizes |
| `Image.solid(w, h, fill)` | Image filled with one pixel |
| `Image.from_rgba(w, h, bytes)` | Wrap existing RGBA bytes (exact length checked) |
| `img.get(x, y)` | `Option<Pixel>`, `.None` outside |
| `img.set(x, y, p)` | `bool`, false outside |
| `img.is_valid()` / `img.pixel_count()` | Shape checks |

Sizes are capped at 16,777,216 pixels (64 MiB of RGBA) and 32,768
per axis so a hostile header cannot ask for a gigabyte-scale
allocation; decoders hold the compressed input and inflated raster
alongside the output, so the cap bounds the sum. Decoders validate dimensions and
raster presence before allocating that buffer, and `is_valid()`
re-checks the cap before multiplying, so a hand-built `Image` with
overflow dimensions is rejected rather than trapping. Every
fallible call returns `Result<_, str>` with a descriptive message;
malformed input never panics. Decoders also reject trailing
payloads behind the image (after PNG `IEND`, after BMP pixel data,
or non-whitespace after a Netpbm raster), so a polyglot file cannot
smuggle a second payload past a checker.

## Transforms

Each transform returns a new `Image` and leaves the source alone.

| Call | Behaviour |
|---|---|
| `img.crop(x, y, w, h)` | Rectangle fully inside the image, else an error |
| `img.resize_nearest(w, h)` | Nearest neighbour, centre-aligned sampling |
| `img.resize_bilinear(w, h)` | Bilinear interpolation, edges clamped, colours premultiplied by alpha (no transparent-pixel colour bleed) |
| `img.grayscale()` | Rec. 601 luma `(299R + 587G + 114B) / 1000`, alpha preserved |
| `img.box_blur(radius)` | Separable sliding-window box blur, border pixels clamp; radius 0 copies, radius above 10^12 is an error, cost is O(pixels) at any radius |
| `img.invert()` | Colour channels inverted, alpha preserved |
| `img.flip_horizontal()` / `img.flip_vertical()` | Mirror flips |

Resize cap decision: resize output is capped by the same
16,777,216-pixel limit as every `Image` (64 MiB of RGBA), with no
separate lower cap and no source:output ratio limit. The
destination dimensions are the caller's explicit choice, not a
hostile header field, so a 1x1 source may upscale to the cap;
callers taking dimensions from untrusted input must bound them
before calling, exactly as with `Image.new`.

## Formats

`decode(bytes)` sniffs the header and dispatches to the PNG, BMP,
PPM/PGM, JPEG or GIF decoder. The individual codecs are also
callable directly.

### PPM / PGM

- Decode `P6`/`P3` colour and `P5`/`P2` greyscale, binary and ASCII.
- Header `#` comments anywhere whitespace may appear.
- `maxval` 1..65535; samples scale to 8 bits, with two big-endian
  bytes per sample above `maxval` 255. Samples above `maxval` are
  rejected in binary and ASCII rasters alike.
- The magic must be followed by whitespace, and a binary raster
  follows exactly one whitespace byte after `maxval` (CRLF counts
  as one), so the raster cannot shift relative to other parsers.
  Whitespace is blank, TAB, CR and LF only: VT and FF, which C
  `isspace` readers accept, are errors in every separator
  position and after the raster.
- Encode binary `P6` (`encode_ppm`) and `P5` greyscale
  (`encode_pgm`). Alpha has no place in Netpbm and is dropped.
- The `P7` PAM variant is not read.

### BMP

- Decode 4/8-bit palette (uncompressed `BI_RGB`, or `BI_RLE4` /
  `BI_RLE8`), 24-bit and 32-bit images, with row padding honoured.
  `BI_RGB` may be bottom-up or top-down; RLE streams are bottom-up
  by definition and a top-down RLE header is an error.
- Encode 24-bit (`encode_bmp`, alpha dropped) or 32-bit
  (`encode_bmp32`, `BITMAPV4HEADER` with standard BGR+A masks so
  alpha is declared, not reserved), bottom-up. When decoding, the
  fourth byte of a plain 40-byte-header 32bpp image is reserved
  and reads as opaque; it is alpha only under an explicit alpha
  mask.
- Bitfield and other compressions return an error naming the
  compression value, as does an RLE compression paired with the
  wrong depth; other depths (1/16bpp) are rejected by name. RLE
  runs may not cross a row or leave the canvas, palette indices
  are checked, the end-of-bitmap escape is required and must end
  the file, untouched pixels take palette entry 0, and the
  image-size field must agree with the RLE stream present.
  `BITMAPV4`/`V5` channel masks must be all-zero or the standard
  BGR(A) masks this decoder reads; swapped or overlapping masks
  are an error, not silently different colours.
- Pixel data may not overlap the header or palette, a palette may
  not declare more entries than its depth allows, and the file
  must end where the pixels end. There is no gap payload between header/palette
  and pixels either, and the file-size, reserved, DIB-size and
  palette-count header fields must agree with the file. Every
  palette entry present, including entries past the declared-used
  count, must carry a zero reserved byte: a nonzero byte is alpha
  to one reader and a hidden payload to another.

### PNG

- Decode colour types 0 (greyscale), 2 (RGB), 3 (palette),
  4 (greyscale+alpha) and 6 (RGBA).
- Bit depths 1/2/4/8 for greyscale and palette, 8/16 for the rest.
  Sub-byte samples scale to 8 bits; 16-bit samples scale by value,
  so `0x8000` becomes 128.
- All five row filters (None, Sub, Up, Average, Paeth), `PLTE` and
  `tRNS` transparency (palette alpha, greyscale and RGB transparent
  samples), and chunk CRC verification. `tRNS` length must fit
  the colour type and its grey/RGB samples must lie inside the
  bit depth (256 at depth 8 is masked by some readers and never
  matches in others); a palette image needs `PLTE` before `IDAT`,
  `PLTE` is refused for greyscale types, and palette entries may
  not exceed the bit depth — in `png_metadata` as in the decoder.
- Encode 8-bit RGBA (`encode_png`), 8-bit RGB (`encode_png_rgb`),
  or RGBA with one `tEXt` chunk (`encode_png_with_text`). Rows use
  filter None and the `IDAT` stream is zlib-compressed.
- Interlaced (Adam7) images return an error rather than a partial
  picture; `png_metadata` still reports their header.
- Structure is strict where parsers could disagree: `IHDR` first
  and unique, `PLTE`/`tRNS` unique, in that order and before
  `IDAT` with valid lengths for the colour type, `IDAT` chunks
  consecutive, unknown critical chunks and reserved-bit chunk
  names rejected, nothing after `IEND`. Ancillary chunks are
  examined too: malformed `tEXt`/`zTXt` (missing terminator,
  empty/overlong/control-carrying keyword) and duplicate or
  malformed `gAMA`/`pHYs`/`sRGB` singletons are errors in the
  decoder and in `png_metadata` (a zero `gAMA` value and a zero
  `pHYs` axis included: neither is a gamma or a density), which
  also requires `IDAT` and
  `IEND` to be present. Known ancillary chunks must sit in their
  spec positions in both paths (`cHRM`/`gAMA`/`iCCP`/`sBIT`/`sRGB`
  before `PLTE` and `IDAT`; `bKGD`/`hIST`/`tRNS`/`pHYs`/`sPLT`
  before `IDAT`, with `PLTE` before `bKGD`/`hIST`/`tRNS`), with
  lengths and fields validated for the colour type.
- Animated PNGs are not silently flattened: `decode_png` rejects
  `acTL`/`fcTL`/`fdAT`, while `png_metadata` validates the APNG
  sequence numbers, frame rectangles and frame count and reports
  `animated`/`frames`. An `acTL` after `IDAT`, or frame chunks
  without `acTL`, are malformed in both paths.
- An `iCCP` colour profile is inflated with a 16 MiB cap and its
  ICC header (size field, `acsp` signature) verified in both
  paths; duplicate `iCCP`, or `iCCP` together with `sRGB`, is an
  error. A profile expanding past the cap is a bomb, not a profile.
- Unfiltering happens in place inside the inflated buffer, so the
  decode peak holds the `IDAT` copy, that buffer, and the RGBA
  output — no second raster allocation.
- The zlib stream is inflated with its output capped at exactly
  the raster the header implies, and the inflated length must
  match exactly: a small file expanding past its own dimensions
  is a decompression bomb and is rejected. Legitimate rasters
  rasters up to the pixel cap decode (the cap bounds the inflated
  raster to about 128 MiB for 16-bit RGBA).
- `encode_png_with_text` keywords must be printable ASCII with no
  leading, trailing or consecutive spaces, and text may not carry
  NUL or control characters (newline excepted) or exceed 1 MiB.
  `tEXt` text is Latin-1: characters up to U+00FF are transcoded
  from UTF-8 to single Latin-1 bytes (`é` round-trips through
  metadata as `é`), and characters beyond Latin-1 are refused
  rather than stored as mojibake. `iTXt` text is validated as
  strict UTF-8 (no overlong forms or surrogates) in both paths.

### JPEG

- Decode baseline / extended-sequential Huffman DCT frames
  (`decode_jpeg`, also via `decode()`): SOF0/SOF1, 8-bit samples,
  greyscale (1 component) and 3-component YCbCr (JFIF full-range
  conversion) or RGB (Adobe APP14 transform 0, or `R`/`G`/`B`
  component IDs). Chroma subsampling in any 1..4 per-axis layout
  (4:4:4, 4:2:2, 4:2:0, 4:1:1, ...) with nearest-neighbour
  upsampling — not libjpeg's fancy triangle filter, so subsampled
  colour edges can differ from a fancy decoder by a few levels.
- DQT (8-bit and 16-bit tables), DHT (validated canonical codes;
  oversubscribed tables and invalid scan codes are errors), DRI
  restart markers with sequence checking and DC reset, multiple
  sequential scans (interleaved, or one component per scan), and
  float IDCT. Header validation is shared with `jpeg_metadata`.
- Caps are fail-closed and checked before allocation: 64 MiB of
  input, the shared 16,777,216-pixel / 32,768-per-axis cap, and
  64 MiB of component planes. A truncated scan, an AC run past
  coefficient 63, a wrong restart marker, extra entropy bytes, or
  trailing data after `EOI` is an error, never a partial picture.
- Progressive, arithmetic-coded, lossless, differential, 12-bit,
  and 2/4-component (CMYK/YCCK) frames return an error naming the
  unsupported frame type; `jpeg_metadata` still reads their
  headers. EXIF orientation is reported, not applied. There is no
  JPEG encoder.

### GIF

- Decode the first frame (`decode_gif`, also via `decode()`):
  real LZW dictionary decoding (clear/EOI, KwKwK, code-size
  growth to 12 bits), interlaced row order, local or global
  colour tables, graphic-control transparency, and compositing
  of an offset frame on the logical-screen background colour
  (transparent black when there is no global table; transparent
  frame pixels leave the background untouched; palette indices
  past the table read as black, as in the metadata reader).
- The whole file is validated first, exactly as `gif_metadata`
  does — every frame's block structure and LZW expansion count —
  so a corrupt later frame is an error even though only the
  first frame is composited. Animation playback and disposal
  compositing of later frames are the caller's job.
- Caps: 64 MiB of input and the shared pixel cap on the canvas,
  checked before allocation. An LZW code past the dictionary, a
  stream expanding short of or past its frame, a truncated
  sub-block, or trailing data after the trailer is an error.
  There is no GIF encoder.

## Metadata

`metadata(bytes)` sniffs the format and reads its header without
decoding pixels; `format_name(bytes)` returns just the format
string (`"png"`, `"jpeg"`, `"bmp"`, `"ppm"`, `"pgm"`, `"gif"`, or
`""`). `png_metadata` and `jpeg_metadata` are callable directly.

`Metadata` fields: `format`, `width`, `height`, `bit_depth`,
`channels`, `color` (PNG colour-type name, JPEG component layout,
BMP depth label), `interlaced`, `progressive`, `animated` and
`frames` (APNG/GIF animation), `arithmetic` (JPEG arithmetic
coding), `orientation`
(EXIF 1..8 for JPEG, 0 when absent), `density_x`, `density_y`,
`density_unit` (`"dpi"`, `"dpcm"`, `"pixels-per-metre"`, `"aspect"`
or `""`), `gamma_milli` (PNG `gAMA` value times 100000), `text`
(PNG `tEXt` pairs and JPEG comments, in file order) and `parts`
(PNG chunk names or JPEG marker names, in file order).

- PNG: dimensions, depth, colour type and interlace flag from
  `IHDR`, density from `pHYs`, gamma from `gAMA`, text from `tEXt`.
  Compressed `zTXt`/`iTXt` text is listed in `parts` but not
  returned; it is still inflated under the 1 MiB text cap in both
  paths, so a text bomb is an error here, not downstream.
  Chunk CRCs are verified and `IHDR` must be first and unique, so
  metadata describes the same file the decoder would accept,
  including ancillary chunk order, `iCCP` profile validity, and
  APNG structure (`animated`/`frames`); `IDAT` and `IEND` must be
  present.
- JPEG: frame dimensions, sample precision and component count from
  the start-of-frame segment, baseline vs progressive coding, JFIF
  density from `APP0`, EXIF orientation from `APP1`, comments from
  `COM`. Reading stops at the first scan (`SOS`); entropy-coded
  data is not decoded. Arithmetic-coded frames (SOF9/10/11/13/14/15)
  set `arithmetic`, `DAC` segments are named and must be whole
  conditioning pairs, and entropy tables that disagree with the
  frame coding (DAC on a Huffman frame, Huffman tables on an
  arithmetic frame) are rejected. Restart markers, a stuffed
  `FF00` byte or a second `SOI` in the header, trailing data
  after `EOI`, a header ending with neither `SOS` nor `EOI`, and
  a malformed or duplicate `DRI` segment are errors. Duplicate frame/JFIF/EXIF
  segments are rejected,
  the frame length must match its component count (at most four
  components, each with a unique ID, sampling factors of 1..4 per
  axis and a quantisation selector of 0..3), the JFIF segment
  must carry exactly the thumbnail its dimensions claim (no
  truncated thumbnail, no payload past it) with nonzero density,
  and EXIF orientation is trusted only as a single SHORT entry --
  a second orientation entry is an error, since readers disagree
  on first-wins versus last-wins.
- BMP and PPM/PGM: dimensions and depth from their headers, with
  the same field validation as the decoders (BMP depth, planes and
  depth/compression pairing, file-size field and palette --
  entries present, ending at the pixel data, reserved bytes zero,
  no palette declared on a direct-colour image -- RLE included;
  Netpbm `maxval` and whitespace rules).
- GIF: the whole block structure is walked — colour tables,
  extensions, image descriptors, trailer last with nothing after
  it — and each frame's LZW stream is counted (dictionary lengths
  only, no raster) and must expand to exactly its frame's pixel
  count, inside the logical screen. Graphic control extensions
  are checked too: one per image, disposal method 0..3 with no
  reserved bits, and none left dangling before the trailer. A header alone, an LZW stream
  expanding past or short of its frame, and a frame larger than
  the canvas are errors; `animated`/`frames` report the image
  count.
- Reported text is printable ASCII only (anything else becomes
  `?`), so metadata values cannot inject newlines or controls
  into logs or headers. Text metadata is capped at 1 MiB.
  Metadata may report dimensions above the decode pixel cap;
  decoding such an image still returns the cap error.

## Example

`blood run` executes `main.blood`, which builds a gradient, resizes,
greyscales and blurs it, encodes it as PNG/BMP/PPM, decodes the PNG
back, and reads PNG and JPEG metadata:

```text
source 8x4, bilinear 4x2
grey corner r=52, blurred centre (144, 170, 120)
encoded png=173 bmp=150 ppm=107 bytes
png round trip 8x4 identical=true
png metadata png 8x4 rgba 8-bit text=1
jpeg metadata 640x480 ycbcr 72dpi progressive=false
```

## Tests

Fixtures are generated in code — images built pixel by pixel, then
encoded and decoded back — plus embedded byte strings produced by a
reference encoder (a zlib-compressed PNG using Sub and Paeth row
filters, palette and sub-byte greyscale PNGs, baseline JPEGs in
several chroma-subsampling layouts, GIFs including an interlaced
and a dictionary-growing stream, a JPEG header, and an
EXIF-bearing JPEG header), so the decoders are checked against
bytes this package did not write. See `fixtures/README.md`.

```bash
blood check
blood test    # 74 tests
cd examples && blood run     # example program
```

Requires Blood 0.0.28+. Blood is pre-alpha; APIs may change with the
language.

## License

MIT. See `LICENSE`.
