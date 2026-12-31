"""用 HDC 连续采集模拟器画面，用 FFmpeg 编码演示视频。"""
from pathlib import Path
import argparse
import json
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'deliverables'
CACHE = ROOT / '.hvigor' / 'demo-capture'
HDC = next((p for p in [Path('E:/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe'),
                        Path('D:/Programs/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe')]
            if p.exists()), Path('hdc'))
VERSIONS = ['01-v1-state', '02-v1-objectlink', '03-v2-trace', '04-compare']
TITLES = ['V1：直接使用 @State', 'V1：@Observed + @ObjectLink', 'V2：@ObservedV2 + @Trace', '三版同屏：同一次点击']
DETAILS = ['普通对象的深层变化无法被 @State 观察。\n实际数据已改变，商品卡片保持初始值。',
           '为商品和规格分别建立观测链路。\n规格子组件通过 @ObjectLink 接收实例。',
           '@Trace 标记变化属性，建立属性依赖。\n无需为每一层嵌套增加包装组件。',
           '一个按钮同时修改三套数据的第一件商品。\n三版数据一致，只看卡片是否刷新。']
# 与汇报 PPT 一致的配色：白底，红 = 问题，蓝 = 解决
BG, INK, MUTED, BLUE, RED = '0xFFFFFF', '0x1E1E20', '0x86909C', '0x0A59F7', '0xC7000B'


def run(args, timeout=25):
    p = subprocess.run([str(x) for x in args], capture_output=True, timeout=timeout)
    msg = (p.stdout + p.stderr).decode('utf-8', errors='replace')
    if p.returncode != 0:
        raise RuntimeError(msg)
    return msg


def hdc(*args):
    return run([HDC, *args])


def layout():
    hdc('shell', 'uitest', 'dumpLayout', '-p', '/data/local/tmp/nested-layout.json')
    hdc('file', 'recv', '/data/local/tmp/nested-layout.json', CACHE / 'layout.json')
    doc = json.loads((CACHE / 'layout.json').read_text(encoding='utf-8'))
    nodes = {}

    def walk(node):
        a = node.get('attributes', {})
        if a.get('id'):
            nodes[a['id']] = a
        for c in node.get('children', []):
            walk(c)

    walk(doc)
    return nodes, doc


def center(node):
    x1, y1, x2, y2 = map(int, re.findall(r'\d+', node['bounds']))
    return (x1 + x2) // 2, (y1 + y2) // 2


def click(point):
    hdc('shell', 'uitest', 'uiInput', 'click', str(point[0]), str(point[1]))


def wait_state(price, stock, actual, count):
    deadline = time.monotonic() + 12
    while True:
        nodes, doc = layout()
        expected = {'price-headphones': f'¥{price}', 'stock-headphones': f'库存 {stock}',
                    'price-speaker': '¥199', 'stock-speaker': '库存 35',
                    'actual-data': actual,
                    'change-count': '等待操作' if count == 0 else f'已修改 {count} 次'}
        observed = {key: nodes.get(key, {}).get('text') for key in expected}
        if observed == expected:
            return nodes, doc, observed
        if time.monotonic() > deadline:
            raise AssertionError(f'Expected {expected}; observed {observed}')
        time.sleep(0.2)


def screenshot(path, reduced=False):
    if reduced:
        hdc('shell', 'snapshot_display', '-f', '/data/local/tmp/nested-frame.png',
            '-w', '720', '-h', '1582', '-t', 'png')
    else:
        hdc('shell', 'uitest', 'screenCap', '-p', '/data/local/tmp/nested-frame.png')
    hdc('file', 'recv', '/data/local/tmp/nested-frame.png', path)


def select(version):
    deadline = time.monotonic() + 15
    while True:
        nodes, _ = layout()
        if all(key in nodes for key in ['nav-0', 'nav-1', 'nav-2', 'nav-3', 'reset-button']):
            break
        if time.monotonic() > deadline:
            raise RuntimeError('APP page is not ready; launch EntryAbility first.')
        time.sleep(0.3)
    click(center(nodes[f'nav-{version}']))
    time.sleep(1)
    nodes, _ = layout()
    click(center(nodes['reset-button']))
    if version == 3:
        return wait_compare(0)[0]
    return wait_state(299, 20, '¥299 · 库存 20', 0)[0]


def wait_compare(count):
    """同屏页：① 卡片保持初始值，②③ 卡片随数据变化。"""
    deadline = time.monotonic() + 12
    price, stock = 299 - 30 * count, 20 - count
    expected = {'price-a': '¥299', 'stock-a': '库存 20',
                'price-b': f'¥{price}', 'stock-b': f'库存 {stock}',
                'price-c': f'¥{price}', 'stock-c': f'库存 {stock}',
                'actual-data': f'三版都是 ¥{price} · 库存 {stock}',
                'change-count': '等待操作' if count == 0 else f'已修改 {count} 次'}
    while True:
        nodes, doc = layout()
        observed = {key: nodes.get(key, {}).get('text') for key in expected}
        if observed == expected:
            return nodes, doc, observed
        if time.monotonic() > deadline:
            raise AssertionError(f'Expected {expected}; observed {observed}')
        time.sleep(0.2)


def verify_compare():
    name = VERSIONS[3]
    nodes = select(3)
    row = {'version': name, 'checks': []}
    screenshot(OUT / 'screenshots' / f'{name}-before.png')
    for count in range(1, 6):
        click(center(nodes['modify-button']))
        _, doc, observed = wait_compare(count)
        row['checks'].append({'step': f'modify {count} times', 'observed': observed, 'passed': True})
        if count == 2:
            screenshot(OUT / 'screenshots' / f'{name}-after.png')
            (OUT / 'verification' / f'{name}-after-layout.json').write_text(
                json.dumps(doc, ensure_ascii=False, indent=2), encoding='utf-8')
    click(center(nodes['reset-button']))
    _, _, observed = wait_compare(0)
    row['checks'].append({'step': 'reset', 'observed': observed, 'passed': True})
    print(f'PASS {name}: only ① stays stale, ② ③ follow data, reset', flush=True)
    return row


def verify():
    report = []
    for version, name in enumerate(VERSIONS[:3]):
        nodes = select(version)
        row = {'version': name, 'checks': []}
        screenshot(OUT / 'screenshots' / f'{name}-before.png')
        click(center(nodes['modify-button']))
        p, s = (299, 20) if version == 0 else (269, 19)
        _, doc, observed = wait_state(p, s, '¥269 · 库存 19', 1)
        row['checks'].append({'step': 'modify once', 'observed': observed, 'passed': True})
        screenshot(OUT / 'screenshots' / f'{name}-after.png')
        (OUT / 'verification' / f'{name}-after-layout.json').write_text(
            json.dumps(doc, ensure_ascii=False, indent=2), encoding='utf-8')
        for count in range(2, 6):
            click(center(nodes['modify-button']))
            p, s = (299, 20) if version == 0 else (299 - 30 * count, 20 - count)
            current, _, observed = wait_state(p, s, f'¥{299-30*count} · 库存 {20-count}', count)
            row['checks'].append({'step': f'modify {count} times', 'observed': observed, 'passed': True})
        assert str(current['modify-button']['enabled']).lower() == 'false'
        click(center(nodes['reset-button']))
        _, _, observed = wait_state(299, 20, '¥299 · 库存 20', 0)
        row['checks'].append({'step': 'reset', 'observed': observed, 'passed': True})
        report.append(row)
        print(f'PASS {name}: repeated edits, unchanged control, reset, five-edit limit', flush=True)
    report.append(verify_compare())
    (OUT / 'verification' / 'runtime-checks.json').write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')


def record(version):
    name = VERSIONS[version]
    folder = CACHE / name
    folder.mkdir(parents=True, exist_ok=True)
    nodes = select(version)
    actions = [(3, 'modify-button'), (7, 'modify-button'), (11, 'reset-button'), (15, 'modify-button')]
    frames, events = [], []
    start = time.monotonic()
    while time.monotonic() - start < 20:
        elapsed = time.monotonic() - start
        if actions and elapsed >= actions[0][0]:
            _, action = actions.pop(0)
            click(center(nodes[action]))
            events.append({'at': round(time.monotonic() - start, 3), 'action': action})
        frame = folder / f'frame-{len(frames):04d}.png'
        before = time.monotonic()
        screenshot(frame, reduced=True)
        stamp = (before + time.monotonic()) / 2 - start
        frames.append((frame, stamp))
        time.sleep(max(0, 0.25 - (time.monotonic() - before)))
    end = time.monotonic() - start
    entries = []
    for i, (path, stamp) in enumerate(frames):
        duration = frames[i + 1][1] - stamp if i + 1 < len(frames) else end - stamp
        entries.extend([f"file '{path.as_posix()}'", f'duration {duration:.6f}'])
    entries.append(f"file '{frames[-1][0].as_posix()}'")
    (folder / 'frames.txt').write_text('\n'.join(entries), encoding='utf-8')
    timeline = {'version': name, 'duration': end, 'frames': len(frames), 'events': events,
                'capture': 'Continuous HDC device snapshots with original capture intervals',
                'effectiveCaptureFps': round(len(frames) / end, 2)}
    (OUT / 'verification' / f'{name}-recording.json').write_text(
        json.dumps(timeline, ensure_ascii=False, indent=2), encoding='utf-8')
    shutil.copyfile('C:/Windows/Fonts/msyh.ttc', folder / 'font.ttc')
    texts = {'title': TITLES[version], 'details': DETAILS[version],
             'intro': '初始状态：¥299 / 库存 20',
             'first': '第 1 次修改：实际 ¥269 / 库存 19',
             'second': '第 2 次修改：实际 ¥239 / 库存 18',
             'reset': '重置：恢复 ¥299 / 库存 20',
             'last': '再次修改：复现同样的观察结果',
             'result': ['观察商品卡片：仍为 ¥299 / 库存 20', '观察商品卡片：与实际数据同步更新',
                        '观察商品卡片：与实际数据同步更新', '观察卡片：只有 ① 停在 ¥299，② ③ 同步更新'][version],
             'footer': '嵌套对象状态管理实验 · HarmonyOS 原生 APP\n每次：价格 −30 元，库存 −1；' +
                       ('三个版本同时修改。' if version == 3 else '音箱作为对照。')}
    for key, text in texts.items():
        (folder / f'{key}.txt').write_text(text, encoding='utf-8')
    filters = ['[0:v]fps=25,scale=-2:920,pad=iw+4:ih+4:2:2:color=0xC9CDD4[phone]',
               f'color=c={BG}:s=1600x1000:r=25[bg]',
               '[bg][phone]overlay=68:38:shortest=1[base]']
    draw = []

    def caption(key, x, y, size, color, enable=None):
        f = f"drawtext=fontfile=font.ttc:textfile={key}.txt:x={x}:y={y}:fontsize={size}:fontcolor={color}:line_spacing=18"
        if enable:
            f += f":enable='{enable}'"
        draw.append(f)

    accent = RED if version == 0 else BLUE
    caption('title', 565, 160, 36, INK)
    caption('details', 565, 245, 28, MUTED)
    bounds = [0] + [e['at'] for e in events] + [end + 1]
    for i, key in enumerate(['intro', 'first', 'second', 'reset', 'last']):
        caption(key, 565, 440, 30, accent, f'between(t,{bounds[i]:.3f},{bounds[i+1]:.3f})')
    caption('result', 565, 525, 28, RED if version in (0, 3) else BLUE)
    caption('footer', 565, 820, 23, MUTED)
    filters.append('[base]' + ','.join(draw) + '[out]')
    ffmpeg = shutil.which('ffmpeg')
    args = [ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', '-f', 'concat', '-safe', '0',
            '-i', 'frames.txt', '-filter_complex', ';'.join(filters), '-map', '[out]',
            '-c:v', 'libx264', '-preset', 'fast', '-crf', '19', '-pix_fmt', 'yuv420p',
            '-movflags', '+faststart', '-t', str(end), str(OUT / 'videos' / f'{name}.mp4')]
    p = subprocess.run(args, cwd=folder, capture_output=True, timeout=120)
    if p.returncode:
        raise RuntimeError(p.stderr.decode('utf-8', errors='replace'))
    print(f'RECORDED {name}: {len(frames)} actual device frames / {end:.1f}s', flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--verify', action='store_true')
    parser.add_argument('--record', type=int, choices=[0, 1, 2, 3])
    args = parser.parse_args()
    CACHE.mkdir(parents=True, exist_ok=True)
    for name in ['screenshots', 'videos', 'verification']:
        (OUT / name).mkdir(parents=True, exist_ok=True)
    if args.verify:
        verify()
    if args.record is not None:
        record(args.record)


if __name__ == '__main__':
    main()
