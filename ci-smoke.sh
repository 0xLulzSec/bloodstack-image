#!/usr/bin/env bash
# CI smoke for bloodstack-image: README example output verbatim, and
# a clean consumer package running the README quick-start snippet
# verbatim through a path dependency. No CLI ships in examples/
# (it is a runnable example program, not a CLI), so there are no
# CLI exit codes to pin beyond the example's own exit 0.
set -u
export PATH="$HOME/.blood/bin:$PATH"
BLOOD_BIN="${BLOOD_BIN:-blood}"
cd "$(dirname "$0")" || exit 1
TMP="$(mktemp -d /tmp/bloodstack-image-smoke.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
fails=0
expect_rc() { # wanted label command...
  local want="$1" label="$2"; shift 2
  "$@" > "$TMP/out.txt" 2> "$TMP/err.txt"
  local rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "SMOKE FAIL: $label: exit $rc, want $want"
    cat "$TMP/out.txt" "$TMP/err.txt"
    fails=$((fails+1))
  else
    echo "ok: $label (exit $rc)"
  fi
}

# README example, verbatim output (README "Example" section).
run_example() { (cd examples && timeout 300 "$BLOOD_BIN" run); }
expect_rc 0 "example blood run" run_example
cat > "$TMP/expected-example.txt" <<'EOF'
source 8x4, bilinear 4x2
grey corner r=52, blurred centre (144, 170, 120)
encoded png=173 bmp=150 ppm=107 bytes
png round trip 8x4 identical=true
png metadata png 8x4 rgba 8-bit text=1
jpeg metadata 640x480 ycbcr 72dpi progressive=false
EOF
diff -u "$TMP/expected-example.txt" "$TMP/out.txt" \
  || { echo "SMOKE FAIL: example output drifted from README"; fails=$((fails+1)); }

# Clean consumer: fresh package, path dependency on this library,
# README quick-start snippet verbatim as its main.
mkdir -p "$TMP/ws/consumer"
cp -r "$PWD" "$TMP/ws/bloodstack-image"
cat > "$TMP/ws/workspace.blood" <<'EOF'
Workspace {
    members: ["consumer", "bloodstack-image"]
    toolchain: "0.0.30"
}
EOF
cat > "$TMP/ws/consumer/package.blood" <<'EOF'
Package {
    name: "image_consumer"
    version: "0.1.0"
    entry: "app.main"
    caps: [.Stdio]
    deps: [
        Dep { name: "bloodstack_image", source: .Path { path: "../bloodstack-image" }, caps: [] }
    ]
}
EOF
cat > "$TMP/ws/consumer/main.blood" <<'EOF'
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
EOF
run_consumer() { (cd "$TMP/ws/consumer" && timeout 300 "$BLOOD_BIN" run); }
expect_rc 0 "clean consumer blood run" run_consumer
grep -qx 'thumbnail png is 81 bytes' "$TMP/out.txt" \
  || { echo "SMOKE FAIL: consumer quick-start output"; cat "$TMP/out.txt"; fails=$((fails+1)); }

echo "image smoke: $fails failure(s)"
[ "$fails" -eq 0 ]
