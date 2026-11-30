#!/bin/bash
# Copies the web build (build/artifact/, made by tools/build_web.sh) into
# docs/play/ as a standalone public site for GitHub Pages:
#   https://<owner>.github.io/<repo>/        -> redirects to play/
#   https://<owner>.github.io/<repo>/play/   -> the launcher (Laptop / Phone)
# One-time setup on GitHub: Settings -> Pages -> "Deploy from a branch",
# pick the branch and the /docs folder.
#   tools/build_web.sh && tools/publish_pages.sh
set -euo pipefail
cd "$(dirname "$0")/.."
SITE_URL="${SITE_URL:-https://captaintimo78.github.io/Jordan-game}"
test -f build/artifact/yalla.html || { echo "run tools/build_web.sh first"; exit 1; }
rm -rf docs/play
mkdir -p docs/play
cp build/artifact/index.js build/artifact/index.audio.worklet.js build/artifact/index.audio.position.worklet.js \
   build/artifact/index.part0.wasm build/artifact/index.part1.wasm build/artifact/index.part2.wasm \
   build/artifact/index.pck.wasm build/artifact/still_modern.jpg build/artifact/still_nostalgic.jpg docs/play/
SITE_URL="$SITE_URL" python3 - <<'PY'
import os
src = open("build/artifact/yalla.html", encoding="utf-8").read()
cut = src.index("</style>") + len("</style>")
head, body = src[:cut], src[cut:]
head = head.replace('<meta name="claude:viewport-fit-sides" content="cover">\n', "")
site = os.environ["SITE_URL"]
meta = f'''<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="description" content="Yalla: come home to Amman after 25 years. Chapter 1 plays in the browser on a laptop or a phone.">
<meta property="og:title" content="Yalla يلّا · Chapter 1: Homecoming">
<meta property="og:description" content="Land at Queen Alia, meet Mohammed, ride up Airport Road at golden hour. Play in the browser on a laptop or a phone.">
<meta property="og:image" content="{site}/play/still_modern.jpg">
<meta property="og:url" content="{site}/play/">
<meta name="theme-color" content="#17121c">
'''
page = "<!doctype html>\n<html lang=\"en\">\n<head>\n" + meta + head + "\n</head>\n<body>\n" + body + "\n</body>\n</html>\n"
open("docs/play/index.html", "w", encoding="utf-8").write(page)
redirect = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Yalla · play</title>
<meta property="og:title" content="Yalla يلّا · Chapter 1: Homecoming">
<meta property="og:description" content="Play in the browser on a laptop or a phone.">
<meta property="og:image" content="{site}/play/still_modern.jpg">
<meta http-equiv="refresh" content="0; url=play/">
<link rel="canonical" href="{site}/play/">
<style>body{{margin:0;min-height:100vh;display:grid;place-items:center;background:#17121c;color:#f4ecdc;font:16px system-ui,sans-serif}}a{{color:#f0a35e}}</style>
</head>
<body>
<p>Opening the game… <a href="play/">tap here if it doesn't open</a></p>
<script>location.replace("play/");</script>
</body>
</html>
'''
open("docs/index.html", "w", encoding="utf-8").write(redirect)
PY
touch docs/.nojekyll
du -sh docs/play
echo "site: $SITE_URL/"
