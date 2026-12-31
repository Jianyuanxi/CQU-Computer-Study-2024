# Product

<!-- impeccable:product-schema 1 -->

## Platform

harmonyos（原生 ArkUI，手机竖屏；不套用 iOS/Android 设计规范）

## Users
《移动应用软件开发》实验三的评阅老师与学生本人：老师按题目评分点逐项看功能和美观度，学生用视频和报告展示。日常使用场景是打开 App 看几个关注城市今天和未来几天的天气。

## Product Purpose
「晴笺天气」：从网络获取多城市天气，在一个界面总览、在详情页看当日与未来 7 天，支持刷新和动态添加城市，用本地数据库存城市与天气缓存。

## Capabilities and Constraints
- 数据源 Open-Meteo（免 key）。华为 Weather Service Kit 仅对系统应用开放且不支持模拟器（官方文档 2026-05-17 版），不可用。
- SDK 26.0.0，ArkTS 状态管理 V2；要在模拟器上演示。
- 题目 6 项必做功能见 CLAUDE.md。

## Brand Commitments（用户钉死的视觉要求）
- 全屏沉浸式：背景铺满整屏并延伸进状态栏和导航条区域（expandSafeArea），内容按安全区留白。
- 背景随当前城市天气变化（晴、多云、雨、雪、雷暴、夜间各不同，带动态粒子）。
- 用上 SDK 26 新特性（沉浸光感材质 systemMaterial / ImmersiveMaterial 等）。

## Product Principles
- 天空本身就是界面：颜色与动效来自天气，不另加装饰色。
- 信息先给结论（现在多少度、要不要带伞），细节往下滑。
- 每个评分点都能在一屏内被找到。
