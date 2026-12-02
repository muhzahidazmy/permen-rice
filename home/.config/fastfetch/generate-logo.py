"""Generate the Permen lavender sticker used by fastfetch."""

from pathlib import Path

from PIL import Image, ImageDraw


def make_logo() -> Image.Image:
    scale = 4
    card = Image.new("RGBA", (112 * scale, 112 * scale))
    draw = ImageDraw.Draw(card)
    draw.rounded_rectangle((0, 0, 111 * scale, 111 * scale), radius=27 * scale, fill="#8FB3D1")
    for x, y in ((56, 36), (36, 56), (76, 56), (56, 76)):
        r = 11 * scale
        x, y = x * scale, y * scale
        draw.ellipse((x - r, y - r, x + r, y + r), fill="#0E1620")
    draw.ellipse((47 * scale, 47 * scale, 65 * scale, 65 * scale), fill="#D4FF3F")
    card = card.rotate(6, Image.Resampling.BICUBIC, expand=True)
    canvas = Image.new("RGBA", (144 * scale, 144 * scale), "#0E1620")
    x = (canvas.width - card.width) // 2
    y = (canvas.height - card.height) // 2 - 3 * scale
    shadow = Image.new("RGBA", card.size, "#070C12")
    shadow.putalpha(card.getchannel("A"))
    canvas.alpha_composite(shadow, (x + 2 * scale, y + 6 * scale))
    canvas.alpha_composite(card, (x, y))
    return canvas.resize((288, 288), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    make_logo().save(Path(__file__).with_name("permen.png"))