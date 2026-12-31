/* test_layers.c —— 逐个函数对照标准答案（tests/vectors.h，由 Python 独立生成）
 * 用法：test_layers        全部测试
 *       test_layers A      只测 A 负责的函数
 *       test_layers B      只测 B 负责的函数
 *       test_layers -v     显示解封装函数的打印输出
 */
#include "proto.h"
#include "vectors.h"

#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#endif

static int g_pass, g_fail;
static char g_only = 0;

#define RUN(owner) if (g_only && g_only != (owner)) return

static void check(char owner, const char *name, int ok)
{
    printf("%s  [%c] %s\n", ok ? "PASS" : "FAIL", owner, name);
    if (ok) g_pass++; else g_fail++;
}

static int same(const uint8_t *a, size_t alen, const uint8_t *b, size_t blen)
{
    size_t i;
    if (alen != blen) {
        printf("      长度不同：得到 %u，应为 %u\n", (unsigned)alen, (unsigned)blen);
        return 0;
    }
    for (i = 0; i < alen; i++)
        if (a[i] != b[i]) {
            printf("      第 %u 字节不同：得到 0x%02x，应为 0x%02x\n", (unsigned)i, a[i], b[i]);
            return 0;
        }
    return 1;
}

static void base_ip(ip_header_t *h)
{
    memset(h, 0, sizeof *h);
    h->ttl = 64;
    h->id = 0x1234;
    h->protocol = IP_PROTO_UDP;
    parse_ip("192.168.1.100", h->src);
    parse_ip("192.168.1.1", h->dst);
}

static void base_eth(eth_header_t *h)
{
    parse_mac("3c:22:fb:12:34:56", h->dst);
    parse_mac("00:1a:2b:3c:4d:5e", h->src);
    h->type = ETHERTYPE_IPV4;
}

static uint8_t buf[IP_MAX_PACKET + 2048];
static uint8_t tmp[ETH_MAX_FRAME];

static void test_common(void)
{
    const uint8_t s[] = "123456789";
    RUN('C');
    check('C', "crc32_ieee(\"123456789\") == 0xCBF43926", crc32_ieee(s, 9) == 0xCBF43926u);
    check('C', "inet_checksum 验证 v1 IP 首部为 0", inet_checksum(v1_ip, 20) == 0);
    check('C', "udp_checksum 验证 v1 UDP 为 0",
          udp_checksum(v1_ip + 12, v1_ip + 16, v1_udp, sizeof v1_udp) == 0);
}

static void test_udp_encap(void)
{
    udp_header_t p = {50000, 8080, 0, 0};
    uint8_t sip[4], dip[4];
    size_t n;
    RUN('A');
    parse_ip("192.168.1.100", sip);
    parse_ip("192.168.1.1", dip);
    n = udp_encap(&p, sip, dip, v1_payload, sizeof v1_payload, buf, sizeof buf);
    check('A', "udp_encap v1", same(buf, n, v1_udp, sizeof v1_udp));
    n = udp_encap(&p, sip, dip, v2_payload, sizeof v2_payload, buf, sizeof buf);
    check('A', "udp_encap v2（2 字节数据）", same(buf, n, v2_udp, sizeof v2_udp));
    n = udp_encap(&p, sip, dip, v1_payload, sizeof v1_payload, buf, 10);
    check('A', "udp_encap 输出缓冲区不够时返回 0", n == 0);
}

static void test_ip_encap(void)
{
    ip_header_t h;
    size_t n;
    RUN('B');
    base_ip(&h);
    n = ip_encap(&h, v1_udp, sizeof v1_udp, buf, sizeof buf);
    check('B', "ip_encap v1", same(buf, n, v1_ip, sizeof v1_ip));
    n = ip_encap(&h, v2_udp, sizeof v2_udp, buf, sizeof buf);
    check('B', "ip_encap v2", same(buf, n, v2_ip, sizeof v2_ip));
    h.flags = IP_FLAG_MF;
    h.frag_offset = 185;   /* 第 2 片：1480 / 8 */
    n = ip_encap(&h, v3_udp + 1480, 1480, buf, sizeof buf);
    check('B', "ip_encap 分片头（MF=1，片偏移 185）", same(buf, n, v3_ip1, sizeof v3_ip1));
    n = ip_encap(&h, v1_udp, sizeof v1_udp, buf, 30);
    check('B', "ip_encap 输出缓冲区不够时返回 0", n == 0);
}

static void test_eth_encap(void)
{
    eth_header_t h;
    size_t n;
    RUN('A');
    base_eth(&h);
    n = eth_encap(&h, v1_ip, sizeof v1_ip, 1, buf, sizeof buf);
    check('A', "eth_encap v1（含 FCS）", same(buf, n, v1_frame, sizeof v1_frame));
    n = eth_encap(&h, v2_ip, sizeof v2_ip, 1, buf, sizeof buf);
    check('A', "eth_encap v2（补齐到 46 字节）", same(buf, n, v2_frame, sizeof v2_frame));
    n = eth_encap(&h, v1_ip, sizeof v1_ip, 0, buf, sizeof buf);
    check('A', "eth_encap 不带 FCS", same(buf, n, v1_frame, sizeof v1_frame - 4));
}

static void test_eth_decap(void)
{
    eth_header_t h;
    const uint8_t *p;
    size_t plen;
    int r;
    RUN('B');
    memset(&h, 0, sizeof h);
    r = eth_decap(v1_frame, sizeof v1_frame, 1, &h, &p, &plen);
    check('B', "eth_decap v1 返回 DECAP_OK", r == DECAP_OK);
    check('B', "eth_decap v1 字段（MAC、类型）",
          !memcmp(h.dst, v1_frame, 6) && !memcmp(h.src, v1_frame + 6, 6) && h.type == 0x0800);
    check('B', "eth_decap v1 载荷指针和长度",
          r == DECAP_OK && p == v1_frame + 14 && plen == sizeof v1_frame - 18);
    memcpy(tmp, v1_frame, sizeof v1_frame);
    tmp[20] ^= 0xFF;
    r = eth_decap(tmp, sizeof v1_frame, 1, &h, &p, &plen);
    check('B', "eth_decap 改坏 1 字节 -> DECAP_BAD_CHECKSUM", r == DECAP_BAD_CHECKSUM);
    r = eth_decap(v1_frame, sizeof v1_frame - 4, 0, &h, &p, &plen);
    check('B', "eth_decap 不带 FCS（pcap 读入的帧）", r == DECAP_OK && plen == sizeof v1_frame - 18);
    r = eth_decap(v1_frame, 10, 1, &h, &p, &plen);
    check('B', "eth_decap 太短 -> DECAP_MALFORMED", r == DECAP_MALFORMED);
}

static void test_ip_decap(void)
{
    ip_header_t h;
    const uint8_t *p;
    size_t plen;
    int r;
    RUN('A');
    memset(&h, 0, sizeof h);
    /* v2 的 IP 包后面跟着以太网填充，len 传 46 */
    r = ip_decap(v2_frame + 14, 46, 14, &h, &p, &plen);
    check('A', "ip_decap v2（带填充）返回 DECAP_OK", r == DECAP_OK);
    check('A', "ip_decap v2 字段与载荷长度",
          h.version == 4 && h.ihl == 5 && h.total_len == sizeof v2_ip && h.ttl == 64 &&
          h.protocol == 17 && h.id == 0x1234 && plen == sizeof v2_udp && p == v2_frame + 34);
    memcpy(tmp, v1_ip, sizeof v1_ip);
    tmp[8] = 63;   /* 改 TTL 不改校验和 */
    r = ip_decap(tmp, sizeof v1_ip, 14, &h, &p, &plen);
    check('A', "ip_decap 改 TTL -> DECAP_BAD_CHECKSUM", r == DECAP_BAD_CHECKSUM);
    r = ip_decap(v3_ip1, sizeof v3_ip1, 14, &h, &p, &plen);
    check('A', "ip_decap 分片字段（MF=1，片偏移 185）",
          r == DECAP_OK && h.flags == IP_FLAG_MF && h.frag_offset == 185);
}

static void test_udp_decap(void)
{
    udp_header_t h;
    const uint8_t *p;
    size_t plen;
    int r;
    RUN('B');
    memset(&h, 0, sizeof h);
    r = udp_decap(v1_udp, sizeof v1_udp, 34, v1_ip + 12, v1_ip + 16, &h, &p, &plen);
    check('B', "udp_decap v1 返回 DECAP_OK", r == DECAP_OK);
    check('B', "udp_decap v1 字段与载荷",
          h.src_port == 50000 && h.dst_port == 8080 && h.length == sizeof v1_udp &&
          plen == sizeof v1_payload && p && !memcmp(p, v1_payload, plen));
    memcpy(tmp, v1_udp, sizeof v1_udp);
    tmp[10] ^= 0x01;
    r = udp_decap(tmp, sizeof v1_udp, 34, v1_ip + 12, v1_ip + 16, &h, &p, &plen);
    check('B', "udp_decap 改坏数据 -> DECAP_BAD_CHECKSUM", r == DECAP_BAD_CHECKSUM);
    tmp[10] ^= 0x01;
    tmp[6] = tmp[7] = 0;
    r = udp_decap(tmp, sizeof v1_udp, 34, v1_ip + 12, v1_ip + 16, &h, &p, &plen);
    check('B', "udp_decap 校验和为 0（未计算）视为正确", r == DECAP_OK);
    put_u16(tmp + 6, udp_pseudo_sum(v1_ip + 12, v1_ip + 16, sizeof v1_udp));
    r = udp_decap(tmp, sizeof v1_udp, 34, v1_ip + 12, v1_ip + 16, &h, &p, &plen);
    check('B', "udp_decap 部分校验和（网卡卸载）视为未验证、返回 OK", r == DECAP_OK);
    r = udp_decap(v1_udp, 5, 34, v1_ip + 12, v1_ip + 16, &h, &p, &plen);
    check('B', "udp_decap 太短 -> DECAP_MALFORMED", r == DECAP_MALFORMED);
}

static void test_frag(void)
{
    static ip_reasm_t ra;
    ip_header_t h;
    uint8_t *frags[IP_MAX_FRAGS];
    size_t lens[IP_MAX_FRAGS];
    const uint8_t *ref[V3_NFRAGS] = {v3_ip0, v3_ip1, v3_ip2};
    const size_t refl[V3_NFRAGS] = {sizeof v3_ip0, sizeof v3_ip1, sizeof v3_ip2};
    const uint8_t *whole = NULL;
    size_t wlen = 0;
    int n, i, ok, done = 0;
    RUN('A');
    base_ip(&h);
    n = ip_fragment(&h, v3_udp, sizeof v3_udp, 1500, buf, sizeof buf, frags, lens, IP_MAX_FRAGS);
    ok = n == V3_NFRAGS;
    for (i = 0; ok && i < n; i++) ok = same(frags[i], lens[i], ref[i], refl[i]);
    check('A', "ip_fragment 3008 字节按 MTU 1500 分 3 片", ok);
    /* 乱序送入重组：2,0,1 */
    ip_reasm_init(&ra);
    {
        const int order[3] = {2, 0, 1};
        for (i = 0; i < 3; i++) {
            ip_header_t fh;
            const uint8_t *p;
            size_t plen;
            int k = order[i];
            if (ip_decap(ref[k], refl[k], 14, &fh, &p, &plen) != DECAP_OK) { done = -1; break; }
            done = ip_reasm_add(&ra, &fh, p, plen, &whole, &wlen);
            if (i < 2 && done != 0) { done = -1; break; }
        }
    }
    check('A', "ip_reasm 乱序重组 3 片", done == 1 && same(whole, wlen, v3_udp, sizeof v3_udp));
}

int main(int argc, char **argv)
{
    int i, verbose = 0;
#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);
#endif
    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-v")) verbose = 1;
        else if (argv[i][0] == 'A' || argv[i][0] == 'B') g_only = argv[i][0];
    }
    out_set_quiet(!verbose);
    test_common();
    test_udp_encap();
    test_ip_encap();
    test_eth_encap();
    test_eth_decap();
    test_ip_decap();
    test_udp_decap();
    test_frag();
    printf("\n通过 %d 项，失败 %d 项\n", g_pass, g_fail);
    return g_fail ? 1 : 0;
}
