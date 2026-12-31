"""生成一张仿教务网风格的示例课表图片，用于测试双模型识别。"""
from PIL import Image, ImageDraw, ImageFont
import sys

out = sys.argv[1] if len(sys.argv) > 1 else "sample_timetable.png"
W, H = 1400, 980
img = Image.new("RGB", (W, H), "white")
d = ImageDraw.Draw(img)
f = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 20)
fb = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 22)
ft = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 28)
d.text((30, 20), "重庆大学 2026-2027学年 第一学期 个人课表", font=ft, fill="#1b3a6b")
x0, y0, cw, rh = 30, 80, 190, 80
days = ["节次", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
for i, t in enumerate(days):
    w = 100 if i == 0 else cw
    x = x0 if i == 0 else x0 + 100 + (i - 1) * cw
    d.rectangle([x, y0, x + w, y0 + 44], fill="#dfe8f5", outline="#9aa9c0")
    d.text((x + 10, y0 + 10), t, font=fb, fill="#1b3a6b")
for s in range(11):
    y = y0 + 44 + s * rh
    d.rectangle([x0, y, x0 + 100, y + rh], outline="#9aa9c0")
    d.text((x0 + 30, y + 26), f"第{s+1}节", font=f, fill="#333")
    for c in range(7):
        x = x0 + 100 + c * cw
        d.rectangle([x, y, x + cw, y + rh], outline="#c9d2e0")
courses = [
    ("高等数学(II)", "王建国", "A区D1305", "1-16周", 1, 1, 2),
    ("高等数学(II)", "王建国", "A区D1305", "1-16周", 4, 1, 2),
    ("数据结构", "李敏", "A区主教2201", "1-16周", 1, 3, 4),
    ("数据结构", "李敏", "A区主教2201", "1-16周", 4, 3, 4),
    ("鸿蒙应用开发", "张磊", "D区实验楼403", "3-14周", 3, 5, 6),
    ("鸿蒙应用开发", "张磊", "D区实验楼403", "3-14周", 4, 5, 6),
    ("大学物理", "刘洋", "A区D1203", "1-16周", 3, 1, 2),
    ("大学物理", "刘洋", "A区D1203", "1-16周", 5, 5, 6),
    ("概率论与数理统计", "赵琳", "A区D1108", "1-16周", 2, 3, 4),
    ("大学英语(III)", "陈晓", "A区D2108", "1-16周", 1, 9, 10),
    ("大学英语(III)", "陈晓", "A区D2108", "1-16周", 4, 9, 10),
    ("马克思主义基本原理", "孙伟", "A区D3101", "9-16周", 5, 1, 2),
]
fs = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 16)
for n, t, r, wk, day, s, e in courses:
    x = x0 + 100 + (day - 1) * cw
    y = y0 + 44 + (s - 1) * rh
    d.rectangle([x + 3, y + 3, x + cw - 3, y + (e - s + 1) * rh - 3], fill="#eef4ff", outline="#7a9bd1")
    for k, line in enumerate([n, f"{t} {wk}", r, f"第{s}-{e}节"]):
        d.text((x + 10, y + 10 + k * 34), line, font=fb if k == 0 and len(n) < 8 else fs, fill="#1b3a6b" if k == 0 else "#444")
img.save(out)
print(out)
