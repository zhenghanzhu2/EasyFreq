# 更新日志

本文件按日期记录 EasyFreq 的开发更新、验证结果和待验收事项。

## 2026-12-01 · 15 种白噪音竖向推子调音台、雨窗 Metal 折射着色器与全量无障碍适配

> 本轮汇总自基线 `d06fa0a`（2026-11-29）之后的本地协作改动（修改时间涵盖 2026-11-30 至 2026-12-02 晨间，其中主要改动集中于 2026-12-01；未提交文件无法从 Git 证明作者，统称为“本轮本地/协作改动”）。经 `git fetch origin` 核对，本地 `main` 与 `origin/main` 无分叉、无未推送提交。

### 新增功能

- **房间调音台彻底重做为 4 列棉纸竖向触感推子台 × 同页原位选音盘**（`SessionView.swift`、`AudioLibrary.swift`、`CalmPlayer.swift`、`BossArt.swift`）：
  - 移除旧雷达图与 3 轨固定水平滑块，改为「音乐 + 3 个可替换白噪音槽」竖向触感推子（`VerticalFaderColumn`），支持刻度线、归零触感吸附、点击百分比一键静音/恢复记忆音量，以及 VoiceOver 可调步进。
  - 新增 `AmbientSoundLibrary`：内置 15 种白噪音（窗外自然：细雨/远雷/海浪/林风/鸟鸣/溪流/虫鸣/风雪；屋内氛围：炉火/写字/铁轨/风铃；橘子与底噪：呼噜/粉红噪/布朗噪），对应 `Audio/RoomAmbience/01 细雨` 至 `16 更多白噪音` 拖入即用目录，并支持根目录平铺文件与自定义子文件夹自动发现；未放实录的条目自动走柔和无缝循环合成音兜底（`AmbientSoundSynthesizer.makeFallbackWAV` 及交叉淡化修缝）。
  - 同页原位切换 4 列圆形莫兰迪选音盘（`AmbientSoundPickerMode`），支持单槽即时替换、3 槽多选管理与各场景推荐标识；切场景时自动按场景默认槽位补齐静音槽，保留正在播放的白噪音；呼噜声移出槽位但仍开启时自动显示「后台呼噜」状态条；房间配方升级为保存 3 槽与后台呼噜状态（兼容旧版 `rain/hearth/purr` 解码），内置配方扩展至 4 套（新增「林间专注」，「清晨放空」调整为「清晨听浪」），自定义配方支持命名、长按重命名与删除。
- **GPU Metal 窗玻璃雨滴折射着色器**（新增 `轻松频率/RainWindowShader.metal`，接入 `BossArt.swift`、`project.pbxproj`、`SessionView.swift`）：
  - 新增 `[[stitchable]] half4 rainWindow` 着色器与 `RainGlassArtwork` 容器，为雨夜木屋、末班电车及实时雨天渲染 3 层视差雨丝、静止挂珠与滑落水痕尾流折射高光，支持 60fps 驱动、暂停时定格、后台或开启「减少动态效果」时自动停用。
- **养成与陪伴闭环增强**（`PetSystem.swift`、`PetSpaceView.swift`、`PetHome.swift`、`RhythmView.swift`、`CompanionPersonalizationView.swift`）：
  - 共听满 3 分钟自动掉落当前库存最少的日常互动道具（`secondsPerCareDrop = 180`），库存为 0 时支持消耗 2 个小鱼干即买即用（`buyAndUseItemWithFish`）；小猫衣橱与橘子空间新增待拆共听礼盒入口及「小鱼干兑换 · 搭配饰品」分区；成年猫房间顶墙新增夜间呼吸星空串灯（`starryStringLights`）。
  - 成就里程碑持久化 `visitedSceneNames` 与 `hasEverRecordedMemory`，修复记录滚动截断导致里程碑回退；`ListeningRecord` 新增 `sceneName` 字段记录实际窗景名。
  - 热牛奶弹窗（`WarmMilkRitualSheet`）对齐免费本地体验版，移除模拟支付价签（¥18 / ¥68），改为本地直接常留热奶瓷杯；跨天自动重置每日热牛奶仪式状态（`refreshDailyRitualState`）。

### 界面与无障碍优化

- **全面接入动态字体（Dynamic Type）与 AX3 辅助大字号防截断**（`DesignSystem.swift`、`RhythmView.swift`、`ScenesFlow.swift`、`PetSpaceView.swift`、`OnboardingView.swift`、`SessionView.swift`、`ListeningJournalView.swift`、`Sheets.swift`、`ScienceLibrary.swift`）：
  - `Font.display` 改为基于 `NotoSerifSC-*` PostScript 名配合 `relativeTo` 随系统动态字体缩放，`Font.bodyFont` 改为映射语义 `Font.TextStyle`；科普文章正文字号经 `UIFontMetrics` 叠加系统缩放，并在顶部菜单新增「减小/增大字号」与预设档位。
  - 「我和橘子」名片、最近小票、周统计顶栏、状态签到/聆听科学双列卡、「声景」配方卡/窗景卡/快捷入口、「橘子空间」名片/成长卡/互动网格、「开场绘本」试听栏与场景标签条、「切换音乐」专辑头图卡、小猫衣橱网格均按 `dynamicTypeSize.isAccessibilitySize` 自动切换纵向排布与放开截断；海报与邮戳固定 `.large` 字号防止导出构图撑破。
- **触控热区、VoiceOver 与 Reduce Motion 补齐**：
  - 统一将关键按钮、胶囊、月历切月、搜索清空、窗台摆件/挂件/拉绳、底部播控与小票操作补足至少 44 × 44 pt 触控热区；整理背景图、纯装饰图标与卡片重复按钮的 `.accessibilityHidden(true)`、`.isSelected` 选中语义与合并标签；全屏播放页与开场绘本覆盖时对底层 Tab 树隐藏无障碍并标注 `.isModal`，窗台橘子新增「感受掌心心跳」VoiceOver 自定义操作。
  - 补全周视图、窗边小记、热牛奶仪式、明信片导出、主题切换、筛选切换、播放页禅模式/擦雾/台灯/猫咪交互、小组件波形及房间唱机/灯罩的 `accessibilityReduceMotion` 支持。
- **对比度、外观同步与用户文案修正**：
  - 加深浅色模式 `Palette.muted`（`#746253`）与绘本 `mutedInk`/`stampInk`，多处主按钮与选中态改用 `Palette.paperButtonFill`/`paperButtonInk` 提升浅色模式可读性；修复周视图夜间未共听虚线圆环可见度。
  - 通过 `WindowAppearanceSync` 与 `overrideUserInterfaceStyle` 在 `UIWindow` 层统一应用主题外观，移除各 Sheet 零散 `.preferredColorScheme` 覆盖；实体底栏改用单主滚动视图 `SolidBarScrollObserver` 注入与无 Home 指示条设备安全区适配；修复首页顶部通知胶囊（`homeNotice`）展示与自动淡出。
  - 文案对齐：「场景」专辑页标题改为「全部专辑」并移除英文眉标，单曲板块提示、科普离线空状态、明信片导出按钮（「导出纪念明信片」「分享或保存图片」）、月历分钟缩写（「分」）、成长解锁场景名（「冬日雪屋 / 深夜电车」）、最常待的地方（改用窗景名）、设置页版本号改为动态读取 `CFBundleShortVersionString`、辅助功能设置跳转说明及科普 `science.json` 全文标点与标题层级统一润色。

### 播放、声景与天气

- **音频会话与播放健壮性**（`CalmPlayer.swift`、`StreamPlayback.swift`、`OnboardingView.swift`）：
  - 新增 `AudioSessionActivator` actor 将 `AVAudioSession` 配置与激活移出主线程，避免主线程卡顿风险；开场绘本试听同步改为异步激活并在翻页或开始试听时自动停止冲突播放。
  - 完善来电/Siri 中断恢复（遵循 `.shouldResume`）、拔出耳机（`.oldDeviceUnavailable`）自动暂停及媒体服务重置处理；修复定时到期时保留调光与累计时长供唤醒后撕票、切歌保持淡出比例、清除收藏回落当前专辑、锁屏播放速率与进度同步、串流精确 seek（零容差）与夏令时日界线 `startOfDay` 连续天数计算。
- **天气与定位隐私体验**（`ContextEngine.swift`、`RoomDetails.swift`、`RootView.swift`）：
  - 首次进入首页自动刷新不再主动弹出系统定位授权框（`.notDetermined` 仅 `userInitiated == true` 时请求）；新增 3 小时缓存有效期、30 分钟过期刷新判断、5 分钟失败冷却、定位拒绝清缓存及 15 秒授权超时保护。
  - 窗外天气弹窗新增手动刷新按钮、加载态、更新时间显示，返回前台自动重试失败/未授权状态。

### 猫咪与房间

- **消除开关台灯与姿势切换闪烁**（`PetHome.swift`、`SessionView.swift`）：
  - 移除 `PlusLighterCrossfadeTransition` 与 `WindowsillLitCatView`、`CompanionCat2DStageView` 外层条件 `.mask`/`compositingGroup` 切换，改为恒定视图树配合 `.opacity` 平滑过渡；收音机与鼠尾草耳机播放声波改为独立分层并禁止隐式动画抖动。
  - 房间与播放页长按摸猫改用 `DragGesture` + `@GestureState` 防止手势被中断后状态残留；触感反馈 `HapticFeedback` 全面遵循 `quietflow.haptics` 开关；「安静陪伴」说话风格下屏蔽闲聊与欢迎气泡；开灯/关灯休息态轻拍仅给柔和回应不强行吵醒；`RoomDetails.swift` 优化窗台摆件、挂件与窗帘拉绳位置。
- **导出海报与弹窗防冲突**（`RoomExportView.swift`、`SessionView.swift`、`PetSpaceView.swift`、`RhythmView.swift`）：
  - 多处并行 `.sheet(isPresented:)` 合并为单一 `.sheet(item:)` 消除弹窗抢占；导出海报新增默认文件名 `轻松频率-<声景名>.png`、单张回忆也可在 6 大窗景间循环「换一张」、明信片高度按容器自适应比例。

### 小组件、灵动岛与系统集成

- **桌面组件、床头夜灯与灵动岛重构**（`CompanionWidget/CompanionWidget.swift`、`CompanionWidgetShared.swift`、`EasyFreqApp.swift`、`SystemIntegration.swift`）：
  - `EasyFreqApp` 抽出共享 `AppSessionContainer` 并经 `AppDependencyManager` 注入 `CompanionWidgetActionBridge`，使桌面组件、灵动岛与快捷指令（`AudioPlaybackIntent`）在冷启动或后台唤醒时稳定等待音频加载并同步刷新状态；快捷指令补齐 `snow`/`tram` 两个窗景。
  - 小组件时间线按定时结束时刻与 6:00/22:00 作息分界线生成准确条目，到期自动切回休息态；小/中组件按容器高度自适应尺寸、补齐点击直达播放器 `widgetURL`；灵动岛紧凑波形改为 `CompactWaveformIcon`（遵循 Reduce Motion）并自动清理多余重复 Live Activity；床头夜灯按钮区限定为底部 44pt 呼噜控制栏。

### 内容与工程

- `轻松频率/Info.plist`：移除未使用的麦克风与语音识别权限声明，新增 `NSPhotoLibraryAddUsageDescription`（保存共听票根与窗景明信片到相册）。
- `轻松频率/Audio/README.md` 与 `Audio/RoomAmbience/01 细雨`–`16 更多白噪音/.gitkeep`：建立 16 个白噪音拖拽目录占位与说明；实录音频（11 个 `.m4a` 与 `13 呼噜/猫咪打呼噜.mp3`）随 Releases 完整包分发。
- `轻松频率/AudioFormatSelfTest.swift`：自检扫描自动过滤隐藏文件与 `.md`/`.txt`/`.json` 说明文件。
- `轻松频率/Science/science.json`：全量校对 5 篇科普文章的中英文标点、引号、空格与标题层级（共 216 行修订）。

### 关键文件

- 新增：`轻松频率/RainWindowShader.metal`、`轻松频率/Audio/RoomAmbience/01 细雨/.gitkeep`–`16 更多白噪音/.gitkeep`（16 个目录占位）。
- 修改：`SessionView.swift`（±1783 行，竖向推子调音台、原位选音盘、窗台光效防闪烁与无障碍）、`CalmPlayer.swift`（±1208 行，3 槽白噪音引擎、异步音频会话、中断/耳机路由与合成兜底）、`PetHome.swift`（±773 行）、`RhythmView.swift`（±750 行）、`RootView.swift`（±533 行）、`ScenesFlow.swift`（±399 行）、`AudioLibrary.swift`（±344 行）、`CompanionWidget/CompanionWidget.swift`（±338 行）、`PetSpaceView.swift`（±283 行）、`OnboardingView.swift`（±260 行）、`DesignSystem.swift`（±224 行）、`Science/science.json`（±216 行）、`Sheets.swift`（±189 行）、`EasyFreqApp.swift`（±165 行）、`ScienceLibrary.swift`（±151 行）、`BossArt.swift`（±137 行）、`RoomExportView.swift`（±135 行）、`RoomDetails.swift`（±131 行）、`PetSystem.swift`（±128 行）、`ContextEngine.swift`（±126 行）、`SystemIntegration.swift`、`ListeningJournalView.swift`、`SettingsFeatures.swift`、`CompanionPersonalizationView.swift`、`CompanionWidgetShared.swift`、`Audio/README.md`、`StreamPlayback.swift`、`AppData.swift`、`AudioFormatSelfTest.swift`、`Info.plist`、`轻松频率.xcodeproj/project.pbxproj`。
- 完整包更新：发布 GitHub Release `v0.3.0-preview`，上传 `EasyFreq-2026-12-02-Full.zip` 与 `.sha256`（含压缩后的主曲库 `.m4a`/`.mp3` 与 12 个新增 `RoomAmbience` 实录音频），同步更新 `README.md` 下载指引。

### 待确认

- 本轮提交未对 App 源码作任何修改或重新编译；虽本地留有 `artifacts/2026-12-01-ui-accessibility/` 昨夜验证截图，但 `SessionView.swift` 与 `PetSpaceView.swift` 在 2026-12-02 09:47 仍有最新编辑，建议在支持 iOS 26 SDK 的 Xcode 模拟器中复测完整编译、调音台多轨混音、雨窗 Metal 着色器帧率、小组件冷启动意图及 AX3 大字号排版。
- 命名细微差异（未改动源码，留待后续确认）：`PetSystem.swift` 已将阶段文案中的场景名统一为「冬日雪屋 / 深夜电车」，但 `SystemIntegration.swift` 的 `SoundscapeShortcut` 快捷指令枚举显示名仍为「炉火雪夜 / 末班电车」。
- 本轮新完整包 `EasyFreq-2026-12-02-Full.zip` 中，主曲库音频为 11-27 压缩版 `.m4a`（原无损备份保留在本地 `AudioLosslessBackup/`），且工作区 `轻松频率/FormatChecks/` 当前仅含 `README.md`、不包含 11-25 旧包内的格式检查音频样本。

### 本轮跳过项

- 按约定取消暂存并跳过 12 个 `Audio/RoomAmbience/` 音频文件（11 个已转为 `.m4a` 并删除的 `.wav` 残余索引项 + 1 个受 `.gitignore` 忽略的 `猫咪打呼噜.mp3`；磁盘文件保持不动，并已全部打入 Releases 完整包）。
- 本地临时文件与验证工件保持未提交：`artifacts/`（含新增 `2026-12-01-ui-accessibility/` 等 22 组截图与 JSON）、`修改要求.txt`、`preview-home*.png`、`preview_6_skins_sheet.png`、`image.png`、`新版PNG贴图首页实机截图.png`、`新版首页实机截图.png`，以及被 `.gitignore` 忽略的 `AudioLosslessBackup/` 和 `.ios-build/`。
- 同步时本地提交基线：`d06fa0a`（本轮新增提交仅一条同步提交并打标 `v0.3.0-preview`）。

## 2026-11-29 · 雨声环境音忽略规则白名单保护

> 本轮同步内容较少：经 `git fetch origin main` 核对，本地分支与 origin/main 无分叉、无未推送提交，基线为 972753f（2026-11-27 第二轮同步提交）。工作树中唯一可同步的已跟踪文件改动为 `.gitignore` 一行白名单规则（未提交文件无法从 Git 证明作者，统称为“本轮本地/Antigravity 协作改动”）。本轮无源码、资源或工程配置的实质性改动。

### 修复

- `.gitignore` 新增 `!轻松频率/Audio/RoomAmbience/quiet-window-rain.wav` 白名单规则，避免房间雨声环境音被 `*.wav` 忽略规则覆盖。该音频文件已被 Git 跟踪，本规则为防御性保护，防止后续清理或工具批量操作时被误忽略。

### 关键文件

- 修改：`.gitignore`（+1 行白名单规则）。

### 待确认

- 本轮无源码级改动，无需构建回归；仅确认 `.gitignore` 白名单规则的意图与实际一致。

### 本轮跳过项

- `artifacts/` 下 21 组预览截图与 JSON 设计工件、`preview-home*.png`、`preview_6_skins_sheet.png`、`image.png` 及两张“新版首页实机截图.png”均按约定视为临时预览图，保留在本地、未提交。
- 同步时本地提交范围：972753f..（本轮新增提交仅一条“同步 2026-11-29 每日改动与更新日志”）。

## 2026-11-27（第二轮）· “切换音乐”专辑化改版与窗台灯光物理光感重做

> 本轮全部为本地工作树中未提交的协作改动（作者未从 Git 可考，统称为“本轮本地/Antigravity 协作改动”），本地分支与 origin/main 无分叉，基线为 dbd5f15（即今日早些时候的同步提交）。

### 新增功能

- “切换音乐”面板整体重做：顶部新增横向专辑标签条（收藏 + 睡眠、专注、深度放松、雨声四张专辑），下方为专辑头图卡片（封面、曲数、播放模式菜单）与细分隔线曲目列表；当前曲目以波形标识，每行内嵌红心可直接收藏/取消收藏；收藏为空时给出引导状态。
- 收藏成为独立播放来源：新增 `PlaybackSource`（专辑/收藏/串流）与 `playFavorites`，从收藏点歌会组成独立队列连播；在收藏播放中取消收藏会实时收缩队列，删空后自动回落到当前曲目所在专辑。
- 智能播放模式：默认改为“专辑循环”（原“列表循环”更名），雨声专辑默认“单曲循环”；用户手动选过播放模式后优先保留其选择，不被来源切换覆盖。
- 新增共用视觉组件 `WindowsillTableLampView`（和纸窗台台灯）与 `WindowsillLitCatView`（低角度受光、逆光金边、顺光投影猫），全屏播放页与导出明信片共用同一套物理光感。

### 界面与交互

- “板块”文案统一为“专辑”（首页入口、专辑页、播放按钮、无障碍标签）。
- 房间调音台的合集入口改为显示当前专辑名与曲数；播放模式菜单支持按来源展示解析后的模式。
- 窗台台灯重做为实物风格：移除“台灯已开/关”悬浮胶囊标签，点击台灯改为给出橘子轻语反馈，保留无障碍开关语义。

### 播放与声景

- 播放页与房间多处光照改为按天色/调光连续插值（`skyDarkMix`、`windowLampIntensity` 等），拖动调光拉杆时顶部文字、遮罩与家具不再硬跳。
- 深空场景默认不起窗雾；窗帘拉点位置修正为跟随帘宽；窗台蜡烛不再随风剧烈摆动，仅保留热对流轻晃；太空与电车场景隐藏窗台摆件与晴天娃娃。
- 房间底图白昼烤死的日照光斑按时段/天气压制，夜晚与雨雪天地板光感与天空一致；地面投影方向统一（白天受天光向右、夜晚开台灯向左下）。
- 夜间房间橘子新增来自右上隔板台灯的耳廓与肩背暖金轮廓光；毛线球、发条老鼠与橘子的投影均随主光源方向偏移。

### 猫咪与房间

- 橘子的同伴摆件（如收音机）与身体分层渲染，消除半透明投影边缘的泛白光晕；睡觉姿势的收音机增加贴地阴影。
- 眨眼动画遮罩参数化并与整猫穿搭贴图兼容；睡眠与进食姿势贴图做饱和度/亮度和谐化；皮肤贴纸去除附加投影与压暗，配合本轮更新的 6 张皮肤贴图与眨眼图。
- 场景插画加载占位色按场景区分，多处插画由延迟加载改为首帧直接渲染。

### 其他

- 新增 3 个 DEBUG 启动参数便于回归测试：`-debugOpenPlayerSheet`（直达播放器/曲库面板）、`-debugSeedFavorites`（预置收藏）、`-debugMusicTab`（指定曲库标签页）。
- 导出明信片改用播放页窗台台灯状态（与房间台灯解耦），关灯导出时无残余橙斑。
- 新增项目文档 `本周版本更新日志-2026-11-27.md`，汇总 11 月 23—27 日版本内容、验证情况与发布前待收口事项。

### 关键文件

- 修改：`SessionView.swift`（约 1188 行变动，选曲面板与窗台光感）、`PetHome.swift`（约 300 行，光照与橘子渲染）、`CalmPlayer.swift`（播放来源与智能模式）、`RoomExportView.swift`（明信片共用光感组件）、`AudioLibrary.swift`、`ScenesFlow.swift`、`RootView.swift`、`RoomDetails.swift`。
- 资源：`Artwork/Skins/` 6 张皮肤贴图、`Artwork/Cats/Mikan/Poses/KittenHeroBlink.png` 更新。
- 新增：`本周版本更新日志-2026-11-27.md`。

### 待确认

- 本轮改动未经编译与模拟器验证，建议构建后重点回归：各专辑队列与收藏连播、播放模式持久化、收藏为空回落、日夜外观及导出明信片。
- 默认播放模式由“顺序播放”改为“专辑循环”，对老用户已有习惯的感知影响待确认。
- `.gitignore` 的 quiet-window-rain.wav 白名单规则与 `artifacts/` 预览截图、根目录预览图仍按约定保留在本地、未提交。

## 2026-11-27 · 三幕绘本开场引导、助眠调光拉杆与启动提速

> 本轮全部为本地工作树中未提交的协作改动（作者未从 Git 可考，统称为“本轮本地/Antigravity 协作改动”），本地分支与 origin/main 无分叉，基线为 633a4a5。

### 新增功能

- 新增首次启动“棉纸绘本”开场引导（新文件 `OnboardingView.swift`，约 920 行）：三幕画册（初见橘子 → 推开声景窗试听 → 共听票根），双纸材日夜主题、纸纹与邮戳细节，试听使用独立播放器、不占用主播放会话；完成后自动进入所选场景并开始共听，支持跳过。
- 设置页新增“开场绘本”入口，可随时重看三幕介绍（重看模式不改动播放状态）。
- 全屏共听页新增窗边助眠调光细线拉杆：按亮度分档（DimmerTier）联动暖夜色遮罩与文字，与“一起关灯”仪式共用渐暗动画；新增会话级手动亮度覆盖（`sessionBrightnessOverride`），结束共听后还原默认昼夜照明。

### 界面与交互

- 引导展示期间首页暂缓天气请求与房间动画，退出引导后恢复。
- 设置页与手账内设置面板改为跟随当前外观呈现，避免主题切换时闪变。

### 播放与声景

- 启动提速：音频会话激活与首轨解码推迟到首帧渲染后（约 350 ms），启动时不再同步配置音频会话；播放时再按需激活。
- 音频尚未就绪时点击播放会自动重新加载当前曲目，不再只提示错误。
- 曲库格式识别优化：内置扩展名走快速路径，减少目录扫描时的 UTType 查询；自检脚本兼容 sleep2 的 wav/m4a 两种格式。

### 猫咪与房间

- 橘子新增自然眨眼：KittenHeroBlink 贴图搭配眼部遮罩的短促眨眼动画；得意表情（KittenHeroSmug）在动画模式下的位置与缩放微调；头部/身体通过颈部渐变遮罩衔接，姿势切换更平顺。

### 关键文件

- 新增：`轻松频率/OnboardingView.swift`。
- 修改：`SessionView.swift`（约 370 行变动，调光与关灯仪式）、`PetHome.swift`（约 130 行，眨眼与姿势衔接）、`RootView.swift`、`Sheets.swift`、`CalmPlayer.swift`、`DesignSystem.swift`（标题字体改用单一可变字重描述符）、`AudioLibrary.swift`、`AudioFormatSelfTest.swift`、`RhythmView.swift`、`轻松频率.xcodeproj/project.pbxproj`。

### 待确认

- 本轮改动未经编译与模拟器验证，建议构建后确认引导流程、试听隔离与调光交互无误。
- `.gitignore` 的白名单规则（放行 quiet-window-rain.wav）仍按约定保留在本地、未提交。

## 2026-11-26 · 房间可交互玩具、液态玻璃导航与窗外细雨音源

> 本轮全部为本地工作树中未提交的协作改动（作者未从 Git 可考，统称为“本轮本地/Antigravity 协作改动”），本地分支与 origin/main 无分叉，基线为 3c75c37。

### 新增功能

- 房间新增可交互小物件：毛线球可拖拽甩动、发条老鼠会弹跳并调头（新资源 `Artwork/Props/prop_yarnBall.png`、`prop_toyMouse.png`），唱片机和吊灯支持拉绳触发；橘子会对玩具做出动作回应与想法气泡。
- 新增新文件 `RoomDetails.swift`：摆动动画（`RoomSwing`）与窗户细节（`RoomWindowDetails`，含可拉动窗帘、窗台刮雾擦拭交互）。
- 天气数据新增风速（`wind_speed_10m`），窗帘与窗户氛围可随风速摆动。
- 新增合成房间音效 `RoomSound`（唱针、调谐、风铃三种短音效）。
- 新增房间背景图 `Artwork/Scenes/art-room-clean.jpg`。
- 窗外细雨改用专用音源 `Audio/RoomAmbience/quiet-window-rain.wav`（独立目录、不进入声景曲库扫描；雨夜场景优先使用该音源）。

### 界面与交互

- 底部导航重写为 `AppTab` 外壳（`RootView.swift`）：支持液态玻璃 tab 栏（新增 `LiquidGlassSettings`，可开关并调节强度）与实体底栏两套方案，实体底栏随内容滚动折叠；新增 `MiniPlayerBar` 迷你播放条。
- 主题新增“夜间光照”判断（`AppTheme.usesNightLighting` 并注入环境值），跟随系统主题时按当地时间判定夜晚。
- 设计系统新增 `CurrentTrackChip`；设置页（`Sheets.swift`）新增液态玻璃开关与强度项。
- 灵动岛 / 锁屏实时活动优化：标题优先显示曲目名、暂停时明确标注“已暂停”，按钮文案改为“关闭呼噜”“回到窗台”，并补充无障碍合并标签与自适应缩放。

### 播放与声景

- 播放模式默认改为顺序播放并持久化记忆（`UserDefaults`），移除旧的循环切换入口。
- 氛围叠音台调整：细雨层音量系数下调、改用专用雨声素材（移除合成雨声兜底）；壁炉层默认关闭、默认房间配方改为“自定义”。
- 新增“房间外大厅态”（`setLobbyPlayback`）：不在房间时自动暂停氛围叠音层。
- 曲目自然结束时尊重定时停止；单曲队列下“全部循环”按单曲循环处理。

### 猫咪与房间

- `PetHome.swift` 大改（约 1300 行变动）：坐姿贴图的头部位姿与偏移修正、地板玩具系统、橘子对玩具的回应（临时姿势＋气泡）、心跳音效、闲置想法气泡、房间灯光随台灯/作息的休息逻辑。
- 贴图更新：Mikan 全套 8 张姿势图重绘，5 件整猫穿搭（Skins）与小组件缩略图同步替换。

### 修复与清理

- 小组件计时器布局修正：暂停状态展示、字号与宽度自适应。
- 清理 `PlaybackMode.next` 与合成雨声兜底逻辑。
- 新增协作说明文档 `AGENTS.md`。

### 关键文件

- 新增：`轻松频率/RoomDetails.swift`、`Artwork/Props/`（2 张玩具贴图）、`Artwork/Scenes/art-room-clean.jpg`、`Audio/RoomAmbience/quiet-window-rain.wav`、`AGENTS.md`。
- 修改：`RootView.swift`、`PetHome.swift`、`SessionView.swift`、`CalmPlayer.swift`、`DesignSystem.swift`、`Sheets.swift`、`EasyFreqApp.swift`、`ContextEngine.swift`、`AudioLibrary.swift`、`BossArt.swift`、`CompanionWidget/CompanionWidget.swift`、`轻松频率.xcodeproj/project.pbxproj`，以及 Mikan 姿势图、Skins 与小组件缩略图（PNG）。

### 待确认

- 本轮改动未经编译与模拟器验证，建议构建确认无误。
- `.gitignore` 有一处本轮新增的白名单规则（放行上述 wav），按约定本次不纳入提交，保留在本地工作树。

## 2026-11-25 · 房间光感、共听票根与灵动岛

### 新增与调整

- 房间背景、窗光和橘子共用时段、天气与壁炉灯状态，切换时同步调整明暗和色温。
- 共听票根接入实时城市天气，撕票后可直达手账。票根、手账和导出共用同一份天气与共听时长。棉纸票根和窗景明信片支持换图、动态编号及 PNG 导出。
- 新增灵动岛紧凑、极简和展开视图，以及锁屏实时活动。支持暂停和继续共听、切换呼噜，以及「推窗」直达播放器。
- 新增床头伴睡夜灯组件，显示大时钟和定时提示，轻触可在后台开始共听。小尺寸和中尺寸桌面组件补齐场景与橘猫穿搭图。
- 保留小鱼干、成长等级、日常喂食和皮肤掉落兑换（皮肤掉落约每 15 分钟一件，小鱼干日上限由 50 调整为 60）。
- 播放内核支持主轨串流（`StreamPlayback.swift`），雨声、壁炉、呼噜为独立分层，可分别开关和调音量，无需音频素材即可合成。
- 新增本地云播演示：声景页「云端曲库」经本机回环地址从 Mac 按需串流（`scripts/serve_audio.py`、`启动本地曲库.command`），仅模拟器显示。
- 新增橘子说话风格选择（安静陪伴／温柔鼓励／轻松活泼）。

### 修复与性能

- 修复声景页筛选胶囊的点击命中问题。
- 将 PNG 渲染推迟到导出时执行，为房间位图缓存设定 16 MiB 上限，移除启动全量预热和播放器重复的全屏背景。小组件使用缩略素材，仅在展示字段变化时刷新。

### 数据与养成修复

- 手动保存的票根单独归档（升级自动迁移，保留日期、天气、备注与编号），不再与自动生成的最近回忆共用数量上限；自动回忆单独保留最近 12 条。
- 月历可按日期与声景找到单独保存的票根，清理播放明细后不再显示空白。
- 周统计按播放明细计时；新票根按本次实际播放时间计时（暂停、缓冲、拖动进度不计入，跨曲累计），修复同一段聆听在撕票后被重复计时的问题。
- 共听成长与皮肤掉落改为按新增播放时间累计，修复记录滚出最近 200 条后成长停滞、以及长时间开 App 沿用前一天小鱼干额度的问题。
- 床头台灯改用独立的本机设置，不再连带改变壁炉声音量；房间、播放器和导出的灯光读取同一设置。

### 清理与工程

- 下线旧的三维与写实预渲染猫咪管线：删除 CatCompanion 整套代码与写实 kitten 视频、CatAvatar3DView、PetRoom、SetupFlows、SongSongView、AmbientVisuals、旧左右走路序列帧、PetBegging—PetWink 表情包图片和四张旧场景插画。当前首页改用 Artwork/Cats/Mikan/Poses 二维姿势贴图与 Artwork/Skins 整猫穿搭。
- 新增小组件扩展工程 CompanionWidget（灵动岛、锁屏实时活动、桌面组件与床头夜灯）；主 App 新增 App Groups、实时活动能力、自定义 URL scheme `easyfreq` 与内置 Noto Serif SC 字体。
- 工程与文档同步：README 重写为 11 月 25 日模拟器预览版说明，资产契约与 3D 骨架预留文档标注旧资产清理情况，新增本地云播核查、本周更新日志与 Codex 交接文档。

### 关键文件

- 新增：`CompanionWidget/`；`轻松频率/` 下 SystemIntegration、StreamPlayback、RoomExportView、ListeningJournalView、CompanionPersonalizationView、CompanionWidgetShared、DemoMusicLibrary.swift；`轻松频率.entitlements`；`Fonts/`、`Artwork/Skins/`、`Artwork/Scenes/scene_*.png`；`scripts/serve_audio.py`、`scripts/generate_painterly_skins.swift`、`启动本地曲库.command`。
- 删除：`轻松频率/CatCompanion/`（含 Assets/Photoreal）、CatAvatar3DView.swift、PetRoom.swift、SetupFlows.swift、SongSongView.swift、AmbientVisuals.swift、旧走路帧与 Pet* 图片；`scripts/check_cat_grounding.py`。
- 大改：PetHome、PetSystem、PetSpaceView、RootView、SessionView、RhythmView、ScenesFlow、Sheets、ContextEngine、CalmPlayer、DesignSystem、project.pbxproj、Info.plist。

### 同步说明

- 本轮本地改动已于 2026-11-26 推送至 GitHub：因远程历史曾被网页端重建、与本地无共同祖先，采用本地 main 覆盖远程，原远程历史与旧三维资产归档于 `archive/2026-11-25-web-upload` 分支，可随时查阅。

### 验证与待验收

- 本地 iPhone 17 Pro 模拟器 Debug 和 Release 构建通过。已验证房间灯光联动、天气票根存入手账、PNG 导出、灵动岛和锁屏视图，以及在桌面轻触床头卡启动共听。
- 内存优化尚未通过验收。主程序模拟器峰值最高为 117 MB。最终 Release 复测中，两个独立小组件进程分别达到 36 MB 和 32 MB，高于项目的 30 MB 目标。真机 Jetsam 和系统横屏 StandBy 的实际排版仍待验证。

## 2026-11-10 · 场景体系对齐老板版（免选择 + 专辑板块）

### 新增

- 场景页上半部分改为老板版四个声音场景：雨夜木屋、清晨海边、林间书桌、深空静舱，配筛选（全部／情绪／睡眠／专注）。
- 四幅场景插画逐像素移植为 SwiftUI 实时绘制，并带原生动效：雨丝下落、浪潮漂移、萤火虫明暗、星轨旋转。
- 场景卡点开即播放对应板块声音，不需要选歌，符合"不让用户做选择"的产品方向。
- 场景页最下方新增「专辑」板块：原有文件夹分类（睡眠／专注／深度放松／雨声／其他）全部保留，搜索也移入该板块。

### 调整

- 首页「此刻声场」改为显示老板版场景名（雨夜木屋／清晨海边等）。
- 播放页大视觉区改用同款场景插画，按曲目所属板块自动匹配（睡眠→深空静舱、专注→林间书桌、深度放松→清晨海边、雨声→雨夜木屋）。

### 已验证

- 编译通过，已在 iPhone 17 模拟器逐页截图核对首页、场景页四张插画、专辑板块与播放页。

## 2026-11-10 · 全面采用新版 UI 设计系统（老板版）

### 新增

- 按新版设计系统整体重做界面：森林绿深色底、奶油色主文字、鼠尾草绿点缀、宋体衬线大标题，全 App 统一视觉语言。
- 首页全新「此刻」页：品牌栏、心情选择器（松一松／准备入睡／专心一会儿／只是陪陪我）、双光晕呼吸「频率球」、随心情变化文案的主按钮，以及今日推荐、换个声音场景文字链。
- 底部导航改为悬浮胶囊样式（深橄榄底＋模糊），三页签「此刻／场景／节奏」，并保留迷你播放条。
- 场景页改为「筛选 chips ＋ 场景卡片」排版，卡片含曲目数 pill、进入板块 pill、英文小字与收藏心形。
- 新增「睡前降落」流程：横幅、三步引导、时长选择、雨声开关、脑内待办抽屉（保存于本地）。
- 新增「专注空间」流程：同心圆视觉、时长选择与背景声场。
- 会话播放页全新排版：大视觉区、可拖动进度条、快捷口令、声场调整展开卡、定时 chips（持续／8／15／30／45 分钟）、结束陪伴后的反馈弹窗。
- 节奏页改为数据面板：本周聆听柱状图、偏好分布、最近停靠、连续聆听天数，以及签到、聆听科学、最近／收藏／完整记录与设置入口。

### 保留（功能不缩水）

- 搜索、板块曲库层级、上一首／下一首切歌、当前合集选曲、单曲／列表／顺序循环、定时关闭、收藏、签到、聆听科学、设置全部保留。
- 「浅色／暗夜／跟随系统」三种外观继续可用，新配色在两种模式下均做了对比度适配。
- 迷你播放条、今日推荐动态轮换、本地文件夹曲库识别等既有能力不变。

### 已验证

- 工程编译通过（BUILD SUCCEEDED），已在 iPhone 17 模拟器逐页截图核对首页、场景、板块曲库、会话页（含定时与结束反馈）、睡前降落、专注空间、节奏页及浅色模式。

### 已知差异

- 老板版的四幅 SVG 场景插画（雨夜木屋／清晨海边／林间书桌／深空静舱）暂以渐变＋图标＋光斑的自制视觉代替，后续可生成插画替换。
- 模拟器中个别音频 fixture 缺失导致示例曲目弹「找不到音频文件」，属数据问题，与本次改版无关；真机或完整资源包无此问题。

## 2026-11-06 · 曲库、视觉与完整播放体验

### 新增

- 将「浅色／暗夜／跟随系统」加入外观设置。
- 扩充设置页：聆听提醒、离线内容、辅助功能、我的数据、支持信息与官网入口。
- 从轻松频率网站整理「聆听科学」内容，提供 10 篇可离线阅读的文章，支持分类、搜索、字号调整与关联声音。
- 曲库改为按文件夹自动识别，建立「01 睡眠」「02 专注」「03 深度放松」「04 雨声」「05 其他」目录。
- 探索页改为「大类 → 子板块 → 曲目」层级，不再把板块入口和单曲混在一起。
- 扩展音频文件识别与格式自检入口，覆盖 MP3、FLAC、WAV、M4A 等常见格式；实际播放兼容性由系统解码能力决定。
- 播放页新增上一首／下一首、当前合集列表和合集内直接选曲。
- 新增单曲循环、列表循环、顺序播放三种模式，并同步到设置页。
- 新增当前曲名与官网链接分享。
- 定时停止新增「关闭」选项，可持续播放。
- 本地数据支持导出 JSON，并可分别清除收藏或聆听／签到记录。

### 调整

- App 名称统一为「轻松频率」，更新 App 图标与播放页插画。
- 保留 Bundle ID `com.company.quietflowprototype`，避免模拟器已有收藏和聆听记录丢失。
- 播放页改为更轻柔的呼吸感动效与材质层次，增加高斯模糊质感。
- 播放控制区调整为「播放模式、上一首、播放／暂停、下一首、当前合集」，播放键保持视觉居中。
- 微调暗夜模式下睡眠与放松板块的配色和对比度。
- 顶部收藏与分享操作重新排布，保留当前曲目标题。
- 播放页参考音乐 App 的合集使用方式，但未加入无实际业务支撑的会员、评论、广告或音质下载入口。

### 修复

- 修复「睡眠 2」等新增音频放入文件夹后不能正确进入曲库的问题。
- 修复自然排序与音频扩展名匹配，减少同一曲目不同格式造成的识别问题。
- 修复播放键在控制区中的偏移。
- 补充缺失资源和不支持编码的提示，避免音频静默失败。

### 已验证

- 最新工程成功编译、安装并启动于本任务的 iPhone 模拟器。
- 合集可展开，当前 43 首声音；选择「睡眠 1」后弹层关闭、曲名更新，暂停状态保持不变。
- 播放模式可按「列表循环 → 顺序播放 → 单曲循环 → 列表循环」切换。
- 「睡眠 1」从 05:04／05:19 播放至自然结束后，在列表循环模式下自动进入「睡眠 2」并继续播放。
- 分享面板正常显示「EasyFreq 轻松频率」及官网链接；测试过程中未实际发送。
- 「关闭」定时后显示「持续播放」，随后恢复为默认 8 分钟。
- 尚未进行真机测试；后台长时播放、中断恢复及所有编码格式仍需后续实机验证。

## 2026-11-05 · 工程接手与原型基础整理

### 完成

- 接收并整理 Codex 交接包，确认可继续开发的 Xcode 工程与资源位置。
- 梳理 SwiftUI + AVFoundation 架构、场景与本地音频映射，以及已有收藏、聆听历史和状态签到数据模型。
- 根据参考录屏整理首页、探索、播放、迷你播放器与「我的」页面的基础交互。
- 建立暖色、柔和的原创视觉方向，调整播放页图标与互动动效，参考 Endel 的互动感但不复制品牌资产。
- 接入本地音频播放、进度拖动、音量、收藏、循环与独立停止定时等基础能力。
- 配置模拟器构建、安装、启动与浏览器预览流程，形成后续可重复验证的开发方式。

### 交接约束

- 保留用户原始音频，不通过有损压缩替换原曲。
- 播放进度条总时长读取实际音频时长，不使用定时分钟数代替。
- 保持无账号、无订阅、无在线曲库依赖的原型范围。
- 明确当前交付为源工程而非签名 IPA；真机发布仍需合法开发者团队与签名配置。

---

后续计划中的随机播放、播放全部、真机兼容性测试与发布签名不在本次已完成范围内。
