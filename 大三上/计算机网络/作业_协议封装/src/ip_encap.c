/* ip_encap.c —— 【B 负责】IP 封装（IPv4，20 字节首部，无选项）
 *
 * 要做的事：
 *   1. 检查：payload_len + 20 <= 65535 且 <= out_cap，否则返回 0。
 *   2. 按下表逐字节写 20 字节首部（多字节字段用 put_u16，大端）：
 *        字节 0     : 版本 4 << 4 | 首部长度 5      → 0x45
 *        字节 1     : tmpl->tos
 *        字节 2-3   : 总长度 = 20 + payload_len
 *        字节 4-5   : tmpl->id
 *        字节 6-7   : (tmpl->flags << 13) | tmpl->frag_offset
 *        字节 8     : tmpl->ttl
 *        字节 9     : tmpl->protocol
 *        字节 10-11 : 首部校验和（先写 0，写完整个首部后 inet_checksum(out, 20) 填回）
 *        字节 12-15 : tmpl->src
 *        字节 16-19 : tmpl->dst
 *   3. 首部后面接 payload，返回 20 + payload_len。
 *   4. 不要改 tmpl（它是 const，分片时会被反复使用）。
 *
 * 检验：tests 里的 test_ip_encap 会把输出和 tests/vectors 下的标准答案逐字节比较。
 */
#include "proto.h"

#include <string.h>

size_t ip_encap(const ip_header_t *tmpl,
                const uint8_t *payload, size_t payload_len,
                uint8_t *out, size_t out_cap)
{
    size_t total_len;
    uint16_t flags_offset;

    if (!tmpl || !out || (payload_len != 0 && !payload))
        return 0;
    if (payload_len > IP_MAX_PACKET - IP_HDR_LEN)
        return 0;
    total_len = IP_HDR_LEN + payload_len;
    if (total_len > out_cap)
        return 0;

    out[0] = (uint8_t)((4u << 4) | 5u);
    out[1] = tmpl->tos;
    put_u16(out + 2, (uint16_t)total_len);
    put_u16(out + 4, tmpl->id);
    flags_offset = (uint16_t)(((uint16_t)(tmpl->flags & 0x07u) << 13) |
                              (tmpl->frag_offset & 0x1FFFu));
    put_u16(out + 6, flags_offset);
    out[8] = tmpl->ttl;
    out[9] = tmpl->protocol;
    put_u16(out + 10, 0);
    memcpy(out + 12, tmpl->src, 4);
    memcpy(out + 16, tmpl->dst, 4);
    put_u16(out + 10, inet_checksum(out, IP_HDR_LEN));

    if (payload_len != 0)
        memcpy(out + IP_HDR_LEN, payload, payload_len);
    return total_len;
}
