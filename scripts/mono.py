"""Deja en Maple Mono las formas de siempre de @ $ % &, que de fábrica vienen cortadas o sin cola.

    pip install fonttools
    python scripts/mono.py

Las formas ya vienen en la letra (variante cv01, OFL 1.1). Se copian sobre las de fábrica para que
valgan sin depender de que el sistema encienda la variante. Correrlo dos veces no cambia nada más.
"""
from copy import deepcopy
from pathlib import Path

from fontTools.ttLib import TTFont

FONTS = Path(__file__).parent.parent / "assets" / "fonts"
GLYPHS = ["at", "dollar", "percent", "ampersand"]

for path in sorted(FONTS.glob("MapleMono*.ttf")):
    font = TTFont(path, recalcTimestamp=False)
    glyf, hmtx = font["glyf"], font["hmtx"]
    for name in GLYPHS:
        glyf[name] = deepcopy(glyf[f"{name}.cv01"])
        hmtx[name] = hmtx[f"{name}.cv01"]
    font.save(path)
    print(path.name)
