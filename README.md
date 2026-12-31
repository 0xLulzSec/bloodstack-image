# bloodstack-image

Image processing for **Blood Lang**, written in pure Blood: one RGBA
pixel buffer, resize/crop/grayscale/blur transforms, PPM/PGM and BMP
codecs, a PNG decoder and encoder, and header metadata readers for
PNG and JPEG (plus BMP, PPM/PGM and GIF). No FFI and no dependencies
beyond the Blood standard library — its zlib/deflate support inflates
PNG `IDAT` data, everything else is in this package.

## Install

```bash
blood pkg add github:0xLulzSec/bloodstack-image@v0.1.0 --name bloodstack_image
```

Or vendor the package and add it as a path dependency in
`package.blood`.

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

Sizes are capped at 268,435,456 pixels so a hostile header cannot
ask for an unbounded allocation. Every fallible call returns
`Result<_, str>` with a descriptive message; malformed input never
panics.

## Transforms

Each transform returns a new `Image` and leaves the source alone.

| Call | Behaviour |
|---|---|
| `img.crop(x, y, w, h)` | Rectangle fully inside the image, else an error |
| `img.resize_nearest(w, h)` | Nearest neighbour, centre-aligned sampling |
| `img.resize_bilinear(w, h)` | Bilinear interpolation, edges clamped, alpha interpolated too |
| `img.grayscale()` | Rec. 601 luma `(299R + 587G + 114B) / 1000`, alpha preserved |
| `img.box_blur(radius)` | Separable box blur, border pixels clamp; radius 0 copies |
| `img.invert()` | Colour channels inverted, alpha preserved |
| `img.flip_horizontal()` / `img.flip_vertical()` | Mirror flips |

## Formats

`decode(bytes)` sniffs the header and dispatches to the PNG, BMP or
PPM/PGM decoder. The individual codecs are also callable directly.

### PPM / PGM

- Decode `P6`/`P3` colour and `P5`/`P2` greyscale, binary and ASCII.
- Header `#` comments anywhere whitespace may appear.
- `maxval` 1..65535; samples scale to 8 bits, with two big-endian
  bytes per sample above `maxval` 255.
- Encode binary `P6` (`encode_ppm`) and `P5` greyscale
  (`encode_pgm`). Alpha has no place in Netpbm and is dropped.
- The `P7` PAM variant is not read.

### BMP

- Decode uncompressed (`BI_RGB`) 8-bit palette, 24-bit and 32-bit
  images, bottom-up or top-down, with row padding honoured.
- Encode 24-bit (`encode_bmp`, alpha dropped) or 32-bit
  (`encode_bmp32`, alpha byte preserved), bottom-up.
- RLE-compressed and bitfield BMPs return an error naming the
  compression value; other depths (1/4/16bpp) are rejected by name.

### PNG

- Decode colour types 0 (greyscale), 2 (RGB), 3 (palette),
  4 (greyscale+alpha) and 6 (RGBA).
- Bit depths 1/2/4/8 for greyscale and palette, 8/16 for the rest.
  Sub-byte samples scale to 8 bits; 16-bit samples scale by value,
  so `0x8000` becomes 128.
- All five row filters (None, Sub, Up, Average, Paeth), `PLTE` and
  `tRNS` transparency (palette alpha, greyscale and RGB transparent
  samples), and chunk CRC verification.
- Encode 8-bit RGBA (`encode_png`), 8-bit RGB (`encode_png_rgb`),
  or RGBA with one `tEXt` chunk (`encode_png_with_text`). Rows use
  filter None and the `IDAT` stream is zlib-compressed.
- Interlaced (Adam7) images return an error rather than a partial
  picture; `png_metadata` still reports their header.

### JPEG and GIF

JPEG and GIF support is header metadata only (next section). Their
pixel data uses entropy coding this package does not implement, and
`decode()` says so in its error instead of guessing.

## Metadata

`metadata(bytes)` sniffs the format and reads its header without
decoding pixels; `format_name(bytes)` returns just the format
string (`"png"`, `"jpeg"`, `"bmp"`, `"ppm"`, `"pgm"`, `"gif"`, or
`""`). `png_metadata` and `jpeg_metadata` are callable directly.

`Metadata` fields: `format`, `width`, `height`, `bit_depth`,
`channels`, `color` (PNG colour-type name, JPEG component layout,
BMP depth label), `interlaced`, `progressive`, `orientation`
(EXIF 1..8 for JPEG, 0 when absent), `density_x`, `density_y`,
`density_unit` (`"dpi"`, `"dpcm"`, `"pixels-per-metre"`, `"aspect"`
or `""`), `gamma_milli` (PNG `gAMA` value times 100000), `text`
(PNG `tEXt` pairs and JPEG comments, in file order) and `parts`
(PNG chunk names or JPEG marker names, in file order).

- PNG: dimensions, depth, colour type and interlace flag from
  `IHDR`, density from `pHYs`, gamma from `gAMA`, text from `tEXt`.
  Compressed `zTXt`/`iTXt` text is listed in `parts` but not decoded.
- JPEG: frame dimensions, sample precision and component count from
  the start-of-frame segment, baseline vs progressive coding, JFIF
  density from `APP0`, EXIF orientation from `APP1`, comments from
  `COM`. Reading stops at the first scan (`SOS`); entropy-coded
  data is not decoded. Arithmetic-coded frames report their header
  the same way.
- BMP, PPM/PGM and GIF: dimensions and depth from their headers.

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
filters, palette and sub-byte greyscale PNGs, a JPEG header, an
EXIF-bearing JPEG header), so the decoders are checked against
bytes this package did not write. See `fixtures/README.md`.

```bash
blood check
blood test    # 24 tests
cd examples && blood run     # example program
```

Requires Blood 0.0.28+. Blood is pre-alpha; APIs may change with the
language.

## License

MIT. See `LICENSE`.
