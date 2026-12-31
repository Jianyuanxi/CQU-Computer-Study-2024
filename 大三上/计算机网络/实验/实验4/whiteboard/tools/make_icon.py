"""生成程序图标 app.ico（靛蓝圆角方块 + 白色笔迹，与 Theme.appIcon 一致）。用法：python tools/make_icon.py"""
from pathlib import Path
from PIL import Image, ImageDraw

S = 256
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle([0, 0, S - 1, S - 1], radius=S // 5, fill=(0x4F, 0x46, 0xE5, 255))


def bez(t, p0, p1, p2, p3):
    u = 1 - t
    return tuple(u**3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t**3 * e for a, b, c, e in zip(p0, p1, p2, p3))


pts = [bez(i / 60, (0.2 * S, 0.66 * S), (0.38 * S, 0.22 * S), (0.52 * S, 0.9 * S), (0.8 * S, 0.34 * S)) for i in range(61)]
w = S // 10
d.line(pts, fill="white", width=w, joint="curve")
for x, y in (pts[0], pts[-1]):
    d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill="white")
out = Path(__file__).resolve().parent.parent / "packaging" / "app.ico"
out.parent.mkdir(exist_ok=True)
img.save(out, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print(out)
