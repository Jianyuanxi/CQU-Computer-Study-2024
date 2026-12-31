"""渝大掌上 logo：校徽风格徽章（双圆环 + 弧形校名 + 1929 + 盾牌内书本与两江），红色底。
用法：python tools/logo.py <工程目录>
输出：分层图标前景/背景、启动图标、应用内 logo、报告封面用 report_assets/logo.png
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont

proj = sys.argv[1]
media = os.path.join(proj, 'entry/src/main/resources/base/media')
assets = os.path.join(proj, 'report_assets')
os.makedirs(assets, exist_ok=True)

S = 4096  # 超采样画布，最后缩到 1024
u = S / 100
GOLD = (246, 196, 82, 255)
WHITE = (255, 255, 255, 255)
RED = (176, 30, 36, 255)
SERIF = 'C:/Windows/Fonts/timesbd.ttf'


def bezier(p0, p1, p2, p3, n=200):
    out = []
    for i in range(n + 1):
        t = i / n
        out.append(tuple((1-t)**3*p0[k] + 3*(1-t)**2*t*p1[k] + 3*(1-t)*t**2*p2[k] + t**3*p3[k] for k in range(2)))
    return out


def ring(d, cx, cy, r, w, color):
    d.ellipse([cx-r, cy-r, cx+r, cy+r], outline=color, width=int(w))


def arc_text(img, text, cx, cy, r, center_deg, size, color, bottom=False):
    """沿圆弧写字；bottom=True 时写在下半圆、字头朝外"""
    font = ImageFont.truetype(SERIF, int(size))
    widths = [font.getlength(ch) for ch in text]
    spacing = size * 0.18
    total = sum(widths) + spacing * (len(text) - 1)
    span = math.degrees(total / r)
    a = center_deg + (span / 2 if bottom else -span / 2)
    for ch, w in zip(text, widths):
        step = math.degrees((w + spacing) / r)
        mid = a + (-step / 2 if bottom else step / 2)
        x = cx + r * math.cos(math.radians(mid))
        y = cy + r * math.sin(math.radians(mid))
        tile = Image.new('RGBA', (int(size * 2), int(size * 2)), (0, 0, 0, 0))
        ImageDraw.Draw(tile).text((size, size), ch, font=font, fill=color, anchor='mm')
        rot = -(mid + 90) if not bottom else -(mid - 90)
        tile = tile.rotate(rot, resample=Image.BICUBIC)
        img.alpha_composite(tile, (int(x - size), int(y - size)))
        a += -step if bottom else step


def background():
    img = Image.new('RGBA', (S, S))
    d = ImageDraw.Draw(img)
    top, bot = (150, 20, 28), (222, 62, 48)
    for i in range(0, 2 * S, 8):  # 135° 斜向渐变
        t = i / (2 * S)
        c = tuple(int(top[k] + (bot[k] - top[k]) * t) for k in range(3)) + (255,)
        d.line([(i, 0), (0, i)], fill=c, width=10)
    return img


def foreground():
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = 50*u, 50*u
    # 双圆环（校徽外形）
    ring(d, cx, cy, 33*u, 2.0*u, WHITE)
    ring(d, cx, cy, 24.5*u, 0.8*u, WHITE)
    # 上弧校名、下弧建校年份
    arc_text(img, 'CHONGQING UNIVERSITY', cx, cy, 28.6*u, -90, 4.6*u, WHITE)
    arc_text(img, '1929', cx, cy, 28.6*u, 90, 5.0*u, GOLD, bottom=True)
    for a in (-4, 184):  # 校名与年份之间的分隔点
        x = cx + 28.6*u*math.cos(math.radians(a))
        y = cy + 28.6*u*math.sin(math.radians(a))
        r = 1.0*u
        d.ellipse([x-r, y-r, x+r, y+r], fill=GOLD)
    # 盾牌
    top_y, bot_y, half = 36*u, 67*u, 13.5*u
    shield = [(cx-half, top_y), (cx+half, top_y)]
    shield += bezier((cx+half, top_y), (cx+half, 55*u), (cx+6*u, 62*u), (cx, bot_y))[1:]
    shield += bezier((cx, bot_y), (cx-6*u, 62*u), (cx-half, 55*u), (cx-half, top_y))[1:]
    d.polygon(shield, fill=WHITE)
    # 盾内：打开的书（红）
    lt = bezier((cx-9.5*u, 42*u), (cx-7*u, 40*u), (cx-3*u, 40*u), (cx-0.8*u, 42.5*u))
    left = lt + [(cx-0.8*u, 52*u)] + bezier((cx-0.8*u, 52*u), (cx-3*u, 49.6*u), (cx-7*u, 49.6*u), (cx-9.5*u, 51.4*u))[1:]
    rt = bezier((cx+0.8*u, 42.5*u), (cx+3*u, 40*u), (cx+7*u, 40*u), (cx+9.5*u, 42*u))
    right = rt + [(cx+9.5*u, 51.4*u)] + bezier((cx+9.5*u, 51.4*u), (cx+7*u, 49.6*u), (cx+3*u, 49.6*u), (cx+0.8*u, 52*u))[1:]
    d.polygon(left, fill=RED)
    d.polygon(right, fill=RED)
    # 盾内：两江波纹（金），用细长多边形画，避免粗线接缝
    for y0 in (55.5*u, 59.5*u):
        w = 2.0*u if y0 < 57*u else 1.6*u
        span = 8.5*u if y0 < 57*u else 6*u
        top = bezier((cx-span, y0), (cx-span/3, y0-2.2*u), (cx+span/3, y0+2.2*u), (cx+span, y0))
        bot = [(x, y + w) for x, y in reversed(top)]
        d.polygon(top + bot, fill=GOLD)
    return img


def rounded_mask(size, radius):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size-1, size-1], radius=radius, fill=255)
    return m


bg, fg = background(), foreground()
# 桌面图标读 AppScope 的，模块级的也一起写
for d in (media, os.path.join(proj, 'AppScope/resources/base/media')):
    bg.resize((1024, 1024), Image.LANCZOS).save(os.path.join(d, 'background.png'))
    fg.resize((1024, 1024), Image.LANCZOS).save(os.path.join(d, 'foreground.png'))
full = Image.alpha_composite(bg, fg).resize((1024, 1024), Image.LANCZOS)
logo = Image.new('RGBA', (1024, 1024), (0, 0, 0, 0))
logo.paste(full, (0, 0), rounded_mask(1024, 230))
logo.save(os.path.join(assets, 'logo.png'))
logo.resize((152, 152), Image.LANCZOS).save(os.path.join(media, 'startIcon.png'))
logo.resize((256, 256), Image.LANCZOS).save(os.path.join(media, 'app_logo.png'))
print('ok')
