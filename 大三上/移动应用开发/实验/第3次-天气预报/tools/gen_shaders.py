"""把 design/sky-gl.html 里的着色器导出成 entry/src/main/cpp/sky_shaders.h，样张和应用共用同一份 GLSL。
用法：python tools/gen_shaders.py"""
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
html = (ROOT / "design" / "sky-gl.html").read_text(encoding="utf-8")


def block(sid: str) -> str:
    m = re.search(r'<script id="%s" type="x-shader">(.*?)</script>' % sid, html, re.S)
    if not m:
        raise SystemExit("找不到着色器 " + sid)
    return m.group(1).strip() + "\n"


sky = block("fsSky").replace("const int N = 44;", "const int N = 56;")   # 手机上步进数加大，云更细
# 鸿蒙模拟器上 glGenerateMipmap 不刷新高层级（出现旧帧花块），后期改用两圈多点采样模糊，不依赖 mipmap
BLUR_FN = """
vec3 blurSky(vec2 uv, float lod){
  vec3 c = texture(uSky, uv).rgb;
  if (lod < 0.05) return c;
  vec2 r = exp2(lod) * 0.8 / vec2(textureSize(uSky, 0));
  vec3 acc = c; float wsum = 1.0;
  for (int i = 0; i < 8; i++){
    float a = float(i) * 0.7854;
    vec2 d = vec2(cos(a), sin(a));
    acc += texture(uSky, uv + d * r).rgb * 0.8;
    acc += texture(uSky, uv + vec2(d.x - d.y, d.x + d.y) * 0.3536 * r).rgb;
    wsum += 1.8;
  }
  return acc / wsum;
}
"""
post = block("fsPost")
old = "textureLod(uSky, uv - nrm * 0.035, blur)"
assert old in post, "fsPost 里找不到 textureLod 调用"
post = post.replace(old, "blurSky(uv - nrm * 0.035, blur)").replace("void main(){", BLUR_FN + "\nvoid main(){", 1)
out = ["// 由 tools/gen_shaders.py 从 design/sky-gl.html 生成，不要手改", "#pragma once", ""]
for name, src in (("VS_SRC", block("vs")), ("FS_SKY_SRC", sky), ("FS_POST_SRC", post)):
    out.append('static const char *%s = R"GLSL(%s)GLSL";' % (name, src))
    out.append("")
dst = ROOT / "entry" / "src" / "main" / "cpp" / "sky_shaders.h"
dst.parent.mkdir(parents=True, exist_ok=True)
dst.write_text("\n".join(out), encoding="utf-8")
print("写入", dst)
