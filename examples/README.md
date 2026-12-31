# Example

`main.blood` in the package root is the runnable example. It builds
an 8x4 gradient pixel by pixel, resizes it with bilinear
interpolation, greyscales and box-blurs it, encodes it as PNG (with
a `tEXt` title), BMP and PPM, decodes the PNG back and compares,
then reads metadata from the PNG and from an embedded JPEG header.

Run it from the package root:

```bash
cd examples && blood run
```

Expected output:

```text
source 8x4, bilinear 4x2
grey corner r=52, blurred centre (144, 170, 120)
encoded png=173 bmp=150 ppm=107 bytes
png round trip 8x4 identical=true
png metadata png 8x4 rgba 8-bit text=1
jpeg metadata 640x480 ycbcr 72dpi progressive=false
```
