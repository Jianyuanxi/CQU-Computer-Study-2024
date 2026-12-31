"""用示例课表图测试两个视觉模型接口（Key 从项目里的文本文件读取，不打印）。"""
import base64, json, sys, time, urllib.request

keys = open(sys.argv[1], encoding="utf-8-sig").read().split()
img = base64.b64encode(open(sys.argv[2], "rb").read()).decode()
PROMPT = ("识别这张大学课表图片，只输出 JSON 数组，不要任何解释。每个元素字段："
          "name(课程名), teacher(教师), location(教室), weekday(1-7,周一为1), "
          "startSection(开始节), endSection(结束节), startWeek(起始周), endWeek(结束周)。"
          "同一门课在不同星期上课要拆成多条。")
EPS = [
    ("zhipu", "https://open.bigmodel.cn/api/paas/v4/chat/completions", keys[0], sys.argv[3] if len(sys.argv) > 3 else "glm-4v-flash"),
    ("modelscope", "https://api-inference.modelscope.cn/v1/chat/completions", keys[1], sys.argv[4] if len(sys.argv) > 4 else "Qwen/Qwen3.5-35B-A3B"),
]
for name, url, key, model in EPS:
    body = {"model": model, "temperature": 0.1, "messages": [{"role": "user", "content": [
        {"type": "image_url", "image_url": {"url": "data:image/png;base64," + img}},
        {"type": "text", "text": PROMPT}]}]}
    if name == "modelscope":
        body["enable_thinking"] = False
    req = urllib.request.Request(url, json.dumps(body).encode(), {"Content-Type": "application/json", "Authorization": "Bearer " + key})
    t = time.time()
    try:
        r = json.loads(urllib.request.urlopen(req, timeout=180).read())
        txt = r["choices"][0]["message"]["content"]
        print(f"== {name} {model} {time.time()-t:.1f}s")
        print(txt[:3000])
    except urllib.error.HTTPError as e:
        print(f"== {name} {model} HTTP {e.code}: {e.read().decode()[:500]}")
    except Exception as e:
        print(f"== {name} {model} ERR {e}")
