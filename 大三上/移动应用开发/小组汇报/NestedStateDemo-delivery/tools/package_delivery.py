"""生成可离线阅读的交付说明、媒体清单和包含工程源码的交付压缩包。"""
from pathlib import Path
from html import escape
from html.parser import HTMLParser
import hashlib
import json
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'deliverables'
NAMES = ['01-v1-state', '02-v1-objectlink', '03-v2-trace', '04-compare']
TITLES = ['V1 · 直接使用 @State', 'V1 · @Observed / @ObjectLink', 'V2 · @ObservedV2 / @Trace',
          '同屏对比 · 三个版本同时修改']
RESULTS = ['数据已经改变；商品卡片仍显示 ¥299 / 库存 20。',
           '商品与规格分别由子组件观察，卡片同步显示 ¥269 / 库存 19。',
           '直接读取深层 @Trace 属性，卡片同步显示 ¥269 / 库存 19。',
           '一个按钮同时修改三套数据：数据都变了，只有 ① 的卡片停在 ¥299。']
# 每节两张截图的说明：(修改前, 修改后)
CAPTIONS = [(('修改前', '实际数据：¥299 / 库存 20'), ('修改一次后', '实际数据：¥269 / 库存 19'))] * 3 + [
    (('修改前', '三版都是 ¥299 / 库存 20'), ('修改两次后', '三版数据都是 ¥239 / 库存 18'))]
HINTS = ['初始 → 修改一次 → 再改一次 → 重置 → 再次修改。观察耳机卡片、实际数据读数和对照音箱。'] * 3 + [
    '初始 → 修改一次 → 再改一次 → 重置 → 再次修改。观察三列卡片：① 不动，② ③ 跟着变。']


def main():
    manifest = []
    for name in NAMES:
        path = OUT / 'videos' / f'{name}.mp4'
        info = json.loads(subprocess.check_output([
            shutil.which('ffprobe'), '-v', 'error', '-show_format', '-show_streams',
            '-of', 'json', str(path)], encoding='utf-8'))
        assert float(info['format']['duration']) >= 18
        stream = next(s for s in info['streams'] if s['codec_type'] == 'video')
        assert stream['codec_name'] == 'h264' and stream['width'] == 1600 and stream['height'] == 1000
        manifest.append({'file': f'videos/{path.name}', 'bytes': path.stat().st_size,
                         'duration': info['format']['duration'], 'video': stream})
    (OUT / 'verification' / 'media-info.json').write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
    runtime = json.loads((OUT / 'verification' / 'runtime-checks.json').read_text(encoding='utf-8'))
    assert len(runtime) == 4 and all(all(c['passed'] for c in r['checks']) for r in runtime)
    assert json.loads((OUT / 'verification' / 'code-linter.json').read_text(encoding='utf-8-sig')) == []
    sections = []
    for i, name in enumerate(NAMES):
        code_path = OUT / 'code' / f'{name}.ets'
        code_html = ''
        if code_path.exists():
            code = code_path.read_text(encoding='utf-8')
            code_html = f'<details open><summary>独立精简代码 · {len(code.splitlines())} 行 <a href="code/{name}.ets" download>下载 .ets</a></summary><pre><code>{escape(code)}</code></pre></details>'
        duration = float(manifest[i]['duration'])
        (b1, b2), (a1, a2) = CAPTIONS[i]
        sections.append(f'''
        <section id="v{i}" class="{'problem' if i == 0 else 'solved'}">
          <div class="section-head"><span class="number">0{i+1}</span><div><h2>{escape(TITLES[i])}</h2><p>{RESULTS[i]}</p></div></div>
          <div class="shots">
            <figure><figcaption><b>{b1}</b><span>{b2}</span></figcaption><a href="screenshots/{name}-before.png"><img src="screenshots/{name}-before.png" alt="{escape(TITLES[i])} {b1}的设备原始截图" loading="lazy"></a></figure>
            <figure><figcaption><b>{a1}</b><span>{a2}</span></figcaption><a href="screenshots/{name}-after.png"><img src="screenshots/{name}-after.png" alt="{escape(TITLES[i])} {a1}的设备原始截图" loading="lazy"></a></figure>
          </div>
          <h3>短录屏 <small>{duration:.1f} 秒 · H.264 · 带说明字幕</small></h3>
          <video controls preload="metadata" poster="screenshots/{name}-before.png"><source src="videos/{name}.mp4" type="video/mp4">请下载 <a href="videos/{name}.mp4">MP4 视频</a> 播放。</video>
          <p class="hint">{HINTS[i]}</p>
          {code_html}
        </section>''')
    html = '''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>ArkTS 状态管理实验室 · 交付说明</title>
    <style>
    :root{color-scheme:light;--ink:#1e1e20;--muted:#86909c;--teal:#0a59f7;--red:#c7000b;--bg:#f5f7fa;--blue-t:#eaf1fe;--red-t:#fdecec}
    *{box-sizing:border-box}body{margin:0;background:#fff;color:var(--ink);font:16px/1.75 "Microsoft YaHei",sans-serif}
    .logos{display:flex;align-items:center;gap:10px}.logos img{height:30px}.problem .number{color:var(--red);background:var(--red-t)}.problem h2{color:var(--red)}.solved h2{color:var(--teal)}
    .card,section{background:var(--bg)!important}figure{background:#fff!important}h1 em{font-style:normal;color:var(--red)}
    nav a,.number,.note{background:var(--blue-t)!important}pre{background:#1e1e1e!important;color:#d4d4d4!important}
    main{max-width:1120px;margin:auto;padding:50px 32px 70px}a{color:var(--teal);text-underline-offset:4px}header{margin-bottom:36px}
    .brand{font-weight:700;letter-spacing:3px;color:var(--teal);font-size:13px}h1{font-size:36px;line-height:1.35;margin:14px 0}h2{font-size:24px;margin:0}h3{margin:30px 0 12px;font-size:18px}p{margin:8px 0}header p{color:var(--muted)}
    .actions{display:flex;flex-wrap:wrap;gap:12px;margin:25px 0}.actions a{padding:10px 18px;border-radius:12px;background:var(--ink);color:white;text-decoration:none}.actions a:first-child{background:var(--teal)}
    .card,section{background:white;border-radius:24px;padding:28px;margin-bottom:28px}.table-wrap{overflow-x:auto}table{width:100%;border-collapse:collapse;font-size:14px}th,td{text-align:left;border-bottom:1px solid #e8eef0;padding:13px 10px}th{color:var(--muted);font-weight:500}tr:last-child td{border:0}
    nav{display:flex;gap:12px;margin:26px 0;flex-wrap:wrap}nav a{background:#e4f1f1;padding:8px 15px;border-radius:10px;text-decoration:none;font-size:14px}.section-head{display:flex;gap:18px;align-items:flex-start;margin-bottom:25px}.section-head p{color:var(--muted);font-size:14px}.number{color:var(--teal);background:#e4f1f1;padding:8px 12px;border-radius:12px;font-size:20px;font-weight:700}
    .shots{display:grid;grid-template-columns:1fr 1fr;gap:24px}figure{margin:0;border-radius:18px;background:var(--bg);padding:16px;text-align:center}figcaption{display:flex;flex-direction:column;text-align:left;margin-bottom:15px;font-size:14px}figcaption span{color:var(--muted);font-size:12px}figure img{width:100%;max-width:300px;border-radius:10px;box-shadow:0 8px 20px #182e3810}
    video{display:block;width:100%;max-height:680px;background:var(--bg);border-radius:16px}small{font-size:12px;font-weight:400;color:var(--muted);margin-left:12px}.hint{font-size:13px;color:var(--muted)}details{margin-top:24px}summary{cursor:pointer;font-weight:600;font-size:14px}summary a{float:right;font-weight:400}pre{overflow-x:auto;padding:22px;border-radius:16px;background:var(--ink);color:#d4e9eb;font:13px/1.7 Consolas,monospace;tab-size:2;white-space:pre}li{margin:8px 0}.note{background:#e4f1f1;border-radius:14px;padding:15px 18px;font-size:14px}footer{font-size:13px;color:var(--muted)}
    @media(max-width:640px){main{padding:26px 14px}h1{font-size:28px}h2{font-size:19px}.card,section{padding:18px}.shots{gap:10px}figure{padding:9px}figcaption span{font-size:10px}small{display:block;margin:3px 0}.section-head{gap:10px}}
    </style><main><header><div class="logos"><img src="assets/flower_red.png" alt="华为标志"><img src="assets/o_mark.png" alt="HarmonyOS 标志"><span class="brand">ARKTS 状态管理 · 第15组</span></div><h1>从 V1 到 V2<br>解决<em>嵌套对象不刷新</em>的问题</h1><p>同一组商品、同一种深层修改：三个版本分别演示，再放到同一屏对比。</p><div class="actions"><a href="NestedStateDemo-emulator.hap" download>下载模拟器安装包</a><a href="../README.md">项目说明与运行方法</a></div></header>
    <div class="card"><div class="table-wrap"><table><tr><th>版本</th><th>商品卡片 · 修改一次后</th><th>实际数据</th><th>关键机制</th></tr><tr><td style="color:var(--red);font-weight:700">V1 · @State</td><td style="color:var(--red);font-weight:700">¥299 / 库存 20（没刷新）</td><td>¥269 / 库存 19</td><td>普通对象深层变化未被观察</td></tr><tr><td>V1 · 修复</td><td>¥269 / 库存 19</td><td>¥269 / 库存 19</td><td>两层 @Observed + @ObjectLink</td></tr><tr><td>V2 · @Trace</td><td>¥269 / 库存 19</td><td>¥269 / 库存 19</td><td>属性依赖与深层观察</td></tr></table></div><p class="hint">每次价格减 30 元、库存减 1；音箱始终保持 ¥199 / 库存 35。</p></div>
    <nav><a href="#v0">01 / V1 问题</a><a href="#v1">02 / V1 修复</a><a href="#v2">03 / V2 进阶</a><a href="#v3">04 / 同屏对比</a></nav>'''
    html += '\n'.join(sections)
    html += '''<section><h2>演示说明</h2><ul><li>八张图片均为 APP 的原始设备截图，点击可查看原图。</li><li>视频连续采集模拟器画面，保留实际采样时序；FFmpeg 编码为 25fps 的 MP4，带字幕、无配音。实际采样帧率记录在验证文件中。</li><li>独立代码可以分别复制到空白项目的 pages/Index.ets；完整 APP 的共用外观和读数逻辑位于工程源码中。</li><li>现有 CodeLinter 检查通过；Hvigor 构建通过；三版均通过连续修改五次、对照商品不变、五次上限和重置验证；同屏页验证了 ① 卡片不变、② ③ 卡片随数据变化。</li></ul><div class="note">安装包已在 HarmonyOS 手机模拟器安装运行。工程最低配置为 6.1.1（API 24）。真机安装需要配置匹配目标设备的开发签名并重新构建。</div><h3>刷新粒度与选型</h3><p>本演示验证深层修改的可观察行为，未进行性能基准测试。V1 也支持增量更新和 @Track；V2 的 @Trace 按属性建立依赖。新项目优先评估 V2，已有 V1 项目可按需求逐步迁移。同一个 struct 不能同时使用 @Component 和 @ComponentV2；跨组件互操作应遵循对应 API 版本的混用指导。</p><p class="hint">参考：<a href="https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-state">@State</a> · <a href="https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-new-observedv2-and-trace">@ObservedV2 / @Trace</a> · <a href="https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-update-difference">更新机制差异</a></p><p><a href="verification/runtime-checks.json">运行验证记录</a> · <a href="verification/code-linter.json">CodeLinter 结果</a> · <a href="verification/media-info.json">视频元数据</a></p></section><footer>基于《任务B.docx》《状态管理V2问题解答与V1对比.docx》实现。所有代码改动保留在工作区。</footer></main></html>'''
    (OUT / '交付说明.html').write_text(html, encoding='utf-8')

    class Links(HTMLParser):
        def handle_starttag(self, tag, attrs):
            for key, value in attrs:
                if key in ['href', 'src'] and not value.startswith(('https:', '#')):
                    assert (OUT / value).exists(), value

    Links().feed(html)
    hashes = []
    for path in sorted(OUT.rglob('*')):
        if path.is_file() and path.suffix != '.zip' and path.name != 'SHA256SUMS.txt':
            hashes.append(f'{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(OUT).as_posix()}')
    (OUT / 'SHA256SUMS.txt').write_text('\n'.join(hashes) + '\n', encoding='utf-8')
    archive = OUT / 'NestedStateDemo-delivery.zip'
    excluded = {'.git', '.hvigor', '.idea', 'oh_modules', 'node_modules', 'build', '__pycache__', 'deliverables'}
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as z:
        for path in ROOT.rglob('*'):
            rel = path.relative_to(ROOT)
            if path.is_file() and not any(part in excluded for part in rel.parts) and path.name != 'local.properties':
                z.write(path, rel.as_posix())
        for path in OUT.rglob('*'):
            if path.is_file() and path.suffix != '.zip':
                z.write(path, path.relative_to(ROOT).as_posix())
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
    print(f'Packaged {archive.name}: {archive.stat().st_size:,} bytes')


if __name__ == '__main__':
    main()
