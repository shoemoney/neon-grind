# python3 tools/walls.py <polyhaven_texture_dir> <out_dir>
# Packs 16 Poly Haven (CC0) wall materials into two 4 x 4 sheets for Texture2DArray import.
# walls_d: colour, levelled so its mean is 0.4 linear and the shader's tint decides the hue. walls_n: normal xy + roughness.
import sys
import numpy as np
from PIL import Image
src, dst = sys.argv[1:3]
# order is the layer index used in world/signs.gd WALLS; second value = how much of the photo's own hue stays
L = [('brick_wall_10', .7), ('whitewashed_brick', .6), ('dark_brick_wall', .7), ('rusty_metal_sheet', .9), ('concrete_panels', .5), ('concrete_wall_008', .3),
     ('damaged_plaster', .9), ('plastered_wall_04', .3), ('corrugated_iron_02', .3), ('worn_corrugated_iron', .9), ('box_profile_metal_sheet', .15), ('metal_plate_02', .5),
     ('painted_metal_shutter', .3), ('marble_01', .25), ('rounded_square_tiled_wall', .15), ('large_sandstone_blocks_01', .45)]
N = 1024
d = np.zeros((N * 4, N * 4, 3), np.uint8); n = np.zeros_like(d)
for i, (name, keep) in enumerate(L):
    im = lambda t: np.asarray(Image.open(f'{src}/{name}_{t}.jpg').convert('RGB').resize((N, N), Image.LANCZOS), np.float32) / 255
    a = im('d') ** 2.2
    lum = a @ np.array([.2126, .7152, .0722], np.float32)
    a = lum[..., None] * (1 - keep) + a * keep
    mean = a.reshape(-1, 3).mean(0); a = a / (mean * .8 + mean.mean() * .2)
    a = np.clip(a * .4, 0, 1) ** (1 / 2.2)
    q = np.dstack((im('n')[..., 0], im('n')[..., 1], im('r')[..., 0]))
    y, x = i // 4 * N, i % 4 * N
    d[y:y + N, x:x + N] = a * 255; n[y:y + N, x:x + N] = q * 255
Image.fromarray(d).save(dst + '/walls_d.webp', quality=88, method=4)
Image.fromarray(n).save(dst + '/walls_n.webp', quality=90, method=4)
