# 轻松频率（EasyFreq）Codex 交接文档

## 2026-11-25 接续结果

本节记录接续开发后的状态。下方第 1 节起保留接手前的诊断和计划，供对照。

- **P0 内存仍待验收。** 导出 PNG 改为点击后按 2 倍渲染，房间位图缓存设为 16 MiB 并在后台或内存警告时清理，移除启动时全量预热及重复的播放器背景。桌面扩展改用缩略素材，各组件仅在自己显示的字段变化时请求刷新。iPhone 17 Pro 模拟器的主程序在不同交互路径中测到最高 117 MB。最终 Release 从床头卡启动共听再打开票根时，两个独立扩展进程的峰值分别为 36 MB、32 MB。多轮测试曾到 40 MB，仍高于本项目 30 MB 目标。上述数字按进程读取，不相加，真机 Jetsam 尚待复测。
- **P1 房间光感。** 背景、窗光和橘子共用时段、天气与壁炉灯状态，并在固定图层上渐变。夜间开关灯已通过模拟器截图对照。[左侧开灯，右侧关灯](artifacts/2026-11-25-simulator/room-lamp.jpg)
- **P2 天气票根。** 共听票根、手账与导出沿用同一份天气和分钟数快照。模拟器从撕票进入手账后可读到“上海 11° 阴天”。导出与票根共用棉纸顶栏、衬线抬头和红陶色主操作。[共听票根](artifacts/2026-11-25-simulator/weather-ticket.png)
- **P3 养成体系。** 保留小鱼干、成长阶段、喂食和皮肤掉落兑换，桌面组件沿用已确定的简化展示。
- **P4 系统界面。** 模拟器已验证灵动岛紧凑、极简、展开和锁屏视图，及暂停、呼噜和推窗直达。床头组件已在桌面验证大时钟、定时提示和从后台开启共听。系统横屏 StandBy 的实际排版仍待确认。本轮仅使用模拟器，主程序和扩展的 Debug、Release 构建均通过。[展开灵动岛](artifacts/2026-11-25-simulator/expanded-island.png) · [桌面床头卡](artifacts/2026-11-25-simulator/bedside-widget.png)

---

> **生成时间**：2026-11-25  
> **适用对象**：接续本仓库开发的 Codex / 工程师  
> **交接原则**：本文档汇总了已完成且实测通过的改动、用户最新明确的产品红线、半成品代码位置，以及按优先级排列的未完成待办事项（含实测内存排查数据与精确代码定位）。

---

## 1. 项目与环境速览

- **工作区根目录**：`/Users/lobleu7/Documents/kimi/tasks/2026-11-17/16-17-07-a2718611/github/EasyFreq-新版首页副本`
- **Xcode 工程与 Targets / Schemes**：
  - 工程文件：`轻松频率.xcodeproj`
  - 主 App Scheme：`轻松频率`（Bundle ID：`com.company.quietflowprototype`）
  - Widget 扩展 Scheme：`CompanionWidgetExtension`（Bundle ID：`com.company.quietflowprototype.CompanionWidget`）
  - 共享 App Group：`group.com.company.quietflowprototype.companion`
- **已验证编译命令（iPhone 17 Pro 模拟器）**：
  ```bash
  xcodebuild -project 轻松频率.xcodeproj -scheme 轻松频率 -destination 'id=1C406059-46D7-4B79-A2B3-145652672C8F' build -quiet
  ```
- **网页交互与视觉原型（参考基线，涉及养成系时以本文第 3 节用户红线为准）**：
  - 生成脚本：`/Users/lobleu7/.gemini/antigravity/brain/fe27bb95-de1f-4ca7-bce4-305fe5ba007c/scratch/build_v2_preview.py`
  - 渲染产物：`/Users/lobleu7/.gemini/antigravity/brain/fe27bb95-de1f-4ca7-bce4-305fe5ba007c/easyfreq_v2_preview.html`
- **构建产物说明**：`轻松频率.xcodeproj/project.pbxproj` 中已正确配置 `CompanionWidget/Info.plist`、`轻松频率/Info.plist`（含 `NSSupportsLiveActivities = true`）及 `CompanionWidgetShared.swift` 的双 Target 成员关系。

---

## 2. 已完成且已验证的工作（请勿回退或破坏）

### 2.1 分享共听记忆导出卡（对齐网页原型）
- **涉及文件**：`轻松频率/RoomExportView.swift`、`轻松频率/RootView.swift`、`轻松频率/RhythmView.swift`
- **完成内容**：
  - 去掉原 `NavigationStack` 标题栏与「带上共听小票与记录」开关卡片，改为三栏顶栏（左「关闭」 · 中衬线「分享共听记忆」 · 右「换一张」），下方居中紧凑胶囊切换「棉纸票根 / 窗景明信片」。
  - 支持「换一张」轮换共听记忆/窗景，副券编号按记录动态生成（`共听纪念 NO.xxx`）。
  - 统一 `ExportRoomCanvasView` 与 `WindowPostcardPosterView` 的房间光影、边缘暗角、木板明信片铜钉挂绳及双层接触影；底部改为整条红陶橘「保存 PNG 图片」`ShareLink` 按钮，外部 Sheet 加上 `.presentationDragIndicator(.visible)`。
- **验证状态**：已在模拟器实测两种卡片切换与「换一张」轮换，布局正确。

### 2.2 iOS 桌面小组件（修复空白图 & 去游戏化）
- **涉及文件**：`轻松频率.xcodeproj/project.pbxproj`、`轻松频率/CompanionWidgetShared.swift`、`CompanionWidget/CompanionWidget.swift`、`轻松频率/SystemIntegration.swift`、`轻松频率/EasyFreqApp.swift`
- **完成内容**：
  - 修复 `CompanionWidgetExtension` 缺失 14 份贴图资源及 `Image("art-room")` / `Image("KittenHero")` 无法读取散装文件的问题，将 `scene_*.png`、`whole_*.png`、`skin_radioOnly.png`、`skin_retroRadio.png`、`KittenSleep.png` 加入扩展包 Resources。
  - `CompanionWidgetShared.swift` 扩展向后兼容的 `CompanionWidgetSnapshot` 字段（`sceneArtworkName`、`wholeCatTextureName`、`hasCompanionRadio`、`whisperLine`、`isSleeping`）并新增 `CompanionWidgetIntentRouter` 与 `ToggleCompanionPlaybackIntent: AudioPlaybackIntent`。
  - `CompanionWidget.swift` 使用 `CGImageSource` 降采样读图、`.contentMarginsDisabled()` 全铺暖羊皮纸/深色背景、衬线「橘子」标题 + 状态点 + 轻语 + 场景名 + 交互式红陶橘播放胶囊（`开始共听` / `暂停` / `播放`），移除小组件上的 `Lv.x` 与计数提示。
  - `EasyFreqApp.swift` 在启动、退后台（`scenePhase == .background`）及播放状态/场景/穿搭变化时向 `CompanionWidgetPublisher` 同步快照并刷新时间线。
- **验证状态**：已在 iPhone 17 Pro 模拟器桌面实际添加 Small 与 Medium 小组件并验证截图，点击 Medium 小组件「开始共听」可直接切换播放状态并实时更新 UI。

### 2.3 声景页筛选胶囊「点不动」修复
- **涉及文件**：`轻松频率/BossArt.swift`、`轻松频率/ScenesFlow.swift`、`轻松频率/DesignSystem.swift`、`轻松频率/RootView.swift`、`轻松频率/RhythmView.swift`、`轻松频率/PetHome.swift`
- **完成内容**：
  - 根因：`BossSceneArt` 内部 `.scaledToFill()` 在 `.clipped()` 后仅裁剪绘制未收敛点击区域，导致下方 `BossSceneCard` 图片点击框溢出盖住上方 5 个筛选胶囊。
  - 已在 `.clipped()` 后统一补充 `.contentShape(Rectangle())` / `.contentShape(artShape)` 并为 5 个筛选胶囊添加 `.contentShape(Capsule())` 与轻触感反馈；同时对全项目同类 `.scaledToFill()` 控件补齐了 `.contentShape(...)`。
- **验证状态**：已在模拟器实测点击「入睡」「季风限定」筛选胶囊正常响应。

---

## 3. 重要产品约束、红线与当前半成品状态

1. **红线 1 — 保留养成系与小鱼干体系（用户明确要求）**
   - 用户明确指示：**「我这个是个养成系的 app，小鱼干什么的我觉得很好」**。
   - **禁止**把 `PetSpaceView.swift` / `PetStore` 中的小鱼干（`fish`）、成长阶段（`PetStage` / `Lv.x`）、投喂/互动道具（`喂猫粮 / 投喂小零食 / 逗猫棒陪玩 / 温柔顺毛`）及皮肤掉落/兑换系统“去游戏化”或删除。
   - 如需优化手账页与「橘子空间」视觉，只能做视觉精致化打磨，**核心养成机制必须完整保留**（桌面小组件和首页主舞台继续保持当前的干净治愈观感即可）。
2. **红线 2 — 本地持久化键与音频目录不可破坏**
   - 保留现有 `UserDefaults` 存储键（`pet.system.v3.pngskins`、`pet.milk.*`、`pet.voice.style`、`quietflow.*`、`companion.widget.snapshot.v1`）以及 `轻松频率/Audio/` 下的音频目录结构。
3. **当前半成品状态提示（重要！）**
   - `轻松频率/PetHome.swift` 第 **77–136 行** 已经提前写入了 `struct RoomAmbientLighting: Equatable`，用于「房间三层同步光感」任务，但**目前尚未被任何视图调用或接入**。请接着在此基础上完成视图接入与丝滑过渡动画，或按实现需要微调该结构体。
   - 本仓库未做 Swift 代码提交隔离，当前工作区直接承载此前所有改动；请勿随意 `git checkout -- .`。

---

## 4. 未完成待办清单（按推荐执行顺序排列）

### P0（高优）：修复真机内存过高被系统强杀（Jetsam OOM）
- **用户反馈现象**：真机 Xcode 调试弹出系统警告：
  `The app "轻松频率" has been killed by the operating system because it is using too much memory.`
- **模拟器实测内存基线（`footprint -p <pid>`，iPhone 17 Pro 模拟器）**：
  - 主 App 冷启动首页空闲：`65 MB`（`peak: 70 MB`，`MALLOC_MEDIUM Reclaimable: 24 MB`）
  - 打开 `RoomExportView`（一次）：`79 MB`（`peak: 87 MB`，`Reclaimable: 39 MB`）
  - 点击 `ShareLink`（「保存 PNG 图片」）：`84 MB`（`peak: 93 MB`，`Reclaimable: 43 MB`）
  - 带预热/切换后再次打开 `RoomExportView` 并点「换一张」：`116 MB`（`peak: 141 MB`，`MALLOC_MEDIUM Reclaimable: 44 MB`）
  - **桌面小组件 `CompanionWidgetExtension`**：`phys_footprint: 34 MB`（**`peak: 37 MB`**）——注意真机 iOS WidgetKit Extension 的 Jetsam 硬限制通常为 **30 MB**，模拟器上已超真机上限！
- **已定位的 6 处具体根因与修复指引**：
  1. **`轻松频率/RoomExportView.swift` 第 81–86、182 行（最高优）**：
     - 问题：`var body` 中同步调用 `renderExportPNG()`，每次视图刷新（打开 Sheet、切卡片模式、点「换一张」）都用 `ImageRenderer` 按 `@3x`（`scale = 3`，即 `1020×1470` 像素）离屏渲染整棵 `poster` 视图树并即时生成 `.pngData()`。
     - 修复：不要在 `body` 里调用 `renderExportPNG()`；改为在 `RoomPosterExport` 的 `DataRepresentation` 闭包中延迟到用户真正点击分享时按需在 `@MainActor` + `autoreleasepool` 里渲染并导出（建议使用 `scale = 2` 即可满足清晰分享图需求且内存减半以上）。
  2. **`轻松频率/PetHome.swift` 第 11–57、300 行（缓存上限与冷启动/退后台清理）**：
     - 问题：`ArtworkImageCache.cache`（`NSCache<NSString, UIImage>`）未设置 `totalCostLimit` / `countLimit` 与对象 cost；`RootView.swift:665` 触发 `prewarmWardrobeAndCatAssets` 一次性预热十余张 `620–720px` 解码位图；`PetHome.swift:300` 的 `bundleArtwork("art-room")` 与 `RoomExportView.swift:380` 未传 `maxPixelSize` 且对未缩放图调用 `.preparingForDisplay()`；App 退后台（`scenePhase == .background`）及收到 `UIApplication.didReceiveMemoryWarningNotification` 时**没有清理任何缓存**（真机测试桌面小组件时主 App 退居后台，更容易因未释放在后台被 Jetsam 强杀）。
     - 修复：给 `ArtworkImageCache.cache` 配置合理的 `totalCostLimit`（例如 24–32 MB）与按解码像素估算的 `cost`；精简启动预热（只预热当前穿戴与当前场景，不再全量预热整套衣橱）；为 `art-room` 传入合适 `maxPixelSize`（如 `960`）；挂画（`28pt`）、票根墙缩略图（`42–46pt`）、房间木窗（`138pt`）使用独立小尺寸 `maxPixelSize`（如 `160–320`）避免与大图共用解码结果；监听 `didReceiveMemoryWarningNotification` 与退后台时机调用 `cache.removeAllObjects()`（可连带清理 `BossArt.swift` 中的静态 `pathCache` / `grainCache`）。
  3. **`轻松频率/RootView.swift` 第 298 行 + `轻松频率/SessionView.swift` 第 98 行（播放页双倍全屏大图）**：
     - 问题：`PlayerOverlayContainer` 在外层已经渲染了 `SessionBackdropView(scene:colorScheme)`（全屏 `portrait: true`, `maxPixelSize: 1080`），传给 `SessionView` 的参数是 `showsBackdrop: false`，但 `SessionView.body` 第 98 行**无视了 `showsBackdrop`**，又渲染了一层全屏 `portrait: true` 的 `BossSceneArt`，导致播放页打开时同时持有两份全屏大图与粒子动画。
     - 修复：尊重 `showsBackdrop`（为 `false` 时不再重复绘制最底层静景图片，或移除 `SessionBackdropView` 统一由一处承载）并控制 `portrait` 降采样上限（如 `960` 足够高清）。
  4. **`轻松频率/SessionView.swift` 第 830–899 行（擦雾 `drawLayer` 离屏缓冲开销）**：
     - 问题：`WindowFogOverlay` 每次手指滑动几乎每帧追加点（上限 260 点），触发全屏 `Canvas` + `context.drawLayer` 离屏混合与父视图刷新。
     - 修复：在手势回调中增加点距阈值节流（例如相邻点距离 `>= 14pt` 才记录，收紧上限如 `140`），并将擦雾图层与手势状态抽成独立子视图以隔离重绘范围。
  5. **`轻松频率/ScienceLibrary.swift` 第 80–89 行（无缓存直接读图）**：
     - 问题：`ScienceImage` 在 `body` 中每次重建直接执行 `UIImage(contentsOfFile:)`，无降采样与缓存。
     - 修复：接入 `ArtworkImageCache` 或独立有上限缩略图加载器进行降采样缓存。
  6. **`CompanionWidget/CompanionWidget.swift` 第 28–47、213–270 行（Widget 内存超标风险）**：
     - 问题：模拟器实测 Widget 峰值 `37 MB`（真机上限 ~`30 MB`）。目前背景按 `maxPixelSize: 320`、猫和音箱按 `240` 解码，且 Small/Medium 视图每次时间线刷新都会重新解码。
     - 修复：按实际渲染尺寸收紧 `maxPixelSize`（Medium 场景 `220`、猫/音箱 `180`；Small 场景 `140`、猫/音箱 `110`），加短期轻缓存或降低不必要的重复缩略图解码，确保真机 Small / Medium / Live Activity 内存压到 `30 MB` 以下。

---

### P1（用户第 1 点）：房间三层同步光感 + 丝滑过渡
- **用户要求**：`1把光感实现一下并且过渡要丝滑`
- **参考标准**：网页原型 `build_v2_preview.py` 第 `2605–2650` 行：
  - 房间背景与前景橘子共用三层同步因子：**时段（晨/午/傍晚/夜） × 窗外天气（雨/雾/雪/晴） × 台灯开关**。
  - 夜间开灯：前景橘子亮度约 `0.78`、暖色 `sepia` 偏移约 `0.10`、饱和度 `1.0`；夜间关灯：前景橘子亮度 `0.64`、饱和度 `0.88`、`sepia 0.02`；傍晚：亮度 `0.90`、`sepia 0.10`；白天受雨/雾/雪环境暗度影响（`0.90 / 0.94 / 0.96 / 1.0`）。
- **代码现状与改动位置**：
  - `轻松频率/PetHome.swift` 第 **77–136 行** 已定义了 `RoomAmbientLighting`（含 `catMultiply`、`catSaturation`、`catBrightness`），**尚未接入**。
  - `轻松频率/PetHome.swift`：
    - `DynamicRoomBackdropView`（约第 262–440 行）：用 `RoomAmbientLighting` 统一计算房间背景亮度/饱和度，并重构 `roomTimeAndWeatherTint`——**不要**用 `if/else` 拆成不同结构的梯度分支硬切（SwiftUI 对不同视图分支切换只会硬跳，无法平滑插值），请改用**固定结构叠层 + `opacity` / 颜色插值**，配合 `.animation(.easeInOut(duration: 0.65), value: lighting)` 与 `isLampOn` 动画，确保开关壁炉暖灯、切换昼夜/天气/声景时过渡丝滑。
    - `CompanionCat2DStageView`（约第 887–1066 行）：接收 `weatherSnapshot: WeatherSnapshot?` 和 `isLampOn: Bool`，构造同一 `RoomAmbientLighting`，在 `MikanWholeCatSprite` 上叠加 `.colorMultiply(lighting.catMultiply)`、`.saturation(lighting.catSaturation)`（不要再额外套不协调的硬 `.brightness`），随台灯/昼夜微调接触影柔和度，并加上 `.animation(.easeInOut(duration: 0.65), value: lighting)`。
  - `轻松频率/RootView.swift` 第 584–590 行：`HomeView` 向 `CompanionCat2DStageView` 透传 `weatherSnapshot: autoWeatherSync ? currentWeatherSnapshot : nil` 与 `isLampOn: player.hearthLayerVolume > 0.05`。

---

### P2（用户第 2 点）：结束共听票根接入实时天气（+ 体验收口）
- **用户要求**：`2票根实时天气加入app`
- **代码现状**：
  - `轻松频率/SessionView.swift` 第 **1467 行**：`SessionTicketSheet.tearAndSaveTicket()` 硬编码了 `weatherSummary: nil`。
  - `轻松频率/RootView.swift` 第 **515 行**：`WeatherService` 目前只在 `HomeView` 内部以 `@StateObject` 持有，`SessionView` / `SessionTicketSheet` 无法访问实时天气。
  - 手账票根墙（`RhythmView.swift:560`）与分享导出卡片（`RoomExportView.swift:225, 648`）其实**都已经写好了 `memory.weatherSummary` 的展示逻辑**，只要票根写入非空的天气摘要即可立即在手账与导出卡中生效。
- **改动指引**：
  1. 将 `WeatherService` 提升到 `EasyFreqApp` 或 `RootView` 顶层（`@StateObject` 单例/共享实例，并通过 `.environmentObject(weather)` 注入 `HomeView`、全屏播放层 `SessionView`、`SessionTicketSheet` 等），避免在页面间重复创建或丢失已拉取的城市天气。
  2. 在 `SessionTicketSheet`（`SessionView.swift:1231–1476`）中读取实时天气：
     - 封装摘要文本，例如 `"\(snap.city) \(Int(snap.temperature.rounded()))° \(snap.description)"`（当未定位或无天气数据时回退为 `nil`）。
     - 在票面日期行（第 1303 行）实时预览中展示该天气摘要，并在 `tearAndSaveTicket()`（第 1467 行）将其写入 `weatherSummary`。
  3. 同步收口用户此前在差异表中圈出的该卡交互细节：`SessionTicketSheet` 若需完全对齐原型，可将系统 `NavigationStack` 标题换成与 `RoomExportView` 一致的自定义衬线抬头，并把撕票后的「返回房间」（`SessionView.swift:1425`）改为「去手账看看」且触发切到 `AppTab.profile`。

---

### P3（用户第 4 点）：补齐灵动岛 Live Activity 与 StandBy 床头夜灯
- **用户要求**：`4灵动岛和app给我做到最开始承诺的`
- **参考标准**：网页原型 `build_v2_preview.py` 第 `221–290, 1415–1455` 行（灵动岛）及第 `2130–2150` 行（StandBy 床头夜灯）。
- **代码现状**：
  - `轻松频率/SystemIntegration.swift` 第 `133–211` 行已定义 `CompanionActivityAttributes`（目前仅含 `trackTitle`、`sceneName`、`remainingSeconds`）及 `LiveActivityManager`；`轻松频率/Info.plist` 已设置 `NSSupportsLiveActivities = true`。
  - 但 `CompanionActivityAttributes` 未被放入双目标共享的 `CompanionWidgetShared.swift`，且 `CompanionWidget/CompanionWidget.swift` 目前只是单个 `CompanionWidget: Widget`，**既未注册 `ActivityConfiguration`（灵动岛 & 锁屏实时活动），也未提供 StandBy 床头夜灯小组件**。
- **落地步骤**：
  1. **共享 Live Activity 模型**：
     - 将 `CompanionActivityAttributes` 从 `SystemIntegration.swift` 挪到 `CompanionWidgetShared.swift`（该文件已同时属于主 App 与 `CompanionWidgetExtension`），在 `ContentState` 中补齐：
       - `sceneArtworkName: String`、`wholeCatTextureName: String?`、`whisperLine: String`、`isPlaying: Bool`、`purrEnabled: Bool`、`timerEndDate: Date?`（用于灵动岛 `Text(timerInterval: ...)` 或原生倒计时显示，避免频繁唤醒更新）
     - 同步更新 `LiveActivityManager.synchronize(...)`：不仅在启动播放时开启，也在暂停/恢复、切换场景、`purrLayerVolume` 开关及定时变更时同步更新（注意用户体验：当用户从播放页面暂停而非「结束共听」时，是否短暂更新灵动岛为暂停态而不是立即 `endCurrentActivity()`，否则灵动岛上的「暂停/继续共听」交互按钮会消失；仅在 `endSession()` 或长时停止后结束 Live Activity 更为合理）。
  2. **补齐 AppIntents 与 Deep Link 交互**：
     - 在 `CompanionWidgetShared.swift` 新增 `ToggleCompanionPurrIntent: AudioPlaybackIntent`（与已有 `ToggleCompanionPlaybackIntent` 对齐，`EasyFreqApp` 内注册回调 `CompanionWidgetIntentRouter.onTogglePurr` 切换 `player.togglePurrLayer()`）。
     - 为主 App 增加轻量 URL Scheme 处理（如在 `Info.plist` 配置 `CFBundleURLTypes` 的 `easyfreq` scheme，或使用支持唤醒的 Intent/Link `easyfreq://open-player`），在 `RootView` / `EasyFreqApp` 用 `.onOpenURL` 收到后直接调用 `openPlayer()` 打开全屏「推窗」播放页。
  3. **升级 `CompanionWidget/CompanionWidget.swift` 为 `WidgetBundle`**：
     - 把 `@main` 放到 `CompanionWidgetBundle: WidgetBundle` 中，同时暴露：
       - `CompanionWidget()`：现有桌面 Small / Medium 小组件（保留并做 P0 降采样优化）。
       - `CompanionLiveActivity()`：`ActivityConfiguration(for: CompanionActivityAttributes.self)`
         - **紧凑态（Compact）**：左侧橘子圆角/圆形小头像 + 场景简称（如「雨夜」「海边」）；右侧暖陶橘三柱音律波动指示。
         - **极简态（Minimal）**：小猫小头像或暖橘音符标。
         - **展开态（Expanded）**：左上圆角小猫与场景图 + 衬线场景名（如「雨夜木屋」）+ 轻语；右上暖杏色 `#EEBA7B` 等宽倒计时；底栏三枚交互按钮——「暂停共听 / 继续共听」（`ToggleCompanionPlaybackIntent`）、「开启呼噜 / 呼噜开启中」（`ToggleCompanionPurrIntent`）、「推窗」（`Link(destination: URL(string: "easyfreq://open-player")!)`）。
         - **锁屏 / 通知横幅态**：统一暖胡桃深色底、暖羊皮纸字色与红陶橘点缀。
       - `CompanionStandByWidget()`（StandBy 床头伴睡夜灯样式）：
         - 支持 `.systemSmall`（苹果 StandBy 模式下会全屏放大两个并排 `.systemSmall` 小组件）或提供专门的 `.supportedFamilies([.systemSmall, .systemMedium])`，并通过 `@Environment(\.widgetRenderingMode)` / `.containerBackground` 适配 StandBy 暗暖床头红夜灯质感（深胡桃暖黑底 `#16100E`、微光柔晕）。
         - 展示系统零功耗自动走时大号衬线时钟（`Text(Date(), style: .time)`）+ 顶行小字「StandBy 床头伴睡 · 轻触呼噜」+ 当前声景与淡出提示 + 右侧/角落微光蜷睡的橘子（`KittenSleep.png`），配合 `ToggleCompanionPurrIntent` 实现轻触切换呼噜或唤醒播放。

---

### P4（未明确要求暂不动，仅作备忘，切勿擅自更改）
以下先前清单中的差异点本次用户**没有要求调整**，如需改动请先向用户确认：
- 首页迷你播放条右侧的「下一首」按钮与副标题前置小圆点；部分猫气泡中的 `♪` 符号；提示条站位高度。
- 声景页顶部的搜索框、底部「全部声音专辑」与「最近播放 / 收藏夹 / 完整记录」三宫格入口；调音台的「单曲循环 / 当前合集」按钮。
- 播放页底栏最左侧播放/暂停圆形按钮，以及长按窗台橘子的扩散波纹环动画。
- 「状态签到」多题自查问卷、「聆听科学」长文库、「设置」页二级列表形态、「这一周的陪伴」右侧 `月历 ›` 入口。

---

## 5. 给 Codex 的推荐验证流程

每完成一个阶段（建议 **P0 → P1 → P2 → P3** 依次推进），请执行以下检查：
1. **编译验证**：
   ```bash
   xcodebuild -project 轻松频率.xcodeproj -scheme 轻松频率 -destination 'id=1C406059-46D7-4B79-A2B3-145652672C8F' build -quiet
   ```
2. **内存与泄漏实测（P0 后必须回归）**：
   - 安装启动至模拟器，依次操作「首页 → 打开播放页并划擦窗雾 → 打开分享导出页（切换棉纸票根/窗景明信片并点『换一张』、点击『保存 PNG 图片』）→ 退回后台」，使用 `footprint -p <APP_PID>` 与 `footprint -p <WIDGET_PID>` 及 `leaks <APP_PID>` 复测。
   - 验收目标：主 App 峰值与常规占用显著下降且缓存随内存警告/退后台可释放；`CompanionWidgetExtension` 物理内存与峰值稳定低于 `30 MB`。
3. **功能与视觉回归**：
   - **P1**：开关壁炉暖灯、切换白天/夜间主题及不同天气模拟下，对比背景与橘子明暗色温变化是否同步且过渡丝滑。
   - **P2**：开始共听并结束撕票，确认票根日期行、`ListeningMemory.weatherSummary`、手账票根墙与导出明信片均显示实时城市天气。
   - **P3**：在支持 Live Activities 的真机/模拟器锁屏与灵动岛上验证紧凑态、展开态按钮交互（「暂停/继续」「呼噜」「推窗」），并在 StandBy 场景/预览验证床头夜灯大时钟与蜷睡橘子显示正常。
