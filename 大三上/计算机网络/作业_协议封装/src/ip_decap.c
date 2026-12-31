/* ip_decap.c —— 【A】IPv4 解封装：逐字段解析并说明含义 */
#include "proto.h"

#include <stdio.h>
#include <string.h>

/* 把 16 位值中 [hi, lo] 位段画成 Wireshark 那样的点位图，如 ".1.. .... .... ...." */
static const char *bits16(uint16_t v, int hi, int lo)
{
    static char s[2][24];
    static int k = 0;
    char *b = s[k ^= 1];
    int i, n = 0;
    for (i = 15; i >= 0; i--) {
        b[n++] = (i <= hi && i >= lo) ? (char)('0' + ((v >> i) & 1)) : '.';
        if (i % 4 == 0 && i) b[n++] = ' ';
    }
    b[n] = '\0';
    return b;
}

static const char *bits8(uint8_t v, int hi, int lo)
{
    static char s[2][12];
    static int k = 0;
    char *b = s[k ^= 1];
    int i, n = 0;
    for (i = 7; i >= 0; i--) {
        b[n++] = (i <= hi && i >= lo) ? (char)('0' + ((v >> i) & 1)) : '.';
        if (i == 4) b[n++] = ' ';
    }
    b[n] = '\0';
    return b;
}

static const char *proto_name(uint8_t p)
{
    switch (p) {
    case IP_PROTO_ICMP: return "ICMP";
    case 2:             return "IGMP";
    case IP_PROTO_TCP:  return "TCP";
    case IP_PROTO_UDP:  return "UDP";
    case 89:            return "OSPF";
    default:            return "未知";
    }
}

static const char *addr_kind(const uint8_t a[4])
{
    if (a[0] == 255 && a[1] == 255 && a[2] == 255 && a[3] == 255) return "受限广播地址";
    if (a[0] == 127)                                   return "环回地址";
    if (a[0] >= 224 && a[0] <= 239)                    return "D 类组播地址";
    if (a[0] >= 240)                                   return "E 类保留地址";
    if (a[0] == 10)                                    return "A 类私有地址";
    if (a[0] == 172 && (a[1] & 0xF0) == 16)            return "B 类私有地址";
    if (a[0] == 192 && a[1] == 168)                    return "C 类私有地址";
    if (a[0] == 169 && a[1] == 254)                    return "链路本地地址";
    if (a[0] < 128)                                    return "A 类公网地址";
    if (a[0] < 192)                                    return "B 类公网地址";
    return "C 类公网地址";
}

int ip_decap(const uint8_t *pkt, size_t len, size_t base_off,
             ip_header_t *h, const uint8_t **payload, size_t *payload_len)
{
    size_t hlen;
    uint16_t ff, calc;
    int bad = 0;

    if (len < IP_HDR_LEN) {
        out_layer("Internet Protocol Version 4 [错误：只有 %u 字节，不足最小首部 20 字节]", (unsigned)len);
        return DECAP_MALFORMED;
    }

    h->version     = pkt[0] >> 4;
    h->ihl         = pkt[0] & 0x0F;
    h->tos         = pkt[1];
    h->total_len   = get_u16(pkt + 2);
    h->id          = get_u16(pkt + 4);
    ff             = get_u16(pkt + 6);
    h->flags       = (uint8_t)(ff >> 13);
    h->frag_offset = ff & 0x1FFF;
    h->ttl         = pkt[8];
    h->protocol    = pkt[9];
    h->checksum    = get_u16(pkt + 10);
    memcpy(h->src, pkt + 12, 4);
    memcpy(h->dst, pkt + 16, 4);
    hlen = h->ihl * 4u;

    out_layer("Internet Protocol Version 4, Src: %s, Dst: %s", fmt_ip(h->src), fmt_ip(h->dst));

    out_field(base_off, 1, "版本与首部长度", "0x%02x", pkt[0]);
    out_note("%s = 版本: %u%s", bits8(pkt[0], 7, 4), h->version, h->version == 4 ? "（IPv4）" : "（不是 IPv4）");
    out_note("%s = 首部长度: %u 字节（%u × 4）%s", bits8(pkt[0], 3, 0), (unsigned)hlen, h->ihl,
             h->ihl > 5 ? "，含选项" : "，无选项");
    if (h->version != 4 || h->ihl < 5 || hlen > len) {
        out_printf("    [错误：版本或首部长度非法，停止解析]\n");
        return DECAP_MALFORMED;
    }

    out_field(base_off + 1, 1, "区分服务 TOS", "0x%02x", h->tos);
    out_note("%s = DSCP: %u%s", bits8(h->tos, 7, 2), h->tos >> 2, (h->tos >> 2) ? "" : "（默认，尽力而为）");
    out_note("%s = ECN: %u%s", bits8(h->tos, 1, 0), h->tos & 3, (h->tos & 3) ? "" : "（不支持 ECN）");

    out_field(base_off + 2, 2, "总长度", "%u 字节（首部 %u + 数据 %u）", h->total_len,
              (unsigned)hlen, h->total_len >= hlen ? (unsigned)(h->total_len - hlen) : 0u);
    if (h->total_len < hlen || h->total_len > len) {
        out_printf("    [错误：总长度与实际收到的 %u 字节不符，停止解析]\n", (unsigned)len);
        return DECAP_MALFORMED;
    }

    out_field(base_off + 4, 2, "标识", "0x%04x（%u）", h->id, h->id);

    out_field(base_off + 6, 2, "标志与片偏移", "0x%04x", ff);
    out_note("%s = 保留位: %u", bits16(ff, 15, 15), (ff >> 15) & 1);
    out_note("%s = DF: %u（%s）", bits16(ff, 14, 14), (ff >> 14) & 1,
             (ff >> 14) & 1 ? "不允许分片" : "允许分片");
    out_note("%s = MF: %u（%s）", bits16(ff, 13, 13), (ff >> 13) & 1,
             (ff >> 13) & 1 ? "后面还有分片" : "最后一片");
    out_note("%s = 片偏移: %u（%u 字节）", bits16(ff, 12, 0), h->frag_offset, h->frag_offset * 8u);
    if ((h->flags & IP_FLAG_MF) || h->frag_offset)
        out_note("[这是一个 IP 分片，数据在原数据报中的位置: %u～%u 字节]",
                 h->frag_offset * 8u, h->frag_offset * 8u + (unsigned)(h->total_len - hlen) - 1);

    out_field(base_off + 8, 1, "生存时间 TTL", "%u（每经过一个路由器减 1，减到 0 丢弃）", h->ttl);
    out_field(base_off + 9, 1, "协议", "%u（%s）", h->protocol, proto_name(h->protocol));

    calc = inet_checksum(pkt, hlen);
    if (calc == 0) {
        out_field(base_off + 10, 2, "首部校验和", "0x%04x [正确]", h->checksum);
    } else {
        /* 应为值：把校验和字段当 0 重新计算 */
        uint8_t tmp[60];
        memcpy(tmp, pkt, hlen);
        tmp[10] = tmp[11] = 0;
        out_field(base_off + 10, 2, "首部校验和", "0x%04x [错误，应为 0x%04x]",
                  h->checksum, inet_checksum(tmp, hlen));
        if (h->checksum == 0)
            out_note("[字段为 0：多半是本机发出的包在网卡计算校验和之前被抓到（校验和卸载），不是传输出错]");
        bad = 1;
    }
    out_note("只覆盖首部 %u 字节，反码求和结果为 0 即正确", (unsigned)hlen);

    out_field(base_off + 12, 4, "源地址", "%s（%s）", fmt_ip(h->src), addr_kind(h->src));
    out_field(base_off + 16, 4, "目的地址", "%s（%s）", fmt_ip(h->dst), addr_kind(h->dst));
    if (hlen > IP_HDR_LEN)
        out_field(base_off + 20, hlen - IP_HDR_LEN, "选项", "%u 字节（未逐项解析）",
                  (unsigned)(hlen - IP_HDR_LEN));

    *payload = pkt + hlen;
    *payload_len = h->total_len - hlen;

    if (len > h->total_len) {
        size_t pad = len - h->total_len, i;
        int zero = 1;
        for (i = h->total_len; i < len; i++) if (pkt[i]) zero = 0;
        out_layer("以太网填充 Padding: %u 字节%s   [偏移 %u]", (unsigned)pad,
                  zero ? "（全 0，帧数据不足 46 字节时补齐）" : "（含非 0 字节）",
                  (unsigned)(base_off + h->total_len));
    }
    return bad ? DECAP_BAD_CHECKSUM : DECAP_OK;
}
