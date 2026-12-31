"""Bruit raccordable pour la mer et les nuages : R, G = pente, B = relief."""
import sys
import numpy as np
from PIL import Image
from noise import *
h = fbm(512, 5, 2.6); a, b = normal(fbm(512, 6, 2.2, 2, 90), 30)
c = np.clip((h - .5) * 1.25 + .5, 0, 1)
Image.fromarray((np.dstack([a * .5 + .5, b * .5 + .5, c]) * 255).astype("u1")).save(sys.argv[1] + "/noise.png")
