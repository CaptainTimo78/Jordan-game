#!/bin/bash
# Builds the browser version and assembles build/artifact/ for hosting.
#   tools/build_web.sh
# Needs Godot 4.7.1 on PATH and the web template
# (~/.local/share/godot/export_templates/4.7.1.stable/web_nothreads_release.zip).
# The engine .wasm is split into parts under 15 MB (the artifact host's
# per-file limit) and binaries are named .wasm (a type the host serves);
# web/launcher.html stitches the parts together and maps index.pck at load.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/web build/artifact
mkdir -p build/web build/artifact
godot --headless --path . --export-release "Web" build/web/index.html > build/export.log 2>&1
python3 - <<'PY'
import json, re
data = open("build/web/index.wasm", "rb").read()
n = 3
size = -(-len(data) // n)
for i in range(n):
    open(f"build/artifact/index.part{i}.wasm", "wb").write(data[i * size:(i + 1) * size])
pck = len(open("build/web/index.pck", "rb").read())
page = open("web/launcher.html", encoding="utf-8").read()
page = re.sub(r"var WASM_SIZE = \d+;", f"var WASM_SIZE = {len(data)};", page)
page = re.sub(r"var PCK_SIZE = \d+;", f"var PCK_SIZE = {pck};", page)
open("build/artifact/yalla.html", "w", encoding="utf-8").write(page)
print(f"wasm {len(data)} bytes in {n} parts, pck {pck} bytes")
PY
cp build/web/index.pck build/artifact/index.pck.wasm
cp build/web/index.js build/web/index.audio.worklet.js build/web/index.audio.position.worklet.js build/artifact/
cp docs/screenshots/drive_modern.jpg build/artifact/still_modern.jpg
cp docs/screenshots/drive_nostalgic.jpg build/artifact/still_nostalgic.jpg
du -sh build/artifact
