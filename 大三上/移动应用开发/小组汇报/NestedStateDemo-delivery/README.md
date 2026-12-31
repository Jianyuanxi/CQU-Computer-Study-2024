# ArkTS 状态管理实验室

用同一个「商品数组 → 商品 → 规格 → 价格/库存」场景，对比三个独立页面。

| 页面 | 实现 | 点击修改后的商品卡片 | 实际数据 |
| --- | --- | --- | --- |
| V1 · 问题 | 普通类 + `@State` | ¥299 / 库存 20 | ¥269 / 库存 19 |
| V1 · 修复 | 两层 `@Observed` + 两层 `@ObjectLink` | ¥269 / 库存 19 | ¥269 / 库存 19 |
| V2 · 进阶 | `@ObservedV2` / `@Trace` + `@Local` / `@Param` | ¥269 / 库存 19 | ¥269 / 库存 19 |

每次修改只操作第一件商品的深层属性：价格减 30、库存减 1。第二件商品作为对照，保持 ¥199 / 库存 35。最多连续修改五次，可重置后重复操作。切换版本会进入该版本的初始状态。

## 交付物

- `deliverables/NestedStateDemo-emulator.hap`：已在 HarmonyOS 手机模拟器验证的安装包。
- `deliverables/code/`：三段完整、精简、可分别复制到空白项目 `pages/Index.ets` 的独立代码。示例与 APP 使用相同的初始价格、库存和深层修改操作。
- `deliverables/screenshots/`：三个版本各一张修改前、一张修改后的原始设备截图。
- `deliverables/videos/`：三段带说明字幕的短演示，展示初始状态、修改两次、重置、再次修改。
- `deliverables/verification/`：代码检查结果、运行断言、设备 UI 树、录屏采样信息与媒体信息。
- `deliverables/交付说明.html`：可在浏览器中直接查看的代码、截图、视频与讲解说明。

## 构建与安装

项目保留初始 SDK 配置：target `26.0.0`，compatible `6.1.1(24)`，Stage 模型，手机应用。V2 核心装饰器从 API 12 起提供，但本工程的安装要求以构建配置为准。

在项目目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File tools/build.ps1
```

脚本先运行项目现有 `code-linter.json5`，再执行 Hvigor `assembleHap`。其他安装路径可传 `-DevEcoHome`。

```powershell
$hdc = 'D:/Programs/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe'
& $hdc install deliverables/NestedStateDemo-emulator.hap
& $hdc shell aa start -a EntryAbility -b com.example.nestedstatedemo
```

初始项目未配置签名，交付的是模拟器安装包，已实际安装运行。真机安装需要在 DevEco Studio 中配置与目标设备匹配的开发签名并重新构建。

## 实现位置

- `entry/src/main/ets/pages/Index.ets`：V1 直接 `@State`。
- `entry/src/main/ets/pages/V1Fixed.ets`：商品子组件、规格子组件分别用 `@ObjectLink`。
- `entry/src/main/ets/pages/V2Trace.ets`：V2 商品子组件用 `@Param` 直接读取嵌套 `@Trace`。
- `entry/src/main/ets/model/Products.ets`：互相独立的三套数据模型。
- `entry/src/main/ets/components/DemoParts.ets`：导航、商品外观、实际读数、按钮及机制说明；变化参数用 `@Builder` 的 `$$` 按引用传递。

「实际数据读数」是点击后读取对象得到的字符串，只用于证实数据已改变。它不替换商品数组，也不强制刷新商品。V1 问题页的商品卡片确实没有更新；修复页和 V2 页依赖各自的观测链路更新。

## 演示与复现

`tools/capture_demo.py` 通过 HDC 操作设备：

```powershell
python tools/capture_demo.py --verify
python tools/capture_demo.py --record 0
python tools/capture_demo.py --record 1
python tools/capture_demo.py --record 2
```

`--verify` 对每版验证初始状态、连续修改五次、对照商品不变、五次上限及重置，并采集六张原始截图。脚本根据当前设备 UI 树中的控件 ID 定位按钮。

录屏连续采集真实设备画面，保留每帧采样间隔，再用 FFmpeg 编码为 H.264 MP4；25fps 是编码帧率，实际采样帧率见 `verification/*-recording.json`。视频包含说明字幕，无配音。中间帧保存在忽略的 `.hvigor/demo-capture/`，便于核对真实操作过程。

## 讲解要点

1. 声明式 UI 描述状态对应的界面；只有被观察到的状态变化才会通知 UI 更新。
2. V1 `@State` 可以观察变量赋值、对象第一层属性，以及数组元素替换和结构变化。普通对象数组项里的 `detail.price` 超出其观察范围。
3. V1 修复版把商品和规格分别做成 `@Observed` 类，再由对应子组件的 `@ObjectLink` 直接接收每层实例；`ForEach` 使用稳定的商品 ID。
4. V2 让类属性参与依赖跟踪：类用 `@ObservedV2`、变化属性用 `@Trace`，嵌套对象通过 `new` 创建。`@Local` 管理页内数组，`@Param` 接收商品，不需要新增规格包装组件。
5. 截图和视频证明的是深层修改的可观察行为；不把它当作性能基准。V1 同样有增量更新和 `@Track`，不能简单说成「V1 每次都整页重绘」。V2 的属性依赖机制使精细更新更自然。
6. V1 的 Array、Map、Set、Date 支持具有层级和版本限制；V2 的深层变化仍依赖相应类和属性的正确装饰，并非自动观察任意普通对象。
7. 新项目优先评估 V2；已有 V1 项目可按需求逐步迁移。同一个 struct 不能同时使用 `@Component` 和 `@ComponentV2`。API 19 起部分跨版本互操作限制已放宽，跨组件传递时应按官方混用指导处理。本实验用独立页面隔离两套状态模型。
8. 常见错误：只加 `@ObservedV2` 漏加 `@Trace`，装饰器放在错误位置（如静态成员），或用普通反序列化对象替代 `new` 创建的实例。`@Param` 不允许子组件直接整体赋值。

## 依据

先阅读项目根目录的《任务B.docx》和《状态管理V2问题解答与V1对比.docx》，再结合 SDK 编译与设备运行验证实现。参考官方文档：

- [@State](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-state)
- [@Observed / @ObjectLink](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-observed-and-objectlink)
- [@ObservedV2 / @Trace](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-new-observedv2-and-trace)
- [V1 和 V2 更新机制差异](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-update-difference)
- [API 19 起的 V1/V2 混用指导](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-mixusage)
