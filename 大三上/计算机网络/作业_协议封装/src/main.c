/* main.c —— 【A】命令行入口：封装 → 中间文件 → 解封装 */
#include "proto.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#endif

#define MAX_FRAMES IP_MAX_FRAGS

typedef struct {
    eth_header_t eth;
    ip_header_t  ip;
    udp_header_t udp;
    const char  *data_text;
    const char  *data_file;
    long         data_len;       /* >0 时生成 0,1,2,... 的测试数据 */
    size_t       mtu;
    const char  *bin_path;
    const char  *pcap_path;
    const char  *pcap_in;
    const char  *out_path;
    long         corrupt_off;    /* <0 表示不篡改 */
} options_t;

static uint8_t g_payload[UDP_MAX_PAYLOAD];
static uint8_t g_udp[IP_MAX_PACKET];
static uint8_t g_ipbuf[IP_MAX_PACKET + IP_MAX_FRAGS * IP_HDR_LEN];
static uint8_t g_framebuf[MAX_FRAMES * ETH_MAX_FRAME];
static uint8_t g_readbuf[MAX_FRAMES * (ETH_MAX_FRAME + 64)];
static ip_reasm_t g_reasm;

static void usage(void)
{
    puts("用法:\n"
         "  netpdu demo   [选项]   封装 -> 写中间文件 -> 读回解封装（一条命令演示全流程）\n"
         "  netpdu encap  [选项]   只封装，写中间文件\n"
         "  netpdu decap  [-r frame.bin | --pcap-in 抓包.pcap] [-o 结果.txt]\n"
         "选项:\n"
         "  --src-mac 00:1a:2b:3c:4d:5e  --dst-mac 3c:22:fb:12:34:56\n"
         "  --src-ip 192.168.1.100  --dst-ip 192.168.1.1  --sport 50000  --dport 8080\n"
         "  --ttl 64  --id 0x1234  --tos 0  --df（置不分片位）\n"
         "  --data \"文本\" | --data-file 文件 | --data-len 字节数（生成测试数据）\n"
         "  --mtu 1500（IP 包超过 MTU 时分片）\n"
         "  -w frame.bin（中间文件）  --pcap frame.pcap（给 Wireshark 打开）  -o 结果.txt\n"
         "  --corrupt 偏移（封装后把第 1 帧该偏移的字节取反，用来演示校验出错）");
}

static void set_defaults(options_t *o)
{
    memset(o, 0, sizeof *o);
    parse_mac("3c:22:fb:12:34:56", o->eth.dst);
    parse_mac("00:1a:2b:3c:4d:5e", o->eth.src);
    o->eth.type = ETHERTYPE_IPV4;
    o->ip.ttl = 64;
    o->ip.id = 0x1234;
    o->ip.protocol = IP_PROTO_UDP;
    parse_ip("192.168.1.100", o->ip.src);
    parse_ip("192.168.1.1", o->ip.dst);
    o->udp.src_port = 50000;
    o->udp.dst_port = 8080;
    o->data_text = "Hello, Computer Network!";
    o->mtu = ETH_MAX_PAYLOAD;
    o->bin_path = "frame.bin";
    o->corrupt_off = -1;
}

static int parse_args(int argc, char **argv, options_t *o)
{
    int i;
    for (i = 2; i < argc; i++) {
        const char *a = argv[i];
        const char *v = (i + 1 < argc) ? argv[i + 1] : NULL;
#define NEED_V() do { if (!v) { fprintf(stderr, "%s 缺少参数\n", a); return -1; } i++; } while (0)
        if (!strcmp(a, "--df")) { o->ip.flags |= IP_FLAG_DF; continue; }
        NEED_V();
        if      (!strcmp(a, "--src-mac")) { if (parse_mac(v, o->eth.src)) goto bad; }
        else if (!strcmp(a, "--dst-mac")) { if (parse_mac(v, o->eth.dst)) goto bad; }
        else if (!strcmp(a, "--src-ip"))  { if (parse_ip(v, o->ip.src)) goto bad; }
        else if (!strcmp(a, "--dst-ip"))  { if (parse_ip(v, o->ip.dst)) goto bad; }
        else if (!strcmp(a, "--sport"))   o->udp.src_port = (uint16_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "--dport"))   o->udp.dst_port = (uint16_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "--ttl"))     o->ip.ttl = (uint8_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "--id"))      o->ip.id = (uint16_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "--tos"))     o->ip.tos = (uint8_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "--data"))    { o->data_text = v; o->data_file = NULL; o->data_len = 0; }
        else if (!strcmp(a, "--data-file")) { o->data_file = v; o->data_len = 0; }
        else if (!strcmp(a, "--data-len"))  { o->data_len = strtol(v, NULL, 0); o->data_file = NULL; }
        else if (!strcmp(a, "--mtu"))     o->mtu = (size_t)strtoul(v, NULL, 0);
        else if (!strcmp(a, "-w"))        o->bin_path = v;
        else if (!strcmp(a, "-r"))        o->bin_path = v;
        else if (!strcmp(a, "--pcap"))    o->pcap_path = v;
        else if (!strcmp(a, "--pcap-in")) o->pcap_in = v;
        else if (!strcmp(a, "-o"))        o->out_path = v;
        else if (!strcmp(a, "--corrupt")) o->corrupt_off = strtol(v, NULL, 0);
        else { fprintf(stderr, "未知选项 %s\n", a); return -1; }
        continue;
bad:
        fprintf(stderr, "%s 的值无效: %s\n", a, v);
        return -1;
#undef NEED_V
    }
    if (o->mtu < IP_HDR_LEN + 8 || o->mtu > ETH_MAX_PAYLOAD) {
        fprintf(stderr, "--mtu 须在 28～1500 之间\n");
        return -1;
    }
    return 0;
}

static long load_payload(const options_t *o)
{
    if (o->data_len > 0) {
        long i;
        if (o->data_len > UDP_MAX_PAYLOAD) return -1;
        for (i = 0; i < o->data_len; i++) g_payload[i] = (uint8_t)i;
        return o->data_len;
    }
    if (o->data_file) {
        FILE *f = fopen(o->data_file, "rb");
        size_t n;
        if (!f) return -1;
        n = fread(g_payload, 1, sizeof g_payload, f);
        if (!feof(f)) { fclose(f); return -1; }   /* 超过 UDP 最大载荷 */
        fclose(f);
        return (long)n;
    }
    memcpy(g_payload, o->data_text, strlen(o->data_text));
    return (long)strlen(o->data_text);
}

/* ---------- 封装 ---------- */
static int do_encap(const options_t *o, uint8_t *frames[], size_t lens[])
{
    uint8_t *ip_pkts[MAX_FRAMES];
    size_t ip_lens[MAX_FRAMES];
    long plen = load_payload(o);
    size_t udp_len, used = 0;
    int nip, i;

    if (plen < 0) { fprintf(stderr, "读取数据失败或超过 UDP 最大载荷 %d 字节\n", UDP_MAX_PAYLOAD); return -1; }

    out_printf("========== 封装 ==========\n");
    out_printf("[应用层] 数据 %ld 字节\n", plen);

    udp_len = udp_encap(&o->udp, o->ip.src, o->ip.dst, g_payload, (size_t)plen, g_udp, sizeof g_udp);
    if (!udp_len) { fprintf(stderr, "udp_encap 失败\n"); return -1; }
    out_printf("[运输层] 加 UDP 首部 8 字节：源端口 %u，目的端口 %u，长度 %u，校验和 0x%04x\n",
               get_u16(g_udp), get_u16(g_udp + 2), get_u16(g_udp + 4), get_u16(g_udp + 6));

    if (udp_len + IP_HDR_LEN <= o->mtu) {
        ip_lens[0] = ip_encap(&o->ip, g_udp, udp_len, g_ipbuf, sizeof g_ipbuf);
        if (!ip_lens[0]) { fprintf(stderr, "ip_encap 失败\n"); return -1; }
        ip_pkts[0] = g_ipbuf;
        nip = 1;
    } else {
        if (o->ip.flags & IP_FLAG_DF) {
            fprintf(stderr, "数据报 %u 字节超过 MTU %u，且设置了 DF，不能分片\n",
                    (unsigned)(udp_len + IP_HDR_LEN), (unsigned)o->mtu);
            return -1;
        }
        nip = ip_fragment(&o->ip, g_udp, udp_len, o->mtu, g_ipbuf, sizeof g_ipbuf,
                          ip_pkts, ip_lens, MAX_FRAMES);
        if (nip <= 0) { fprintf(stderr, "ip_fragment 失败\n"); return -1; }
        out_printf("[网络层] IP 数据报 %u 字节超过 MTU %u，分成 %d 片\n",
                   (unsigned)(udp_len + IP_HDR_LEN), (unsigned)o->mtu, nip);
    }
    for (i = 0; i < nip; i++) {
        const uint8_t *p = ip_pkts[i];
        uint16_t ff = get_u16(p + 6);
        out_printf("[网络层] 加 IP 首部 20 字节：%s -> %s，总长度 %u，标识 0x%04x，"
                   "DF=%u MF=%u 片偏移 %u（%u 字节），TTL %u，协议 %u，首部校验和 0x%04x\n",
                   fmt_ip(p + 12), fmt_ip(p + 16), get_u16(p + 2), get_u16(p + 4),
                   (ff >> 14) & 1, (ff >> 13) & 1, ff & 0x1FFF, (ff & 0x1FFF) * 8,
                   p[8], p[9], get_u16(p + 10));
    }
    for (i = 0; i < nip; i++) {
        size_t pad = ip_lens[i] < ETH_MIN_PAYLOAD ? ETH_MIN_PAYLOAD - ip_lens[i] : 0;
        frames[i] = g_framebuf + used;
        lens[i] = eth_encap(&o->eth, ip_pkts[i], ip_lens[i], 1, frames[i], ETH_MAX_FRAME);
        if (!lens[i]) { fprintf(stderr, "eth_encap 失败\n"); return -1; }
        used += lens[i];
        out_printf("[链路层] 第 %d 帧：加以太网首部 14 字节 + FCS 4 字节，%s -> %s，类型 0x%04x，"
                   "填充 %u 字节，帧长 %u，FCS 0x%08x\n",
                   i + 1, fmt_mac(frames[i] + 6), fmt_mac(frames[i]), get_u16(frames[i] + 12),
                   (unsigned)pad, (unsigned)lens[i],
                   (unsigned)(frames[i][lens[i] - 4] | frames[i][lens[i] - 3] << 8 |
                              frames[i][lens[i] - 2] << 16 | (uint32_t)frames[i][lens[i] - 1] << 24));
        out_hexdump(frames[i], lens[i]);
    }

    if (o->corrupt_off >= 0) {
        if ((size_t)o->corrupt_off >= lens[0]) { fprintf(stderr, "--corrupt 偏移超出帧长\n"); return -1; }
        frames[0][o->corrupt_off] ^= 0xFF;
        out_printf("[故障注入] 第 1 帧偏移 %ld 的字节已取反，现在是 0x%02x\n",
                   o->corrupt_off, frames[0][o->corrupt_off]);
    }

    if (frames_write(o->bin_path, frames, lens, nip)) { fprintf(stderr, "写 %s 失败\n", o->bin_path); return -1; }
    out_printf("已写中间文件 %s（%d 帧）\n", o->bin_path, nip);
    if (o->pcap_path) {
        if (pcap_write(o->pcap_path, frames, lens, nip)) { fprintf(stderr, "写 %s 失败\n", o->pcap_path); return -1; }
        out_printf("已写 %s，可用 Wireshark 打开对照（pcap 中不含 FCS）\n", o->pcap_path);
    }
    return nip;
}

/* ---------- 解封装 ---------- */
static int decap_one(const uint8_t *frame, size_t len, int has_fcs, int idx, int *bad)
{
    eth_header_t eh;
    ip_header_t ih;
    udp_header_t uh;
    const uint8_t *p, *seg, *data;
    size_t plen, seglen, dlen;
    int r;

    out_printf("\n----- 第 %d 帧：%u 字节%s -----\n", idx, (unsigned)len, has_fcs ? "（含 FCS）" : "");
    out_hexdump(frame, len);

    r = eth_decap(frame, len, has_fcs, &eh, &p, &plen);
    if (r == DECAP_MALFORMED) return -1;
    if (r == DECAP_BAD_CHECKSUM) (*bad)++;
    if (eh.type != ETHERTYPE_IPV4) { out_printf("（上层不是 IPv4，停止解析）\n"); return 0; }

    r = ip_decap(p, plen, ETH_HDR_LEN, &ih, &seg, &seglen);
    if (r == DECAP_MALFORMED) return -1;
    if (r == DECAP_BAD_CHECKSUM) (*bad)++;
    if (ih.protocol != IP_PROTO_UDP) { out_printf("（上层不是 UDP，停止解析）\n"); return 0; }

    if ((ih.flags & IP_FLAG_MF) || ih.frag_offset) {
        const uint8_t *whole;
        size_t wlen;
        int done = ip_reasm_add(&g_reasm, &ih, seg, seglen, &whole, &wlen);
        if (done < 0) { out_printf("（分片重组出错）\n"); return -1; }
        if (!done) { out_printf("（IP 分片，等待其余分片后重组）\n"); return 0; }
        out_printf("\n===== IP 分片重组完成：标识 0x%04x，共 %u 字节，下面解析重组后的 UDP 报文"
                   "（偏移相对 UDP 报文开头）=====\n", ih.id, (unsigned)wlen);
        r = udp_decap(whole, wlen, 0, ih.src, ih.dst, &uh, &data, &dlen);
    } else {
        r = udp_decap(seg, seglen, ETH_HDR_LEN + IP_HDR_LEN, ih.src, ih.dst, &uh, &data, &dlen);
    }
    if (r == DECAP_MALFORMED) return -1;
    if (r == DECAP_BAD_CHECKSUM) (*bad)++;
    return 0;
}

static int do_decap(uint8_t *frames[], const size_t lens[], int n, int has_fcs)
{
    int i, bad = 0, broken = 0;
    out_printf("\n========== 解封装 ==========\n");
    ip_reasm_init(&g_reasm);
    for (i = 0; i < n; i++)
        if (decap_one(frames[i], lens[i], has_fcs, i + 1, &bad) < 0) broken++;
    out_printf("\n共 %d 帧，校验错误 %d 处，无法解析 %d 帧\n", n, bad, broken);
    return (bad || broken) ? 1 : 0;
}

int main(int argc, char **argv)
{
    options_t o;
    uint8_t *frames[MAX_FRAMES];
    size_t lens[MAX_FRAMES];
    int n, rc = 0;
    const char *cmd;

#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);
#endif
    if (argc < 2) { usage(); return 2; }
    cmd = argv[1];
    set_defaults(&o);
    if (parse_args(argc, argv, &o)) { usage(); return 2; }
    if (o.out_path && out_set_file(o.out_path)) { fprintf(stderr, "无法写 %s\n", o.out_path); return 2; }

    if (!strcmp(cmd, "encap") || !strcmp(cmd, "demo")) {
        n = do_encap(&o, frames, lens);
        if (n < 0) rc = 1;
        else if (!strcmp(cmd, "demo")) {
            n = frames_read(o.bin_path, g_readbuf, sizeof g_readbuf, frames, lens, MAX_FRAMES);
            rc = n < 0 ? 1 : do_decap(frames, lens, n, 1);
        }
    } else if (!strcmp(cmd, "decap")) {
        if (o.pcap_in) {
            n = pcap_read(o.pcap_in, g_readbuf, sizeof g_readbuf, frames, lens, MAX_FRAMES);
            if (n < 0) { fprintf(stderr, "读 %s 失败（只支持以太网链路的 pcap，pcapng 请先另存为 pcap）\n", o.pcap_in); rc = 1; }
            else rc = do_decap(frames, lens, n, 0);
        } else {
            n = frames_read(o.bin_path, g_readbuf, sizeof g_readbuf, frames, lens, MAX_FRAMES);
            if (n < 0) { fprintf(stderr, "读 %s 失败\n", o.bin_path); rc = 1; }
            else rc = do_decap(frames, lens, n, 1);
        }
    } else {
        usage();
        rc = 2;
    }
    if (o.out_path) out_printf("结果已同时写入 %s\n", o.out_path);
    out_close_file();
    return rc;
}
