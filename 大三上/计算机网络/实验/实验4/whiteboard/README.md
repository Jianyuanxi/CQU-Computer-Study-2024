# 共享白板系统（计算机网络实验 4）

Java Socket（TCP）+ Swing 实现的多人共享白板，无第三方依赖。协议细节见 [docs/协议设计.md](docs/协议设计.md)，四人分工见 [docs/分工说明.md](docs/分工说明.md)。

## 功能

- 登录后显示在线成员列表，有人上线、下线（含拔网线、强退）时所有人的列表同步刷新。
- 任意成员发起共享，所有在线成员同时进入同一块白板；画笔、直线、矩形、椭圆、文字，可选颜色和线宽，按住 Shift 画正方形、正圆。
- 别人画的过程实时可见，指针旁显示名字；每人默认用自己的头像色画。
- 两种橡皮擦：笔画橡皮擦（碰到哪笔整笔删）、像素橡皮擦（只擦划过的部分）。发起共享的人是主持人，能擦所有人的；其他人只能擦自己画的。
- 别人用像素橡皮擦时，你能实时看到被擦的过程，不用等他松手。
- 任何成员都可以取消共享（题目要求）：取消后所有人画布立即清空，之后谁也画不上去。普通成员还可以点"退出白板"只让自己离开，随时点"加入白板"回来并补齐期间的内容。主持人掉线时自动交给下一个人。
- 进入后可以改昵称：点右下角名字旁的"改名"，自己以前画的内容仍归自己。
- 心跳检测（3 秒一次，10 秒判定掉线）、断线自动重连，重连后自动补齐断线期间别人画的内容。
- 底部显示连接状态和往返延迟。

## 环境

JDK 17 或更高（只运行客户端装 JRE 17 也行）。

## 构建

```powershell
pwsh ./build.ps1          # 生成 out/whiteboard.jar
pwsh ./build.ps1 -Test    # 同时运行 13 项协议自动测试
```

## 运行

服务器（端口默认 9527）：

```powershell
java -cp out/whiteboard.jar wb.server.ServerMain 9527
```

客户端：服务器地址已内置（`ClientMain.DEFAULT_HOST`）。第一次运行只问昵称，之后自动用这个昵称登录；昵称被别人占用时会让你换一个。

- 没装 Java 的电脑：`pwsh ./build.ps1 -Package` 生成 `out/共享白板.zip`，解压后双击 `共享白板.exe`。
- 装了 Java 17 的电脑：双击 `out/whiteboard.jar`，或 `java -jar out/whiteboard.jar`。

一台电脑开多个窗口演示时用参数指定昵称（也可加 `--host 127.0.0.1` 连本机服务器，`--x --y --w --h` 指定窗口位置和大小）：

```powershell
java -jar out/whiteboard.jar --name 甲
```

## 目录

| 路径 | 内容 |
|---|---|
| src/wb/common | 协议：帧读写（Proto）、JSON（Json）、绘图操作校验（Ops） |
| src/wb/server | 服务器：连接管理（Session）、在线表与白板（WhiteboardServer）、入口（ServerMain） |
| src/wb/client | 客户端：网络层（Connection）、画布（BoardCanvas、Painter）、界面（MainFrame）、入口（ClientMain） |
| test/wb/test/ProtocolTest.java | 协议自动测试（多客户端、断网剔除、重连、取消共享、非法帧、实时笔迹、橡皮擦权限、退出/加入、主持人交接、改名等 20 项） |
| test/wb/client/GuiSmoke.java | 界面冒烟测试：屏幕外开 3 个窗口自动画图并导出截图 |
