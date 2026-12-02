"""Render Permen / Fold: a restrained architectural study, without network assets."""

from pathlib import Path
from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
SCALE = 2
# Bengkel palette: steel backdrop, navy ink, steel/bone faces.
LAV, INK = "#2E4A62", "#0E1620"


def render() -> Image.Image:
    image = Image.new("RGB", (1920 * SCALE, 1080 * SCALE), LAV)
    draw = ImageDraw.Draw(image)

    def plane(points, fill):
        draw.polygon([(round(x * SCALE), round(y * SCALE)) for x, y in points], fill=fill)

    # One folded form, three material faces. Leave both widget columns quiet.
    # The offset rear plane carries depth without cartoon outlines or shadows.
    plane([(860, 872), (1134, 256), (1316, 256), (1042, 872)], "#3B5B77")
    plane([(718, 824), (992, 208), (1224, 208), (950, 824)], INK)
    plane([(718, 824), (992, 208), (1048, 248), (792, 824)], "#4F7090")
    plane([(1048, 248), (1224, 208), (950, 824), (792, 824)], "#1B2B3A")
    plane([(992, 208), (1224, 208), (1166, 248), (1048, 248)], "#C9D6E2")
    # A restrained return fold, not another ornament.
    plane([(792, 824), (950, 824), (1104, 688), (956, 688)], "#8FB3D1")
    plane([(950, 824), (1104, 688), (1104, 732), (950, 868)], "#5B7C99")
    return image


if __name__ == "__main__":
    destination = ROOT / "assets" / "permen-fold.png"
    destination.parent.mkdir(parents=True, exist_ok=True)
    render().save(destination, optimize=True)
    print(destination)