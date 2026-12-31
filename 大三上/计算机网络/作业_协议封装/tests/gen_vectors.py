"""用 Python 独立实现一遍封装，生成 tests/vectors.h 作为 C 代码的标准答案。

和 C 代码完全独立（用 struct + zlib），两边结果一致才说明封装正确。
运行：python tests/gen_vectors.py
"""
import struct
import zlib
from pathlib import Path

SRC_MAC = bytes.fromhex("001a2b3c4d5e")
DST_MAC = bytes.fromhex("3c22fb123456")
SRC_IP = bytes([192, 168, 1, 100])
DST_IP = bytes([192, 168, 1, 1])
SPORT, DPORT = 50000, 8080
TTL, IP_ID = 64, 0x1234


def csum(data: bytes) -> int:
    if len(data) % 2:
        data += b"\0"
    s = sum(struct.unpack(f"!{len(data) // 2}H", data))
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return ~s & 0xFFFF


def udp(payload: bytes) -> bytes:
    length = 8 + len(payload)
    hdr = struct.pack("!HHHH", SPORT, DPORT, length, 0)
    pseudo = SRC_IP + DST_IP + struct.pack("!BBH", 0, 17, length)
    c = csum(pseudo + hdr + payload) or 0xFFFF
    return struct.pack("!HHHH", SPORT, DPORT, length, c) + payload


def ip(payload: bytes, flags=0, frag_off=0) -> bytes:
    hdr = struct.pack("!BBHHHBBH4s4s", 0x45, 0, 20 + len(payload), IP_ID,
                      (flags << 13) | frag_off, TTL, 17, 0, SRC_IP, DST_IP)
    hdr = hdr[:10] + struct.pack("!H", csum(hdr)) + hdr[12:]
    return hdr + payload


def eth(payload: bytes) -> bytes:
    payload = payload + b"\0" * max(0, 46 - len(payload))
    body = DST_MAC + SRC_MAC + struct.pack("!H", 0x0800) + payload
    return body + struct.pack("<I", zlib.crc32(body))


def fragments(udp_bytes: bytes, mtu=1500):
    step = (mtu - 20) // 8 * 8
    out = []
    for off in range(0, len(udp_bytes), step):
        chunk = udp_bytes[off:off + step]
        mf = 1 if off + step < len(udp_bytes) else 0
        out.append(ip(chunk, flags=mf, frag_off=off // 8))
    return out


def c_array(name: str, data: bytes) -> str:
    rows = [", ".join(f"0x{b:02x}" for b in data[i:i + 12]) for i in range(0, len(data), 12)]
    body = ",\n    ".join(rows)
    return f"static const uint8_t {name}[{len(data)}] = {{\n    {body}\n}};\n"


def main():
    out = ["/* 由 tests/gen_vectors.py 生成，不要手改 */",
           "#ifndef VECTORS_H", "#define VECTORS_H", "#include <stdint.h>", ""]
    cases = {
        "v1": b"Hello, Computer Network!",   # 正常长度，不需填充
        "v2": b"Hi",                          # 短数据，以太网要补 16 字节
    }
    for key, payload in cases.items():
        u = udp(payload)
        i = ip(u)
        e = eth(i)
        out += [c_array(f"{key}_payload", payload), c_array(f"{key}_udp", u),
                c_array(f"{key}_ip", i), c_array(f"{key}_frame", e)]
    # v3：3000 字节数据，MTU 1500，分 3 片
    payload = bytes(i % 256 for i in range(3000))
    u = udp(payload)
    frags = fragments(u)
    out.append(c_array("v3_udp", u))
    for n, f in enumerate(frags):
        out += [c_array(f"v3_ip{n}", f), c_array(f"v3_frame{n}", eth(f))]
    out.append(f"#define V3_NFRAGS {len(frags)}")
    out += ["", "#endif", ""]
    path = Path(__file__).with_name("vectors.h")
    path.write_text("\n".join(out), encoding="utf-8")
    print(f"写入 {path}，v3 分片数 {len(frags)}，各片长度 {[len(f) for f in frags]}")


if __name__ == "__main__":
    main()
