/* common.c —— 公共函数：字节序、校验和、CRC32、地址格式化、输出 */
#include "proto.h"

#include <stdarg.h>
#include <stdio.h>
#include <string.h>

/* ---------- 字节序 ---------- */
void put_u16(uint8_t *p, uint16_t v) { p[0] = (uint8_t)(v >> 8); p[1] = (uint8_t)v; }
void put_u32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)(v >> 24); p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);  p[3] = (uint8_t)v;
}
uint16_t get_u16(const uint8_t *p) { return (uint16_t)((p[0] << 8) | p[1]); }
uint32_t get_u32(const uint8_t *p)
{
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

/* ---------- 校验和 ---------- */
static uint32_t sum16(uint32_t sum, const uint8_t *data, size_t len)
{
    size_t i;
    for (i = 0; i + 1 < len; i += 2)
        sum += (uint32_t)((data[i] << 8) | data[i + 1]);
    if (len & 1)                       /* 奇数长度：最后一个字节补 0 */
        sum += (uint32_t)(data[len - 1] << 8);
    return sum;
}

static uint16_t fold(uint32_t sum)
{
    while (sum >> 16)
        sum = (sum & 0xFFFF) + (sum >> 16);
    return (uint16_t)~sum;
}

uint16_t inet_checksum(const uint8_t *data, size_t len)
{
    return fold(sum16(0, data, len));
}

uint16_t udp_checksum(const uint8_t src_ip[4], const uint8_t dst_ip[4],
                      const uint8_t *udp, size_t udp_len)
{
    uint8_t pseudo[12];
    uint32_t sum;
    memcpy(pseudo, src_ip, 4);
    memcpy(pseudo + 4, dst_ip, 4);
    pseudo[8] = 0;
    pseudo[9] = IP_PROTO_UDP;
    put_u16(pseudo + 10, (uint16_t)udp_len);
    sum = sum16(0, pseudo, sizeof pseudo);
    sum = sum16(sum, udp, udp_len);
    return fold(sum);
}

uint16_t udp_pseudo_sum(const uint8_t src_ip[4], const uint8_t dst_ip[4], uint16_t udp_len)
{
    uint8_t pseudo[12];
    memcpy(pseudo, src_ip, 4);
    memcpy(pseudo + 4, dst_ip, 4);
    pseudo[8] = 0;
    pseudo[9] = IP_PROTO_UDP;
    put_u16(pseudo + 10, udp_len);
    return (uint16_t)~fold(sum16(0, pseudo, sizeof pseudo));
}

/* ---------- CRC-32（反射多项式 0xEDB88320，初值与结果异或 0xFFFFFFFF） ---------- */
uint32_t crc32_ieee(const uint8_t *data, size_t len)
{
    static uint32_t table[256];
    static int ready = 0;
    uint32_t crc = 0xFFFFFFFFu;
    size_t i;
    if (!ready) {
        uint32_t n, c;
        int k;
        for (n = 0; n < 256; n++) {
            c = n;
            for (k = 0; k < 8; k++)
                c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1;
            table[n] = c;
        }
        ready = 1;
    }
    for (i = 0; i < len; i++)
        crc = table[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFFu;
}

/* ---------- 地址 ---------- */
int parse_mac(const char *s, uint8_t mac[ETH_ALEN])
{
    unsigned v[6];
    char tail;
    int i;
    if (sscanf(s, "%x%*[:-]%x%*[:-]%x%*[:-]%x%*[:-]%x%*[:-]%x%c",
               &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &tail) != 6)
        return -1;
    for (i = 0; i < 6; i++) {
        if (v[i] > 0xFF) return -1;
        mac[i] = (uint8_t)v[i];
    }
    return 0;
}

int parse_ip(const char *s, uint8_t ip[4])
{
    unsigned v[4];
    char tail;
    int i;
    if (sscanf(s, "%u.%u.%u.%u%c", &v[0], &v[1], &v[2], &v[3], &tail) != 4)
        return -1;
    for (i = 0; i < 4; i++) {
        if (v[i] > 255) return -1;
        ip[i] = (uint8_t)v[i];
    }
    return 0;
}

static char *next_buf(void)
{
    static char bufs[4][32];
    static int idx = 0;
    idx = (idx + 1) & 3;
    return bufs[idx];
}

const char *fmt_mac(const uint8_t mac[ETH_ALEN])
{
    char *b = next_buf();
    snprintf(b, 32, "%02x:%02x:%02x:%02x:%02x:%02x",
             mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
    return b;
}

const char *fmt_ip(const uint8_t ip[4])
{
    char *b = next_buf();
    snprintf(b, 32, "%u.%u.%u.%u", ip[0], ip[1], ip[2], ip[3]);
    return b;
}

/* ---------- 输出 ---------- */
static FILE *g_out_file = NULL;
static int g_quiet = 0;

void out_set_quiet(int quiet) { g_quiet = quiet; }

int out_set_file(const char *path)
{
    out_close_file();
    if (!path) return 0;
    g_out_file = fopen(path, "w");
    return g_out_file ? 0 : -1;
}

void out_close_file(void)
{
    if (g_out_file) fclose(g_out_file);
    g_out_file = NULL;
}

static void vout(const char *prefix, const char *fmt, va_list ap)
{
    char line[1024];
    vsnprintf(line, sizeof line, fmt, ap);
    if (!g_quiet) {
        fputs(prefix, stdout);
        fputs(line, stdout);
    }
    if (g_out_file) {
        fputs(prefix, g_out_file);
        fputs(line, g_out_file);
    }
}

void out_printf(const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    vout("", fmt, ap);
    va_end(ap);
}

void out_layer(const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    vout("\xE2\x96\xBC ", fmt, ap);   /* "▼ " */
    va_end(ap);
    out_printf("\n");
}

void out_field(size_t off, size_t len, const char *name, const char *fmt, ...)
{
    char value[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(value, sizeof value, fmt, ap);
    va_end(ap);
    if (len)
        out_printf("    %s: %s   [偏移 %u, %u 字节]\n", name, value,
                   (unsigned)off, (unsigned)len);
    else
        out_printf("    %s: %s\n", name, value);
}

void out_note(const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    vout("        ", fmt, ap);
    va_end(ap);
    out_printf("\n");
}

void out_hexdump(const uint8_t *data, size_t len)
{
    size_t i, j;
    for (i = 0; i < len; i += 16) {
        char line[96];
        int n = snprintf(line, sizeof line, "%04x  ", (unsigned)i);
        for (j = 0; j < 16; j++) {
            if (i + j < len) n += snprintf(line + n, sizeof line - n, "%02x ", data[i + j]);
            else             n += snprintf(line + n, sizeof line - n, "   ");
            if (j == 7)      n += snprintf(line + n, sizeof line - n, " ");
        }
        n += snprintf(line + n, sizeof line - n, " ");
        for (j = 0; j < 16 && i + j < len; j++) {
            uint8_t c = data[i + j];
            line[n++] = (c >= 0x20 && c < 0x7F) ? (char)c : '.';
        }
        line[n] = '\0';
        out_printf("%s\n", line);
    }
}
