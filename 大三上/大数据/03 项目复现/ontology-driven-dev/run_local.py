"""Local-only launcher for the upstream complete application example."""
import json
import os
from pathlib import Path
import secrets
import sys

ROOT = Path(__file__).resolve().parent
BACKEND = ROOT / "code-app-example" / "backend"
RUNTIME = ROOT / ".local"
RUNTIME.mkdir(exist_ok=True)
secret_file = RUNTIME / "secrets.json"
if not secret_file.exists():
    secret_file.write_text(json.dumps({"app": secrets.token_hex(32), "jwt": secrets.token_hex(32)}), encoding="utf-8")
local_secrets = json.loads(secret_file.read_text(encoding="utf-8"))
sys.path.insert(0, str(BACKEND))
os.chdir(BACKEND)
from config import settings

cfg = settings.load_config()
cfg["app"]["secret_key"] = local_secrets["app"]
cfg["auth"]["jwt_secret"] = local_secrets["jwt"]
from app import app

if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5051, debug=False, use_reloader=False, threaded=True)
