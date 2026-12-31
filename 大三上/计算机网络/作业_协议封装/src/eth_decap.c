/* eth_decap.c —— 【B 负责】以太网 II 帧解封装
 *
 * 要做的事：
 *   1. 最短长度：has_fcs ? 14+4 : 14，不够返回 DECAP_MALFORMED。
 *      帧总长 < 64（带 FCS）或 < 60（不带 FCS）时打印“警告：短于最小帧长”，但继续解析。
 *   2. 读出 目的 MAC、源 MAC、类型，填进 *h。
 *   3. MAC 地址附说明：
 *        全 ff → 广播地址；首字节最低位 1 → 组播地址；否则单播地址；
 *        首字节次低位 1 → 本地管理地址（LG 位），否则全球唯一地址。
 *      用 out_note 打印这两位，例如
 *        .... ...0 = IG 位: 单播
 *        .... ..0. = LG 位: 全球唯一地址（厂商分配）
 *   4. 类型：0x0800 IPv4、0x0806 ARP、0x86DD IPv6，其余“未知”；
 *      值 <= 1500 时说明“这是 802.3 长度字段，不是以太网 II”。
 *   5. has_fcs=1 时：帧尾 4 字节按低字节在前读出（p[0] | p[1]<<8 | ...），
 *      与 crc32_ieee(frame, len-4) 比较，打印 [正确] 或 [错误，应为 0x........]，
 *      错误时返回 DECAP_BAD_CHECKSUM（其余字段照常输出）。
 *   6. *payload = frame+14，*payload_len = len - 14 - (has_fcs ? 4 : 0)。
 *      填充字节由 IP 层根据总长度判断，这里不处理。
 *
 * 输出样例：
 *   ▼ Ethernet II, Src: 00:1a:2b:3c:4d:5e, Dst: 3c:22:fb:12:34:56
 *       目的 MAC 地址: 3c:22:fb:12:34:56（单播）   [偏移 0, 6 字节]
 *           .... ...0 = IG 位: 单播
 *           .... ..0. = LG 位: 全球唯一地址（厂商分配）
 *       源 MAC 地址: 00:1a:2b:3c:4d:5e（单播）   [偏移 6, 6 字节]
 *       ...
 *       类型: 0x0800 (IPv4)   [偏移 12, 2 字节]
 *       帧校验序列 FCS: 0x12345678 [正确]   [偏移 66, 4 字节]
 */
#include "proto.h"

#include <string.h>

static int is_broadcast(const uint8_t mac[ETH_ALEN])
{
    size_t i;
    for (i = 0; i < ETH_ALEN; i++)
        if (mac[i] != 0xFF)
            return 0;
    return 1;
}

static const char *mac_kind(const uint8_t mac[ETH_ALEN])
{
    if (is_broadcast(mac)) return "广播";
    if (mac[0] & 0x01u) return "组播";
    return "单播";
}

static void print_mac_bits(const uint8_t mac[ETH_ALEN])
{
    out_note(".... ...%u = IG 位: %s", (unsigned)(mac[0] & 1u),
             is_broadcast(mac) ? "广播" : ((mac[0] & 1u) ? "组播" : "单播"));
    out_note(".... ..%u. = LG 位: %s", (unsigned)((mac[0] >> 1) & 1u),
             (mac[0] & 2u) ? "本地管理地址" : "全球唯一地址（厂商分配）");
}

int eth_decap(const uint8_t *frame, size_t len, int has_fcs,
              eth_header_t *h, const uint8_t **payload, size_t *payload_len)
{
    size_t min_len = ETH_HDR_LEN + (has_fcs ? ETH_FCS_LEN : 0u);
    const char *type_name;
    int result = DECAP_OK;

    if (!frame || !h || !payload || !payload_len) {
        out_printf("以太网帧解析失败：参数无效\n");
        return DECAP_MALFORMED;
    }
    if (len < min_len) {
        out_printf("以太网帧解析失败：长度 %u 字节，小于最短首部%s长度 %u 字节\n",
                   (unsigned)len, has_fcs ? "及 FCS " : " ", (unsigned)min_len);
        return DECAP_MALFORMED;
    }

    memcpy(h->dst, frame, ETH_ALEN);
    memcpy(h->src, frame + ETH_ALEN, ETH_ALEN);
    h->type = get_u16(frame + 12);
    *payload = frame + ETH_HDR_LEN;
    *payload_len = len - ETH_HDR_LEN - (has_fcs ? ETH_FCS_LEN : 0u);

    out_layer("Ethernet II, Src: %s, Dst: %s", fmt_mac(h->src), fmt_mac(h->dst));
    if (len < (has_fcs ? 64u : 60u))
    {
        out_note("警告：短于最小帧长（当前 %u 字节）", (unsigned)len);
        if (!has_fcs)
            out_note("本机发出的帧在网卡补齐之前就被抓到，所以没有填充");
    }
    out_field(0, ETH_ALEN, "目的 MAC 地址", "%s（%s）", fmt_mac(h->dst), mac_kind(h->dst));
    print_mac_bits(h->dst);
    out_field(6, ETH_ALEN, "源 MAC 地址", "%s（%s）", fmt_mac(h->src), mac_kind(h->src));
    print_mac_bits(h->src);

    if (h->type == ETHERTYPE_IPV4) type_name = "IPv4";
    else if (h->type == ETHERTYPE_ARP) type_name = "ARP";
    else if (h->type == ETHERTYPE_IPV6) type_name = "IPv6";
    else type_name = "未知";
    out_field(12, 2, "类型", "0x%04x (%s)", h->type, type_name);
    if (h->type <= 1500)
        out_note("这是 802.3 长度字段，不是以太网 II");

    if (has_fcs) {
        const uint8_t *p = frame + len - ETH_FCS_LEN;
        uint32_t actual = (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
                          ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
        uint32_t expected = crc32_ieee(frame, len - ETH_FCS_LEN);
        if (actual == expected)
            out_field(len - ETH_FCS_LEN, ETH_FCS_LEN, "帧校验序列 FCS",
                      "0x%08x [正确]", (unsigned)actual);
        else {
            out_field(len - ETH_FCS_LEN, ETH_FCS_LEN, "帧校验序列 FCS",
                      "0x%08x [错误，应为 0x%08x]", (unsigned)actual, (unsigned)expected);
            result = DECAP_BAD_CHECKSUM;
        }
    }
    return result;
}
