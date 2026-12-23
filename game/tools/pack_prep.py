#!/usr/bin/env python3
"""pack_prep.py <build copy of game/>   Changes how a COPY of the project stores its textures, for a smaller download.
Never run it on the real tree: tools/build.sh makes the copy. What it changes and why is in tools/pack_textures.gd."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1]).resolve()
if (root / "../.git").exists() or not (root / ".build_copy").exists():
    sys.exit("pack_prep: this is not a build copy")

def edit(path, pairs):
    old = new = path.read_text()
    for key, value in pairs:
        new = re.sub(rf"(?m)^{re.escape(key)}=.*$", lambda _: f"{key}={value}", new)
    if new != old:
        path.write_text(new)
    return new != old

models = maps = 0
for p in root.glob("assets/**/*.glb.import"):
    text = p.read_text()
    if "gltf/embedded_image_handling=2" in text and 'import_script/path=""' in text:
        models += edit(p, [("gltf/embedded_image_handling", 3), ("import_script/path", '"res://tools/pack_textures.gd"')])
for p in root.glob("assets/**/*_n*.webp.import"):  # big normal maps: 4096 px of BC5 or BC7 hardly pack at all; 4 is Basis Universal
    text = p.read_text()
    if "compress/mode=2" in text and p.with_suffix("").stat().st_size > 1_000_000:
        maps += edit(p, [("compress/mode", 4), ("compress/uastc_level", 2), ("compress/rdo_quality_loss", 1.0)])
project = root / "project.godot"
text = project.read_text()
extra = {"textures/basis_universal/zstd_supercompression_level": 19}
if "[compression]" not in text:
    text = text.rstrip() + "\n\n[compression]\n\nformats/zstd/compression_level=19\n"
for k, v in extra.items():
    if k not in text:
        text = text.replace("[rendering]\n", f"[rendering]\n\n{k}={v}", 1)
project.write_text(text)
print(f"build copy: {models} models and {maps} normal maps stored smaller")
