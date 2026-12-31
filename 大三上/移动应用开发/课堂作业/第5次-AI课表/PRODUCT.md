# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

（实际为 HarmonyOS NEXT 手机，ArkTS/ArkUI 声明式 UI；没有 HarmonyOS 选项，按最接近的原生移动平台记录。设计规范以 HarmonyOS 设计习惯为准。）

## Stack

ArkTS + ArkUI（API 24，DevEco Studio 工程 `E:\AIcourse`）。界面样张先用 HTML 做，最终在 ArkUI 里还原，只用 ArkUI 能还原的样式：圆角、线性渐变、阴影、透明度、位移/缩放动画。

## Users

课程作业的提交者（重庆大学学生）和批阅老师。主要场景是作业演示：模拟器运行截图放进实验报告，老师看报告判断功能是否完整、界面是否清楚。日常使用是次要的。

## Product Purpose

"AI课表"：把教务网截下来的课表图片导入，调用两个免费的视觉大模型分别识别，交叉比对后入库；提供今日/周/全部课表查看、课程增删改查、统计、设置，以及用自然语言问"今天/明天有什么课"。成功标准：作业 4 项功能都能在截图里一眼看出来，双模型比对过程可见。

## Positioning

双模型交叉验证是核心卖点：两个模型的识别结果并排展示，一致/冲突/单方独有分别标出，由用户确认。

## Operating Context

手机竖屏单手操作；模拟器（Pura 90 Pro，1256×2760）截图进 Word 报告。

## Capabilities and Constraints

- 模型：智谱 `glm-4v-flash`（免费）+ 魔搭 API-Inference 视觉模型（免费），Key 在设置页填写，不写进源码。
- 学期第一周周一：2026-09-07。
- 只做浅色模式。
- 不体现重庆大学校徽、校色等学校元素，只在文案中出现校名。
- 课表截图暂未拿到，演示可先用合成课表数据（需标明是示例）。

## Product Principles

1. 截图即说明：每个页面单独截图也能看出它在做什么。
2. 双模型比对过程看得见，不只给结果。
3. 查课最快路径：打开即看到今天和下一节课。
