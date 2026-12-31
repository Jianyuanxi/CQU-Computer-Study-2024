/* udp_decap.c —— 【B 负责】UDP 解封装
 *
 * 要做的事：
 *   1. len < 8 返回 DECAP_MALFORMED（打印原因）。
 *   2. 按网络字节序读出 源端口、目的端口、长度、校验和，填进 *h。
 *   3. 长度字段 < 8 或 > len 返回 DECAP_MALFORMED。
 *   4. 校验和：字段为 0 → 显示“0x0000（未计算）”，视为正确；
 *      否则 udp_checksum(src_ip, dst_ip, seg, h->length) 结果为 0 才正确，
 *      不对时显示“错误，应为 0x....”（应为值 = 把字段清 0 后重新算出的值）。
 *   5. 端口号后面附常见服务名：53 DNS、67/68 DHCP、69 TFTP、123 NTP、161 SNMP、
 *      514 Syslog、8080 HTTP-Alt 等，其余显示“动态/私有端口”(>=49152) 或“注册端口”。
 *   6. 打印应用层数据：长度、十六进制转储（out_hexdump），若全部可打印再显示文本。
 *   7. *payload 指向 seg+8，*payload_len = h->length - 8。
 *
 * 输出样例（字段偏移是在整帧里的偏移，= base_off + 字段在 UDP 内的偏移）：
 *   ▼ User Datagram Protocol, Src Port: 50000, Dst Port: 8080
 *       源端口: 50000（动态/私有端口）   [偏移 34, 2 字节]
 *       目的端口: 8080（HTTP-Alt）   [偏移 36, 2 字节]
 *       长度: 32（首部 8 + 数据 24）   [偏移 38, 2 字节]
 *       校验和: 0x1b2f [正确]   [偏移 40, 2 字节]
 *           伪首部: 192.168.1.100 -> 192.168.1.1, 协议 17, UDP 长度 32
 *   ▼ Data (24 字节)
 *   0000  48 65 6c ...
 *       文本: "Hello, Computer Network!"
 */
#include "proto.h"

#include <stdlib.h>
#include <string.h>

static const char *port_name(uint16_t port)
{
    switch (port) {
    case 53: return "DNS";
    case 67: case 68: return "DHCP";
    case 69: return "TFTP";
    case 123: return "NTP";
    case 161: return "SNMP";
    case 514: return "Syslog";
    case 8080: return "HTTP-Alt";
    default: return port >= 49152 ? "动态/私有端口" : "注册端口";
    }
}

static int all_printable(const uint8_t *data, size_t len)
{
    size_t i;
    for (i = 0; i < len; i++)
        if (data[i] < 0x20 || data[i] >= 0x7F)
            return 0;
    return 1;
}

int udp_decap(const uint8_t *seg, size_t len, size_t base_off,
              const uint8_t src_ip[4], const uint8_t dst_ip[4],
              udp_header_t *h, const uint8_t **payload, size_t *payload_len)
{
    int result = DECAP_OK;
    size_t data_len;

    if (!seg || !src_ip || !dst_ip || !h || !payload || !payload_len) {
        out_printf("UDP 解析失败：参数无效\n");
        return DECAP_MALFORMED;
    }
    if (len < UDP_HDR_LEN) {
        out_printf("UDP 解析失败：长度 %u 字节，小于 UDP 首部的 8 字节\n", (unsigned)len);
        return DECAP_MALFORMED;
    }

    h->src_port = get_u16(seg);
    h->dst_port = get_u16(seg + 2);
    h->length = get_u16(seg + 4);
    h->checksum = get_u16(seg + 6);
    if (h->length < UDP_HDR_LEN || h->length > len) {
        out_printf("UDP 解析失败：长度字段为 %u，有效范围是 8 到 %u\n",
                   h->length, (unsigned)len);
        return DECAP_MALFORMED;
    }

    data_len = h->length - UDP_HDR_LEN;
    *payload = seg + UDP_HDR_LEN;
    *payload_len = data_len;
    out_layer("User Datagram Protocol, Src Port: %u, Dst Port: %u",
              h->src_port, h->dst_port);
    out_field(base_off, 2, "源端口", "%u（%s）", h->src_port, port_name(h->src_port));
    out_field(base_off + 2, 2, "目的端口", "%u（%s）", h->dst_port, port_name(h->dst_port));
    out_field(base_off + 4, 2, "长度", "%u（首部 8 + 数据 %u）",
              h->length, (unsigned)data_len);

    if (h->checksum == 0) {
        out_field(base_off + 6, 2, "校验和", "0x0000（未计算）");
    } else if (udp_checksum(src_ip, dst_ip, seg, h->length) == 0) {
        out_field(base_off + 6, 2, "校验和", "0x%04x [正确]", h->checksum);
    } else if (h->checksum == udp_pseudo_sum(src_ip, dst_ip, h->length)) {
        /* 本机发出的包在网卡填写校验和之前被抓到，字段里只有伪首部的部分和 */
        out_field(base_off + 6, 2, "校验和", "0x%04x [部分校验和（网卡 UDP 校验和卸载），未验证]",
                  h->checksum);
        out_note("字段等于伪首部的部分和，真正的校验和由网卡发送时填写，不是传输出错");
    } else {
        uint16_t expected = 0;
        uint8_t *copy = (uint8_t *)malloc(h->length);
        if (copy) {
            memcpy(copy, seg, h->length);
            put_u16(copy + 6, 0);
            expected = udp_checksum(src_ip, dst_ip, copy, h->length);
            if (expected == 0) expected = 0xFFFF;
            free(copy);
        }
        out_field(base_off + 6, 2, "校验和", "0x%04x [错误，应为 0x%04x]",
                  h->checksum, expected);
        result = DECAP_BAD_CHECKSUM;
    }
    out_note("伪首部: %s -> %s, 协议 17, UDP 长度 %u",
             fmt_ip(src_ip), fmt_ip(dst_ip), h->length);

    out_layer("Data (%u 字节)", (unsigned)data_len);
    out_hexdump(*payload, data_len);
    if (data_len != 0 && all_printable(*payload, data_len))
        out_field(0, 0, "文本", "\"%.*s\"", (int)data_len, (const char *)*payload);
    return result;
}
