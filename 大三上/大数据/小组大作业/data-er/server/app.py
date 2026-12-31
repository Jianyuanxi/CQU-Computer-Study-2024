import asyncio
import os
import threading

from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from . import baseline, config, db, evalres
from .core import System

app = FastAPI(title="数据急诊室")
sysm = System()
WEB = os.path.join(config.ROOT, "web")


@app.middleware("http")
async def local_only(req: Request, call_next):
    # 只接受本机页面发来的写操作，防止别的网页借浏览器调用
    o = req.headers.get("origin")
    if req.method != "GET" and o and o.split("//")[-1].split(":")[0] not in ("127.0.0.1", "localhost"):
        return JSONResponse({"error": "forbidden"}, 403)
    r = await call_next(req)
    if not req.url.path.startswith("/api"):
        r.headers["Cache-Control"] = "no-cache"
    return r


@app.exception_handler(ValueError)
async def _ve(_, e):
    return JSONResponse({"error": str(e)}, 400)


class Inject(BaseModel):
    key: str | None = None
    custom: dict | None = None


class Text(BaseModel):
    text: str = ""
    revise: bool = False


class Hash(BaseModel):
    hash: str
    ok: bool = True


@app.get("/")
def index():
    return FileResponse(os.path.join(WEB, "index.html"))


@app.get("/api/state")
def state():
    return sysm.snapshot()


@app.get("/api/metrics")
def metrics():
    return sysm.metrics() if sysm.phase not in ("idle", "starting", "error") else {}


@app.get("/api/events")
async def events():
    loop, q = asyncio.get_running_loop(), asyncio.Queue(500)

    def put(m):
        loop.call_soon_threadsafe(lambda: q.full() or q.put_nowait(m))

    async def gen():
        sysm.subs.append(put)
        try:
            yield ": ok\n\n"
            while True:
                try:
                    yield f"data: {await asyncio.wait_for(q.get(), 15)}\n\n"
                except asyncio.TimeoutError:
                    yield ": ping\n\n"
        finally:
            sysm.subs.remove(put)
    return StreamingResponse(gen(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})


class LlmCfg(BaseModel):
    key: str = ""
    base: str
    model: str
    price_hit: float = Field(0.02, ge=0, le=1e6)
    price_in: float = Field(1.0, ge=0, le=1e6)
    price_out: float = Field(4.0, ge=0, le=1e6)


@app.get("/api/llm")
def llm_get():
    """只告诉页面有没有 key，不返回 key 本身。"""
    return dict(has_key=bool(config.LLM_KEY), base=config.LLM_BASE, model=config.LLM_MODEL, price_hit=config.PRICE_HIT, price_in=config.PRICE_IN, price_out=config.PRICE_OUT)


@app.post("/api/llm")
def llm_set(b: LlmCfg):
    inc, llm = sysm.inc, sysm.agent.llm
    if llm.fake:
        raise ValueError("现在是脚本模式，不能改大模型")
    if inc and (inc["status"] in ("open", "diagnosing", "verifying") or inc.get("_busy")):
        raise ValueError("Agent 正在工作，等它停下再改")
    key, base, model = b.key.strip(), b.base.strip().rstrip("/"), b.model.strip()
    if not base.startswith(("https://", "http://")) or not model:
        raise ValueError("接口地址要以 http 开头，模型名不能空")
    if not key:
        # 换了地址就必须重填 key，免得旧 key 被发到新地址
        if not config.LLM_KEY or base != config.LLM_BASE.rstrip("/"):
            raise ValueError("请填 API key" if not config.LLM_KEY else "换了接口地址，要重新填 API key")
        key = config.LLM_KEY
    if not key.isascii() or any(c.isspace() for c in key):
        raise ValueError("API key 里有空格或中文，检查是不是复制错了")
    llm.test(key, base, model)
    config.save_llm(key, base, model, b.price_in, b.price_out, b.price_hit)
    llm.connect()
    return {"ok": 1}


@app.post("/api/start")
def start():
    sysm.start()
    return {"ok": 1}


@app.post("/api/stop")
def stop():
    sysm.stop()
    return {"ok": 1}


@app.post("/api/inject")
def inject(b: Inject):
    sysm.inject(b.key, b.custom)
    return {"ok": 1}


@app.post("/api/clear")
def clear():
    sysm.clear_fault()
    return {"ok": 1}


@app.post("/api/approve")
def approve(b: Hash):
    sysm.approve(b.hash)
    return {"ok": 1}


@app.post("/api/reject")
def reject(b: Text):
    sysm.reject(b.text, b.revise)
    return {"ok": 1}


@app.post("/api/approve_data")
def approve_data(b: Hash):
    sysm.approve_data(b.hash, b.ok)
    return {"ok": 1}


@app.post("/api/retry")
def retry():
    sysm.retry()
    return {"ok": 1}


@app.post("/api/force")
def force():
    """演示用：跳过验证直接上线 —— 一定会被程序拒绝。"""
    sysm.audit("程序", "拒绝跳过验证", "有人要求不验证直接上线")
    raise ValueError("程序拒绝：没有通过影子验证的方案不能上线。这条规则写在程序里，大模型和页面都绕不过去。")


@app.post("/api/chat")
def chat(b: Text):
    inc = sysm.inc
    if not inc or inc["status"] in ("open", "diagnosing", "verifying", "deploying", "rechecking"):
        raise ValueError("Agent 正在忙，或还没有事故")
    if not inc.get("_msgs"):
        raise ValueError("这次排查没有上下文，无法对话")
    if inc.get("_busy"):
        raise ValueError("上一条还在回答")
    inc["_busy"] = True
    was = inc["status"]
    inc["chat"].append(dict(role="user", text=b.text))
    sysm.push(inc)

    def run():
        try:
            ans = sysm.agent.chat(inc, b.text)
        except Exception as e:
            ans = f"出错：{e}"
        if inc["status"] in ("verifying", "diagnosing"):
            p = inc["proposal"]
            inc["status"] = "awaiting" if p and p["passed"] and inc["report"] else was
        inc["chat"].append(dict(role="agent", text=ans))
        inc["_busy"] = False
        sysm.push(inc)
    threading.Thread(target=run, daemon=True).start()
    return {"ok": 1}


@app.post("/api/ask")
def ask(b: Text):
    try:
        return sysm.agent.ask(b.text)
    except Exception as e:
        return JSONResponse({"error": str(e)}, 400)


@app.get("/api/score")
def score():
    inc = sysm.inc
    if not inc or not inc.get("t_done"):
        return {}
    t1 = inc["t_done"] - inc["t_done"] % config.BUCKET - config.BUCKET
    return sysm.rep.score(inc["fault_win"], t1)


@app.post("/api/baseline")
def baseline_run():
    """对比实验：在当前事故上跑两个对照组，只在影子表里算分，不碰线上。"""
    inc = sysm.inc
    if not inc or inc["status"] != "awaiting":
        raise ValueError("要在等待批准时运行")
    return baseline.run(sysm, inc)


@app.get("/api/eval")
def eval_result():
    return evalres.summary()


@app.get("/api/audit")
def audit():
    return db.q("SELECT ts,actor,action,detail FROM audit_log ORDER BY id DESC LIMIT 60")


app.mount("/", StaticFiles(directory=WEB), name="web")
