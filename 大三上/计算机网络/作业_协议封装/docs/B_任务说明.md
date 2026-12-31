# B 的任务：IP 封装、以太网解封装、UDP 解封装

## 要改的文件（只改这 3 个）

| 文件 | 函数 | 要点 |
|---|---|---|
| `src/ip_encap.c` | `ip_encap` | 写 20 字节 IPv4 首部 + 数据，算首部校验和 |
| `src/eth_decap.c` | `eth_decap` | 解析以太网 II 帧，验证 FCS，逐字段打印 |
| `src/udp_decap.c` | `udp_decap` | 解析 UDP，带伪首部验证校验和，逐字段打印，显示数据 |

每个文件开头的注释写了逐步要求和输出样例，照着做。接口定义在 `include/proto.h`，**不要改 proto.h、common.c 和测试文件**；觉得接口有问题先跟 A 说。

## 规则

- 写字节数组用 `put_u16` / `put_u32`，读用 `get_u16` / `get_u32`（大端），不要把结构体直接 memcpy 进缓冲区。
- 校验和用现成的 `inet_checksum`、`udp_checksum`、`crc32_ieee`，不要自己再写一份。
- 打印只用 `out_layer`（层标题）、`out_field`（字段 + 偏移 + 字节数）、`out_note`（补充说明）、`out_hexdump`、`out_printf`，不要直接 `printf`，否则结果写不进文件，格式也和 A 那边对不上。
- 解封装返回值：`DECAP_OK` / `DECAP_BAD_CHECKSUM`（校验和不对但字段照常打印）/ `DECAP_MALFORMED`（长度不够等，无法解析）。
- C99，`-Wall -Wextra` 无警告。

## 怎么算做完

1. `pwsh ./build.ps1`（或 `make`）无警告编译通过
2. `./build/test_layers B` 显示 B 的 16 项全部 PASS
4. `./build/netpdu decap --pcap-in captures/real_udp.pcap` 能解析两个真实抓包（Wi-Fi 网卡上抓的本机发出的 UDP 包），UDP 校验和显示为“部分校验和（网卡卸载）”
3. `./build/test_layers B -v` 打印出来的解析结果和文件注释里的样例格式一致，中文说明完整

做完把这 3 个文件发回给 A，并各写一段设计说明（这个函数的处理步骤、关键字段怎么算、怎么验证），合计一页左右，放进报告。

## 字段速查

**IPv4 首部（20 字节）**

| 偏移 | 长度 | 字段 |
|---|---|---|
| 0 | 1 | 版本(高 4 位)=4，首部长度(低 4 位)=5 |
| 1 | 1 | 区分服务 TOS |
| 2 | 2 | 总长度 |
| 4 | 2 | 标识 |
| 6 | 2 | 标志(高 3 位：保留/DF/MF) + 片偏移(低 13 位，单位 8 字节) |
| 8 | 1 | TTL |
| 9 | 1 | 协议，17=UDP |
| 10 | 2 | 首部校验和 |
| 12 | 4 | 源 IP |
| 16 | 4 | 目的 IP |

**以太网 II 帧**：目的 MAC(6) + 源 MAC(6) + 类型(2) + 数据(46～1500) + FCS(4)。FCS = CRC32(从目的 MAC 到数据末尾)，在帧里低字节在前。

**UDP**：源端口(2) + 目的端口(2) + 长度(2) + 校验和(2) + 数据。校验和覆盖 12 字节伪首部（源 IP、目的 IP、0、17、UDP 长度）+ 整个 UDP 报文，`udp_checksum` 已自动加伪首部。
