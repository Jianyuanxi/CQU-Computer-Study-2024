import json, socket, struct, sys, time
HOST = sys.argv[1]

class C:
    def __init__(self, name):
        self.s = socket.create_connection((HOST, 9527), 8)
        self.s.settimeout(8)
        self.send(type="HELLO", name=name, version=1)
        self.wait("WELCOME")
    def send(self, **m):
        b = json.dumps(m).encode()
        self.s.sendall(struct.pack(">I", len(b)) + b)
    def rd(self, n):
        b = b""
        while len(b) < n:
            c = self.s.recv(n - len(b))
            if not c:
                raise SystemExit("对端关闭")
            b += c
        return b
    def wait(self, t, cond=lambda m: True):
        while True:
            m = json.loads(self.rd(struct.unpack(">I", self.rd(4))[0]))
            if m["type"] == t and cond(m):
                return m

a, b = C("验收甲"), C("验收乙")
rtts = []
for _ in range(5):
    t0 = time.time()
    a.send(type="PING", t=0)
    a.wait("PONG")
    rtts.append((time.time() - t0) * 1000)
print("往返延迟 ms：", " ".join(f"{x:.0f}" for x in rtts))
a.send(type="SHARE_START", title="公网验收")
bid = b.wait("BOARD_STARTED")["board"]["id"]
print("乙收到共享", bid)
b.send(type="DRAW", boardId=bid, op={"kind": "line", "x1": 1, "y1": 1, "x2": 50, "y2": 50, "color": 0, "width": 3})
op = a.wait("OP")["op"]
print("甲收到乙的笔画 seq", op["seq"], "author", op["author"])
b.send(type="LIVE", boardId=bid, x=100, y=80, stroke={"kind": "pen", "pts": [90, 70, 100, 80], "color": 0xFF0000, "width": 3})
lv = a.wait("LIVE")
print("甲收到乙的实时笔迹 from", lv["from"], "pts", lv["stroke"]["pts"])
b.send(type="REMOVE", boardId=bid, seqs=[op["seq"]])
own = b.wait("REMOVED")["seqs"]
a.send(type="DRAW", boardId=bid, op={"kind": "line", "x1": 5, "y1": 5, "x2": 60, "y2": 60, "color": 0, "width": 3})
sa = b.wait("OP", lambda m: m["op"]["author"] == "验收甲")["op"]["seq"]
b.send(type="REMOVE", boardId=bid, seqs=[sa])
print("乙删自己的笔画 ->", own, "；乙删主持人甲的 ->", b.wait("ERROR")["code"])
b.send(type="RENAME", name="验收乙2")
print("乙改名 ->", a.wait("RENAMED")["to"])
b.send(type="LEAVE", boardId=bid)
time.sleep(0.3)
b.send(type="DRAW", boardId=bid, op={"kind": "line", "x1": 1, "y1": 1, "x2": 9, "y2": 9, "color": 0, "width": 3})
print("乙退出后画 ->", b.wait("ERROR")["code"])
b.send(type="JOIN")
print("乙重新加入，补齐历史笔数", len(b.wait("BOARD_STARTED")["board"]["ops"]))
b.send(type="SHARE_STOP", boardId=bid)
print("普通成员乙取消共享 -> 甲收到关闭，by", a.wait("BOARD_STOPPED")["by"])
a.send(type="DRAW", boardId=bid, op={"kind": "line", "x1": 1, "y1": 1, "x2": 9, "y2": 9, "color": 0, "width": 3})
print("取消后再画：", a.wait("ERROR")["code"])
b.s.close()  # 乙直接断开
u = a.wait("USERS", lambda m: all(x["name"] != "验收乙2" for x in m["users"]))  # 服务器上可能还有别的真实用户
print("乙断开后甲的在线列表：", [x["name"] for x in u["users"]])
a.send(type="BYE")
print("全部通过")
