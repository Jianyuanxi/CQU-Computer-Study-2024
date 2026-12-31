import re
import threading

import pymysql

from . import config

_local = threading.local()
USERS = {"root": ("root", "er_root_local"), "agent": ("agent_ro", "agent_local"), "ask": ("ask_ro", "ask_local")}


def conn(user="root"):
    c = getattr(_local, user, None)
    try:
        if c:
            c.ping(reconnect=True)
            return c
    except Exception:
        pass
    u, p = USERS[user]
    c = pymysql.connect(user=u, password=p, autocommit=True, cursorclass=pymysql.cursors.DictCursor,
                        connect_timeout=5, read_timeout=30, **config.DB)
    setattr(_local, user, c)
    return c


def q(sql, args=None, user="root"):
    with conn(user).cursor() as cur:
        cur.execute(sql, args)
        return cur.fetchall()


def one(sql, args=None, user="root"):
    r = q(sql, args, user)
    return r[0] if r else None


def ex(sql, args=None):
    with conn().cursor() as cur:
        return cur.execute(sql, args)


def many(sql, rows):
    if rows:
        with conn().cursor() as cur:
            cur.executemany(sql, rows)


_FORBID = re.compile(r"\b(insert|update|delete|drop|alter|create|truncate|grant|revoke|call|load|set|into|lock|rename|sleep|benchmark)\b", re.I)


def safe_select(sql, user="agent", limit=40):
    """给 Agent 用的只读查询：语句检查 + 只读账号双保险。"""
    s = sql.strip().rstrip(";")
    if ";" in s or not re.match(r"^(select|with|show|describe|explain)\b", s, re.I):
        raise ValueError("只允许单条 SELECT 查询")
    bare = re.sub(r"'(?:[^'\\]|\\.|'')*'", "''", s)
    if _FORBID.search(bare):
        raise ValueError("查询中含有被禁止的关键字")
    with conn(user).cursor() as cur:
        try:
            cur.execute("SET SESSION MAX_EXECUTION_TIME=8000")
            cur.execute(s)
            rows = cur.fetchmany(limit + 1)
        except pymysql.err.Error as e:
            raise ValueError(f"MySQL 拒绝或出错：{e.args}")
        while cur.nextset():
            pass
    return rows[:limit], len(rows) > limit
