"""启动网页：python run.py [端口] [--open]，然后打开 http://127.0.0.1:8600"""
import socket
import sys
import threading
import time
import webbrowser


def listening(port):
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(("127.0.0.1", port)) == 0


def open_when_ready(port, url):
    for _ in range(120):
        if listening(port):
            webbrowser.open(url)
            return
        time.sleep(0.5)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--open"]
    auto = "--open" in sys.argv
    port = int(args[0]) if args else 8600
    url = f"http://127.0.0.1:{port}"
    if listening(port):
        print(f"网页服务已经在运行：{url}\n要重启，先到原来那个窗口按 Ctrl+C，再重新执行。")
        if auto:
            webbrowser.open(url)
        sys.exit(0)
    print(f"网页地址：{url}  用的时候不要关这个窗口，按 Ctrl+C 停止。", flush=True)
    if auto:
        threading.Thread(target=open_when_ready, args=(port, url), daemon=True).start()
    import uvicorn
    uvicorn.run("server.app:app", host="127.0.0.1", port=port, log_level="warning")
