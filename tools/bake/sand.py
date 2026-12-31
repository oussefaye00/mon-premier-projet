"""Carte des sols meubles (sable) pour le bruit des pas : canal B de zone_light, réduit et sans compression."""
import sys
from pathlib import Path
from PIL import Image
T = Path(__file__).resolve().parents[2] / "game/assets/tex"
Image.open(T / "zone_light.png").getchannel("B").resize((512, 512), Image.BOX).save(T / "sand.png", optimize=True)
print("sand.png", (T / "sand.png").stat().st_size)
