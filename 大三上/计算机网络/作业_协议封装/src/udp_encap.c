/* udp_encap.c —— 【A】UDP 封装 */
#include "proto.h"

#include <string.h>

size_t udp_encap(const udp_header_t *ports,
                 const uint8_t src_ip[4], const uint8_t dst_ip[4],
                 const uint8_t *payload, size_t payload_len,
                 uint8_t *out, size_t out_cap)
{
    size_t total = UDP_HDR_LEN + payload_len;
    uint16_t sum;

    if (payload_len > UDP_MAX_PAYLOAD || total > out_cap)
        return 0;

    put_u16(out, ports->src_port);
    put_u16(out + 2, ports->dst_port);
    put_u16(out + 4, (uint16_t)total);   /* 长度 = 首部 8 + 数据 */
    put_u16(out + 6, 0);                 /* 校验和先清 0 再计算 */
    memcpy(out + UDP_HDR_LEN, payload, payload_len);

    sum = udp_checksum(src_ip, dst_ip, out, total);
    put_u16(out + 6, sum ? sum : 0xFFFF); /* 0 表示“未计算”，算出 0 时改填 0xFFFF */
    return total;
}
