#!/usr/bin/env bash
# render.sh   Turns every .mmd here into docs/images/diagrams/<name>.png. The pages show the pictures, because the GitHub phone app shows Mermaid as code.
# Needs npx and Chrome. Change a diagram in its .mmd, run this, commit both.
set -euo pipefail; cd "$(dirname "$(readlink -f "$0")")"; t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
printf '{"executablePath":"%s","headless":"new","args":["--no-sandbox"]}' "${CHROME:-/usr/bin/google-chrome}" > "$t/pp.json"
echo '{"theme":"dark","themeVariables":{"background":"#0b0d1c","lineColor":"#26AAFF","textColor":"#f0f6fc","edgeLabelBackground":"#0b0d1c","fontSize":"18px"}}' > "$t/c.json"
export t; ls ./*.mmd | xargs -P 4 -I{} sh -c 'n=$(basename {} .mmd); npx -y @mermaid-js/mermaid-cli@11 -q -p "$t/pp.json" -c "$t/c.json" -b "#0b0d1c" -s 2 -i {} -o "../images/diagrams/$n.png" && echo "$n"'
