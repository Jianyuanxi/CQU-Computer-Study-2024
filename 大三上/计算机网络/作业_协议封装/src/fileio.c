/* fileio.c —— 【A】中间文件 frame.bin 与 pcap 读写 */
#include "proto.h"

#include <stdio.h>
#include <string.h>

int frames_write(const char *path, uint8_t *frames[], const size_t lens[], int n)
{
    FILE *f = fopen(path, "wb");
    int i;
    if (!f) return -1;
    for (i = 0; i < n; i++) {
        uint8_t hdr[4];
        put_u32(hdr, (uint32_t)lens[i]);
        if (fwrite(hdr, 1, 4, f) != 4 || fwrite(frames[i], 1, lens[i], f) != lens[i]) {
            fclose(f);
            return -1;
        }
    }
    return fclose(f) == 0 ? 0 : -1;
}

int frames_read(const char *path, uint8_t *buf, size_t cap,
                uint8_t *frames[], size_t lens[], int max)
{
    FILE *f = fopen(path, "rb");
    size_t used = 0;
    int n = 0;
    uint8_t hdr[4];
    if (!f) return -1;
    while (n < max && fread(hdr, 1, 4, f) == 4) {
        uint32_t len = get_u32(hdr);
        if (len > ETH_MAX_FRAME + 64 || used + len > cap ||
            fread(buf + used, 1, len, f) != len) {
            fclose(f);
            return -1;
        }
        frames[n] = buf + used;
        lens[n] = len;
        used += len;
        n++;
    }
    fclose(f);
    return n;
}

/* pcap 全局头 24 字节 + 每包 16 字节记录头，小端 */
static void le32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24); }
static void le16(uint8_t *p, uint16_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); }
static uint32_t rd32(const uint8_t *p, int swap)
{
    return swap ? get_u32(p)
                : ((uint32_t)p[3] << 24) | ((uint32_t)p[2] << 16) | ((uint32_t)p[1] << 8) | p[0];
}

int pcap_write(const char *path, uint8_t *frames[], const size_t lens[], int n)
{
    FILE *f = fopen(path, "wb");
    uint8_t g[24] = {0};
    int i;
    if (!f) return -1;
    le32(g, 0xA1B2C3D4u);  /* magic，微秒时间戳 */
    le16(g + 4, 2);        /* 版本 2.4 */
    le16(g + 6, 4);
    le32(g + 16, 65535);   /* snaplen */
    le32(g + 20, 1);       /* 链路类型 1 = Ethernet */
    fwrite(g, 1, 24, f);
    for (i = 0; i < n; i++) {
        uint8_t r[16];
        /* 调用者传入的帧带 FCS，pcap 里去掉（真实抓包也看不到 FCS） */
        size_t cap_len = lens[i] >= ETH_FCS_LEN ? lens[i] - ETH_FCS_LEN : lens[i];
        le32(r, 1700000000u);          /* 固定时间戳，结果可复现 */
        le32(r + 4, (uint32_t)i * 1000u);
        le32(r + 8, (uint32_t)cap_len);
        le32(r + 12, (uint32_t)cap_len);
        fwrite(r, 1, 16, f);
        fwrite(frames[i], 1, cap_len, f);
    }
    return fclose(f) == 0 ? 0 : -1;
}

int pcap_read(const char *path, uint8_t *buf, size_t cap,
              uint8_t *frames[], size_t lens[], int max)
{
    FILE *f = fopen(path, "rb");
    uint8_t g[24], r[16];
    int swap, n = 0;
    size_t used = 0;
    if (!f) return -1;
    if (fread(g, 1, 24, f) != 24) { fclose(f); return -1; }
    if (rd32(g, 0) == 0xA1B2C3D4u || rd32(g, 0) == 0xA1B23C4Du)      swap = 0;
    else if (rd32(g, 1) == 0xA1B2C3D4u || rd32(g, 1) == 0xA1B23C4Du) swap = 1;
    else { fclose(f); return -1; }    /* 不是 pcap（pcapng 请在 Wireshark 里另存为 pcap） */
    if (rd32(g + 20, swap) != 1) { fclose(f); return -1; }           /* 只支持以太网 */
    while (n < max && fread(r, 1, 16, f) == 16) {
        uint32_t len = rd32(r + 8, swap);
        if (used + len > cap || fread(buf + used, 1, len, f) != len) break;
        frames[n] = buf + used;
        lens[n] = len;
        used += len;
        n++;
    }
    fclose(f);
    return n;
}
