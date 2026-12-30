"""Hace las letras de la barra: negritas en TTF, porque Pango no lee WOFF2. Van renombradas, como pide su licencia (OFL)."""
import os
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
d = os.path.join(os.path.dirname(os.path.abspath(__file__)), "opt")
os.makedirs(d + "/letras", exist_ok=True)
for n in ("figtree", "atkinson", "lexend", "nunito", "lora", "jersey"):
    f = TTFont(f"{d}/web/{n}.woff2")
    if "fvar" in f:
        f = instancer.instantiateVariableFont(f, {"wght": 700})
    f.flavor = None
    for r in list(f["name"].names):
        if r.nameID in (1, 4, 16):
            r.string = "Barra " + "ABCDEF"[("figtree", "atkinson", "lexend", "nunito", "lora", "jersey").index(n)]
        elif r.nameID in (2, 17):
            r.string = "Bold"
        elif r.nameID == 6:
            r.string = "Barra-" + n[::-1]
        elif r.nameID in (3, 21, 22, 25):
            f["name"].names.remove(r)
    f["OS/2"].usWeightClass, f["OS/2"].fsSelection, f["head"].macStyle = 700, 0x20, 1
    f.save(f"{d}/letras/barra-{n}.ttf")
