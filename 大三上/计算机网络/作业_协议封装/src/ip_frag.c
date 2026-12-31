/* ip_frag.c —— 【A】IP 分片与重组（加分项）
 * 重组器一次只跟踪一个数据报（按 标识+源+目的 区分）；收到别的数据报的分片时丢弃旧的重新开始。
 * 够本作业演示用，要同时重组多个数据报可改成数组 + 超时淘汰。 */
#include "proto.h"

#include <string.h>

int ip_fragment(const ip_header_t *tmpl, const uint8_t *payload, size_t payload_len,
                size_t mtu, uint8_t *buf, size_t buf_cap,
                uint8_t *frags[], size_t frag_len[], int max_frags)
{
    /* 除最后一片外，每片数据长度必须是 8 的倍数（片偏移以 8 字节为单位） */
    size_t step, off, used = 0;
    int n = 0;

    if (mtu < IP_HDR_LEN + 8 || payload_len + IP_HDR_LEN > IP_MAX_PACKET)
        return 0;
    if (tmpl->flags & IP_FLAG_DF)
        return 0;
    step = (mtu - IP_HDR_LEN) / 8 * 8;

    for (off = 0; off < payload_len; off += step) {
        ip_header_t h = *tmpl;
        size_t chunk = payload_len - off < step ? payload_len - off : step;
        if (n >= max_frags)
            return 0;
        h.flags = (off + chunk < payload_len) ? IP_FLAG_MF : 0;
        h.frag_offset = (uint16_t)((tmpl->frag_offset * 8u + off) / 8);
        frag_len[n] = ip_encap(&h, payload + off, chunk, buf + used, buf_cap - used);
        if (!frag_len[n])
            return 0;
        frags[n] = buf + used;
        used += frag_len[n];
        n++;
    }
    return n;
}

void ip_reasm_init(ip_reasm_t *r)
{
    memset(r, 0, sizeof *r);
}

int ip_reasm_add(ip_reasm_t *r, const ip_header_t *h,
                 const uint8_t *payload, size_t payload_len,
                 const uint8_t **out, size_t *out_len)
{
    size_t off = h->frag_offset * 8u, i;
    int more = (h->flags & IP_FLAG_MF) != 0;

    if (off + payload_len > IP_MAX_PACKET - IP_HDR_LEN)
        return -1;
    if (more && (payload_len == 0 || payload_len % 8))
        return -1;                      /* 非最后一片长度必须是 8 的倍数 */

    if (!r->active || r->id != h->id || memcmp(r->src, h->src, 4) || memcmp(r->dst, h->dst, 4)) {
        ip_reasm_init(r);
        r->active = 1;
        r->id = h->id;
        memcpy(r->src, h->src, 4);
        memcpy(r->dst, h->dst, 4);
    }

    if (!more) {
        if (r->total && r->total != off + payload_len)
            return -1;                  /* 两个“最后一片”长度矛盾 */
        r->total = off + payload_len;
    }
    if (r->total && off + payload_len > r->total)
        return -1;

    memcpy(r->data + off, payload, payload_len);
    for (i = off / 8; i < (off + payload_len + 7) / 8; i++)
        r->have[i] = 1;

    if (!r->total)
        return 0;
    for (i = 0; i < (r->total + 7) / 8; i++)
        if (!r->have[i])
            return 0;

    *out = r->data;
    *out_len = r->total;
    r->active = 0;                      /* 交出结果，下一个分片开始新的数据报 */
    return 1;
}
