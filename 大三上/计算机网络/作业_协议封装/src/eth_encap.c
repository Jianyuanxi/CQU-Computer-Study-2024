/* eth_encap.c —— 【A】以太网 II 帧封装 */
#include "proto.h"

#include <string.h>

size_t eth_encap(const eth_header_t *h,
                 const uint8_t *payload, size_t payload_len,
                 int with_fcs, uint8_t *out, size_t out_cap)
{
    size_t body = payload_len < ETH_MIN_PAYLOAD ? ETH_MIN_PAYLOAD : payload_len;
    size_t len = ETH_HDR_LEN + body;
    uint32_t fcs;

    if (payload_len > ETH_MAX_PAYLOAD || len + (with_fcs ? ETH_FCS_LEN : 0) > out_cap)
        return 0;

    memcpy(out, h->dst, ETH_ALEN);
    memcpy(out + 6, h->src, ETH_ALEN);
    put_u16(out + 12, h->type);
    memcpy(out + ETH_HDR_LEN, payload, payload_len);
    /* 数据不足 46 字节补 0，保证帧长（不含前导码）至少 64 字节 */
    memset(out + ETH_HDR_LEN + payload_len, 0, body - payload_len);

    if (!with_fcs)
        return len;

    /* FCS 覆盖目的 MAC 到数据末尾（含填充），按低字节在前发送 */
    fcs = crc32_ieee(out, len);
    out[len]     = (uint8_t)fcs;
    out[len + 1] = (uint8_t)(fcs >> 8);
    out[len + 2] = (uint8_t)(fcs >> 16);
    out[len + 3] = (uint8_t)(fcs >> 24);
    return len + ETH_FCS_LEN;
}
