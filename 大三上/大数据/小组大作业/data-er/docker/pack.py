"""打队友用的离线包：python docker/pack.py <输出文件夹>。先构建四个镜像，再导出、拷源码、查密钥、压缩。"""
import os
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REL = os.path.join(ROOT, "docker", "release")
NAMES = [f"data-er-{t}:1.0" for t in ("web", "flink", "mysql", "kafka")]
SRC = ["server", "web", "tests", "sql", "flink/lib", "docker", "data/events.parquet", "data/sku_profile.csv", "data/eval.jsonl", "data/prepare.py",
       "README.md", "config.example.toml", "docker-compose.yml", "requirements.txt", "run.py", "start.ps1", ".dockerignore", ".gitignore"]


def secrets():
    """真 key 的原文只在内存里比对，不打印。"""
    import tomllib
    f = os.path.join(ROOT, "config.toml")
    k = tomllib.load(open(f, "rb")).get("llm", {}).get("api_key", "") if os.path.exists(f) else ""
    return [k.encode()] if len(k) > 8 else []


def check(folder):
    bad, keys = [], secrets()
    for d, _, fs in os.walk(folder):
        for n in fs:
            p = os.path.join(d, n)
            if n == "images.tar":
                continue
            b = open(p, "rb").read()
            if n == "config.toml" or any(k in b for k in keys) or re.search(rb"\bsk-[A-Za-z0-9]{20,}", b) or os.environ["USERNAME"].encode() in b and not n.endswith((".parquet", ".jar", ".js", ".json", ".csv", ".jsonl")):
                bad.append(p)
    return bad


def main(out):
    idx = os.environ.get("PIP_INDEX", "https://pypi.org/simple")
    for n in NAMES:
        t = n.split(":")[0].split("-")[-1]
        subprocess.run(["docker", "build", "--provenance=false", "--sbom=false", "--build-arg", f"PIP_INDEX={idx}", "-f", "docker/Dockerfile", "--target", t, "-t", n, "."], cwd=ROOT, check=True)
    # 镜像里也查一遍，只扫我们放进去的目录
    for k in secrets():
        r = subprocess.run(["docker", "run", "--rm", "-i", "--entrypoint", "sh", NAMES[0], "-c", "cat > /tmp/k; grep -rlFf /tmp/k /app /config; ls /app /config"], input=k, capture_output=True)
        assert b"/app/" not in r.stdout and b"config.toml" not in r.stdout, "镜像里有 key"
    os.makedirs(out, exist_ok=True)
    shutil.copytree(REL, out, dirs_exist_ok=True)
    ig = shutil.ignore_patterns("__pycache__", "*.pyc")
    for s in SRC:
        a, b = os.path.join(ROOT, s), os.path.join(out, "源码", s)
        if os.path.isdir(a):
            shutil.copytree(a, b, dirs_exist_ok=True, ignore=ig)
        else:
            os.makedirs(os.path.dirname(b), exist_ok=True)
            shutil.copy2(a, b)
    bad = check(out)
    assert not bad, f"含密钥或个人路径：{bad}"
    subprocess.run(["docker", "save", "--platform", "linux/amd64", "-o", os.path.join(out, "images.tar"), *NAMES], check=True)
    base = os.path.basename(out.rstrip("/\\"))
    with zipfile.ZipFile(out.rstrip("/\\") + ".zip", "w", zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for d, _, fs in os.walk(out):
            for n in fs:
                p = os.path.join(d, n)
                z.write(p, os.path.join(base, os.path.relpath(p, out)), zipfile.ZIP_STORED if n == "images.tar" else None)
    print("完成", out, round(os.path.getsize(out.rstrip("/\\") + ".zip") / 1e6), "MB")


if __name__ == "__main__":
    main(os.path.abspath(sys.argv[1]))
