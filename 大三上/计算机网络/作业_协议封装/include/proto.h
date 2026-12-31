/*
 * proto.h —— 两人共用的接口约定（改动前先和队友商量）
 *
 * 约定：
 *   1. 结构体里的字段一律是“主机字节序”的普通数值，只用来在函数之间传值；
 *      写进字节数组时用 put_u16/put_u32 按网络字节序（大端）逐字节写，
 *      不要把结构体直接 memcpy/fwrite 出去（编译器对齐会多出填充字节）。
 *   2. 封装函数：调用者给输入和足够大的输出缓冲区，函数返回写入的字节数，出错返回 0。
 *   3. 解封装函数：逐字段打印（用 out_layer / out_field），并把解析结果填进结构体，
 *      返回值：DECAP_OK = 正常；DECAP_BAD_CHECKSUM = 能解析但校验和/FCS 不对；
 *              DECAP_MALFORMED = 长度不够、版本不对等，无法继续解析。
 *   4. 所有输出走 out_printf 系列函数（同时写屏幕和结果文件），不要直接 printf。
 */
#ifndef PROTO_H
#define PROTO_H

#include <stddef.h>
#include <stdint.h>

/* ---------- 常量 ---------- */
#define ETH_ALEN         6
#define ETH_HDR_LEN      14
#define ETH_FCS_LEN      4
#define ETH_MIN_PAYLOAD  46
#define ETH_MAX_PAYLOAD  1500
#define ETH_MAX_FRAME    (ETH_HDR_LEN + ETH_MAX_PAYLOAD + ETH_FCS_LEN) /* 1518 */
#define ETHERTYPE_IPV4   0x0800
#define ETHERTYPE_ARP    0x0806
#define ETHERTYPE_IPV6   0x86DD

#define IP_HDR_LEN       20          /* 本作业不带 IP 选项 */
#define IP_PROTO_ICMP    1
#define IP_PROTO_TCP     6
#define IP_PROTO_UDP     17
#define IP_FLAG_DF       0x2         /* ip_header_t.flags 的取值：3 位标志 */
#define IP_FLAG_MF       0x1
#define IP_MAX_PACKET    65535

#define UDP_HDR_LEN      8
#define UDP_MAX_PAYLOAD  (IP_MAX_PACKET - IP_HDR_LEN - UDP_HDR_LEN) /* 65507 */

enum { DECAP_OK = 0, DECAP_BAD_CHECKSUM = 1, DECAP_MALFORMED = -1 };

/* ---------- 各层首部（主机字节序） ---------- */
typedef struct {
    uint8_t  dst[ETH_ALEN];
    uint8_t  src[ETH_ALEN];
    uint16_t type;               /* 0x0800 = IPv4 */
} eth_header_t;

typedef struct {
    uint8_t  version;            /* 4 */
    uint8_t  ihl;                /* 首部长度，单位 4 字节，无选项时为 5 */
    uint8_t  tos;
    uint16_t total_len;          /* 首部 + 数据，单位字节 */
    uint16_t id;
    uint8_t  flags;              /* 3 位：保留 | DF | MF，取值见 IP_FLAG_* */
    uint16_t frag_offset;        /* 片偏移，单位 8 字节 */
    uint8_t  ttl;
    uint8_t  protocol;           /* 17 = UDP */
    uint16_t checksum;
    uint8_t  src[4];
    uint8_t  dst[4];
} ip_header_t;

typedef struct {
    uint16_t src_port;
    uint16_t dst_port;
    uint16_t length;             /* 首部 + 数据 */
    uint16_t checksum;
} udp_header_t;

/* ===================================================================
 * 公共函数（common.c，已实现，两人都能直接用）
 * =================================================================== */
void     put_u16(uint8_t *p, uint16_t v);
void     put_u32(uint8_t *p, uint32_t v);
uint16_t get_u16(const uint8_t *p);
uint32_t get_u32(const uint8_t *p);

/* 互联网校验和（RFC 1071，反码求和再取反）。
 * 封装：先把校验和字段清 0，再算，结果填回去。
 * 验证：带着原校验和字段一起算，结果为 0 表示正确。 */
uint16_t inet_checksum(const uint8_t *data, size_t len);

/* UDP 校验和：自动加 12 字节伪首部（源IP、目的IP、0、协议17、UDP长度）。
 * udp 指向完整 UDP 报文（首部 + 数据），用法同 inet_checksum。
 * 注意：封装时算出 0 要改填 0xFFFF（0 表示“未计算”）。 */
uint16_t udp_checksum(const uint8_t src_ip[4], const uint8_t dst_ip[4],
                      const uint8_t *udp, size_t udp_len);

/* 只对伪首部求反码和、不取反。本机发出的包若启用了“UDP 校验和卸载”，
 * 抓到时校验和字段就是这个值（网卡发送前才补全），Wireshark 称为 Partial checksum。 */
uint16_t udp_pseudo_sum(const uint8_t src_ip[4], const uint8_t dst_ip[4], uint16_t udp_len);

/* 以太网 FCS 用的 CRC-32（IEEE 802.3，与 zlib.crc32 相同）。
 * 写入帧尾时按“低字节在前”放 4 个字节：p[0]=crc&0xFF ... p[3]=crc>>24。 */
uint32_t crc32_ieee(const uint8_t *data, size_t len);

/* 地址文本互转 */
int  parse_mac(const char *s, uint8_t mac[ETH_ALEN]);   /* "00:1a:2b:3c:4d:5e"，成功返回 0 */
int  parse_ip(const char *s, uint8_t ip[4]);            /* "192.168.1.1"，成功返回 0 */
const char *fmt_mac(const uint8_t mac[ETH_ALEN]);       /* 返回静态缓冲区，轮换 4 个 */
const char *fmt_ip(const uint8_t ip[4]);

/* 输出：同时写屏幕和结果文件（out_set_file 打开后） */
int  out_set_file(const char *path);                    /* NULL 表示只写屏幕 */
void out_close_file(void);
void out_set_quiet(int quiet);                          /* 1 = 不输出到屏幕（测试用） */
void out_printf(const char *fmt, ...);
/* 一层的标题行，类似 Wireshark 左侧的折叠行：
 *   ▼ Internet Protocol Version 4, Src: 192.168.1.100, Dst: 192.168.1.1 */
void out_layer(const char *fmt, ...);
/* 一个字段：off 是该字段在“整帧”中的偏移，len 是字节数（位字段写 0）。
 * 输出形如：    生存时间 TTL: 64   [偏移 22, 1 字节] */
void out_field(size_t off, size_t len, const char *name, const char *fmt, ...);
/* 字段的补充说明，缩进更深一层，例如 “.1.. .... = DF: 不分片” */
void out_note(const char *fmt, ...);
/* 十六进制转储：偏移 | 16 字节十六进制 | ASCII，与 Wireshark 底部面板相同 */
void out_hexdump(const uint8_t *data, size_t len);

/* ===================================================================
 * 运输层 UDP
 * =================================================================== */
/* 【A 封装】ports 里只用 src_port/dst_port；length 和 checksum 由函数计算填写。 */
size_t udp_encap(const udp_header_t *ports,
                 const uint8_t src_ip[4], const uint8_t dst_ip[4],
                 const uint8_t *payload, size_t payload_len,
                 uint8_t *out, size_t out_cap);

/* 【B 解封装】base_off = 该 UDP 报文在整帧中的偏移（打印字段偏移用）。
 * src_ip/dst_ip 用于验证校验和；校验和字段为 0 时显示“未计算”并视为正确。 */
int udp_decap(const uint8_t *seg, size_t len, size_t base_off,
              const uint8_t src_ip[4], const uint8_t dst_ip[4],
              udp_header_t *h, const uint8_t **payload, size_t *payload_len);

/* ===================================================================
 * 网络层 IP
 * =================================================================== */
/* 【B 封装】tmpl 里使用 tos/id/flags/frag_offset/ttl/protocol/src/dst；
 * version、ihl、total_len、checksum 由函数计算填写。 */
size_t ip_encap(const ip_header_t *tmpl,
                const uint8_t *payload, size_t payload_len,
                uint8_t *out, size_t out_cap);

/* 【A 解封装】len 可以比 total_len 大（以太网填充），多出的部分报告为填充。
 * *payload_len 按 total_len 截取。 */
int ip_decap(const uint8_t *pkt, size_t len, size_t base_off,
             ip_header_t *h, const uint8_t **payload, size_t *payload_len);

/* 【A 加分】分片与重组（ip_frag.c） */
#define IP_MAX_FRAGS 64
/* 把一个上层数据（如整个 UDP 报文）按 mtu 切片，每片调用 ip_encap。
 * 返回片数，frags[i] 指向 buf 内第 i 片，frag_len[i] 为其长度；出错返回 0。 */
int ip_fragment(const ip_header_t *tmpl, const uint8_t *payload, size_t payload_len,
                size_t mtu, uint8_t *buf, size_t buf_cap,
                uint8_t *frags[], size_t frag_len[], int max_frags);

typedef struct {
    uint16_t id;
    uint8_t  src[4], dst[4];
    uint8_t  data[IP_MAX_PACKET];
    uint8_t  have[IP_MAX_PACKET / 8 + 1];   /* 每 8 字节块是否已到 */
    size_t   total;                          /* 收到最后一片后才知道，0 = 未知 */
    int      active;
} ip_reasm_t;
void ip_reasm_init(ip_reasm_t *r);
/* 返回 1 表示已重组完整，*out 和 *out_len 指向重组后的上层数据；0 表示还缺片；-1 出错 */
int  ip_reasm_add(ip_reasm_t *r, const ip_header_t *h,
                  const uint8_t *payload, size_t payload_len,
                  const uint8_t **out, size_t *out_len);

/* ===================================================================
 * 数据链路层 以太网 II
 * =================================================================== */
/* 【A 封装】数据不足 46 字节补 0；with_fcs=1 时在末尾加 4 字节 FCS。 */
size_t eth_encap(const eth_header_t *h,
                 const uint8_t *payload, size_t payload_len,
                 int with_fcs, uint8_t *out, size_t out_cap);

/* 【B 解封装】has_fcs=1 表示帧尾带 4 字节 FCS 需要验证；
 * 从真实 pcap 读来的帧一般不带 FCS，传 0。
 * *payload 和 *payload_len 是首部之后、FCS 之前的全部字节（可能含填充，由上层判断）。 */
int eth_decap(const uint8_t *frame, size_t len, int has_fcs,
              eth_header_t *h, const uint8_t **payload, size_t *payload_len);

/* ===================================================================
 * 文件（pcap.c / frames.c，A 负责）
 * =================================================================== */
/* 中间文件 frame.bin：若干条记录，每条 = 4 字节大端长度 + 帧字节（含 FCS） */
int frames_write(const char *path, uint8_t *frames[], const size_t lens[], int n);
/* 读到的帧放进 buf，frames[i]/lens[i] 指向各帧，返回帧数，出错 -1 */
int frames_read(const char *path, uint8_t *buf, size_t cap,
                uint8_t *frames[], size_t lens[], int max);

/* pcap（链路类型 1 = 以太网），写入时不带 FCS，方便 Wireshark 直接打开 */
int pcap_write(const char *path, uint8_t *frames[], const size_t lens[], int n);
int pcap_read(const char *path, uint8_t *buf, size_t cap,
              uint8_t *frames[], size_t lens[], int max);

#endif /* PROTO_H */
