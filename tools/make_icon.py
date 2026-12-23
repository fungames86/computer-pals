"""Draw the Stick Desk Dock icon. Original art, not a copied character."""
from PIL import Image, ImageDraw

SIZE = 1024
img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)
draw.rounded_rectangle((64, 64, 960, 960), radius=220, fill=(28, 36, 48, 255))


def limb(start, swing, length, color, width=34):
    import math
    end = (
        start[0] + math.sin(swing) * length,
        start[1] + math.cos(swing) * length,
    )
    draw.line([start, end], fill=(10, 10, 10, 255), width=width + 16)
    draw.line([start, end], fill=color, width=width)
    return end


def stick(cx, cy, color, facing=1):
    hip = (cx, cy + 70)
    shoulder = (cx, cy - 90)
    limb(hip, 0.55 * facing, 150, color)
    limb(hip, -0.35 * facing, 150, color)
    limb(shoulder, -0.7 * facing, 120, color)
    limb(shoulder, 0.45 * facing, 120, color)
    draw.line([hip, shoulder], fill=(10, 10, 10, 255), width=50)
    draw.line([hip, shoulder], fill=color, width=34)
    r = 62
    head = (cx - r, cy - 250, cx + r, cy - 250 + r * 2)
    draw.ellipse((head[0] - 6, head[1] - 6, head[2] + 6, head[3] + 6), fill=(10, 10, 10, 255))
    draw.ellipse(head, fill=color)


stick(512, 620, (250, 110, 20, 255), facing=1)
img.save("/Users/elirodgers/GameStudio/projects/stick-desk/assets/AppIcon.png")
print("icon ok")
