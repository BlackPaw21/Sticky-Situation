# Draws sticky_situation.png, the sign for radiation next to the countdown. Proportions after ISO 361: disc 1, blades from 1.5 to 5, 60 degrees each.
from PIL import Image, ImageDraw

SIZE, FINE = 128, 8                        # pixels, and how much finer it is drawn first, for smooth edges
YELLOW = (255, 205, 0, 255)
n = SIZE * FINE
sign = Image.new("RGBA", (n, n), YELLOW[:3] + (0,))
d = ImageDraw.Draw(sign)


def disc(r, colour, **part):
    box = [n / 2 - r, n / 2 - r, n / 2 + r, n / 2 + r]
    (d.pieslice if part else d.ellipse)(box, fill=colour, **part)


unit = n / 10.2
for middle in (90, 210, 330):              # one blade points down
    disc(5 * unit, YELLOW, start=middle - 30, end=middle + 30)
disc(1.5 * unit, YELLOW[:3] + (0,))
disc(1 * unit, YELLOW)
sign.resize((SIZE, SIZE), Image.LANCZOS).save("sticky_situation.png")
