# 各层次网络协议数据单元封装与解封装

C 语言实现以太网帧、IPv4 数据报、UDP 用户数据报的封装与解封装。封装结果写入中间文件 `frame.bin`，解封装模块读入后逐字段解析，输出格式参照 Wireshark。

## 目录

```
include/proto.h      两人共用的接口约定（结构体、函数签名、返回值）
src/common.c         公共函数：字节序、校验和、CRC32、地址格式化、输出（已完成）
src/fileio.c         frame.bin / pcap 读写（已完成）
src/main.c           命令行入口（已完成）
src/udp_encap.c      A  UDP 封装
src/ip_decap.c       A  IP 解封装
src/eth_encap.c      A  以太网封装
src/ip_frag.c        A  IP 分片与重组
src/ip_encap.c       B  IP 封装
src/eth_decap.c      B  以太网解封装
src/udp_decap.c      B  UDP 解封装
tests/gen_vectors.py 用 Python 独立实现一遍封装，生成标准答案 tests/vectors.h
tests/test_layers.c  逐个函数对照标准答案
captures/real_udp.pcap  用 Wireshark（tshark）在 Wi-Fi 网卡上抓的 2 个真实 UDP 帧
```

## 分工

| 层 | A | B |
|---|---|---|
| UDP | 封装 | 解封装 |
| IP | 解封装 + 分片重组 | 封装 |
| 以太网 | 封装 | 解封装 |
| 其他 | 框架、文件读写、命令行、测试、Wireshark 对照、报告整合 | 负责函数的设计说明（写进报告） |

## 构建与测试

需要 gcc（Windows 用 MSYS2/MinGW）。

```
pwsh ./build.ps1          # 或 make
./build/test_layers       # 全部测试
./build/test_layers B     # 只测 B 的函数
./build/test_layers B -v  # 同时显示解析输出
```

## 运行

```
./build/netpdu demo                                 # 封装 -> frame.bin -> 解封装，一条命令演示
./build/netpdu demo --data "Hi"                     # 短数据，演示以太网补齐
./build/netpdu demo --data-len 3000                 # 超过 MTU，演示 IP 分片与重组
./build/netpdu demo --corrupt 50                    # 改坏 1 字节，演示校验出错
./build/netpdu encap --pcap frame.pcap              # 导出 pcap，用 Wireshark 打开对照
./build/netpdu decap -r frame.bin -o result.txt     # 只解封装，结果同时写文件
./build/netpdu decap --pcap-in 抓包.pcap            # 解析 Wireshark 抓到的真实 UDP 包
```

其余选项见 `netpdu` 不带参数时的帮助。

## 加分项

1. 三层校验全部验证：FCS（CRC32）、IP 首部校验和、UDP 校验和（含伪首部），出错时给出应有值；`--corrupt` 故障注入演示
2. IP 分片与乱序重组
3. 以太网最小帧补齐，解析时识别填充字节
4. 导出 pcap，用 Wireshark 打开与本程序解析结果对照
5. 解析 Wireshark 抓到的真实报文
6. Wireshark 风格输出：分层树、字段偏移、十六进制转储、端口服务名、MAC 地址类型位；同时写结果文件
7. 命令行自定义 MAC、IP、端口、TTL、数据
8. 自动化测试，标准答案由 Python 独立实现生成，两套实现结果一致
