# SoundController

`SoundController` 是一个 macOS 菜单栏音频控制工具（SwiftUI + AppKit + CoreAudio），面向中文简体用户。

## 功能概览

- 菜单栏图标显示当前输出音量状态（静音/低/中/高）。
- 点击菜单栏图标弹出控制面板。
- 系统音频控制：
- 输出音量与静音
- 输入音量
- 提示音音量
- 输出/输入设备切换
- 可添加“关注应用”，在应用区查看并管理每个应用的音量与设备偏好。
- 应用列表去重：
- 基于 `bundleID` 去重
- 对用户感知同类应用做归并（如“哔哩哔哩”与“哔哩哔哩 Helper”）

## 稳定性与性能

当前版本已做以下稳定性优化：

- 弹窗关闭系统动画（减少感知延迟）。
- 视图改为惰性布局（`LazyVStack`），降低首次渲染开销。
- 应用列表从高频轮询改为事件驱动刷新（启动/退出通知 + 防抖 + 低频兜底）。
- 应用元数据缓存，减少重复读取 `Bundle` 与图标。
- 列表无变化不发布，减少不必要 UI 重绘。

## 技术栈

- SwiftUI（界面）
- AppKit（菜单栏、Popover）
- CoreAudio / AudioToolbox（系统音频设备与音量控制）
- XCTest + Testing（测试）

## 代码结构

- `SoundController/SoundControllerApp.swift`
- 应用入口
- `SoundController/AppDelegate.swift`
- 菜单栏图标、Popover 生命周期、状态图标更新
- `SoundController/AudioManager.swift`
- 核心音频逻辑（设备枚举、音量读写、应用监听、偏好持久化）
- `SoundController/PopoverContentView.swift`
- 弹出页主容器
- `SoundController/SystemSectionView.swift`
- 系统音频控制区
- `SoundController/ApplicationsSectionView.swift`
- 应用音频控制区
- `SoundController/AddFavoriteSheet.swift`
- 添加关注应用弹窗
- `SoundControllerTests/`
- 单元测试
- `SoundControllerUITests/`
- UI 测试

## 运行方式

1. 用 Xcode 打开工程。
2. 选择 `SoundController` Scheme，运行到 macOS。
3. 在菜单栏点击扬声器图标打开控制面板。

## 测试

- 单元测试：运行 `SoundControllerTests`
- UI 测试：运行 `SoundControllerUITests`
- UI 自动化中通过 `-UITest` 启动参数自动触发状态栏按钮点击（见 `AppDelegate`）

## 已知问题

- `AddFavoriteUITests.swift` 仍包含历史英文文案断言（如 `Add App for Volume Control`、`No apps available to add`），当前 UI 已改为中文，建议同步更新这些断言以避免误报。
- CoreAudio 的 `CFString` 读取位置目前有编译警告（不影响运行），后续可进一步清理为更安全的桥接写法。

## 面向中国用户的文案策略

- UI 可见文案统一使用中文简体。
- 逻辑层兼容历史英文偏好值（`No Redirect` / `System Default`），保证老用户升级后行为一致。

## 后续建议

- 补充 README 中的截图（系统区、应用区、添加应用弹窗）。
- 增加“性能基线”文档（如弹窗打开耗时指标）。
- 增加更多 UI 测试场景（空列表、多应用、应用归并去重）。
