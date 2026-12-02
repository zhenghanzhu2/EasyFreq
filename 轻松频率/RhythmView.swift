import SwiftUI

// MARK: - 我和橘子：暖橘纸感陪伴手账 × 票根墙 × 睡前热牛奶仪式

private struct JournalSettingsButton: View {
    @State private var showingSettings = false

    var body: some View {
        Button { showingSettings = true } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Palette.text)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
                .warmGlassPill(in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("设置")
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .presentationBackground(Palette.background)
        }
    }
}

struct RhythmView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onOpenScience: () -> Void
    let onOpenCheckIn: () -> Void
    let onOpenPetSpace: () -> Void

    @State private var selectedDayIndex: Int? = nil
    @State private var activeSheet: RhythmSheet?
    @State private var scienceFootnoteExpanded = false
    @State private var topSafeArea: CGFloat = 0

    private enum RhythmSheet: Identifiable {
        case journal
        case warmMilk
        case export(BossScene, ListeningMemory?)

        var id: String {
            switch self {
            case .journal: return "journal"
            case .warmMilk: return "warmMilk"
            case .export(let scene, let memory):
                return "export-\(scene.id)-\(memory?.id.uuidString ?? "none")"
            }
        }
    }

    private var hasData: Bool { !player.listeningHistory.isEmpty }
    private var latestMemory: ListeningMemory? { petStore.memories.first }
    private var milkActive: Bool { petStore.milkSupporter || petStore.milkServedTonight }

    private var monthlySessionCount: Int {
        let calendar = Calendar.current
        let now = Date()
        let historyCount = player.listeningHistory.filter {
            calendar.isDate($0.date, equalTo: now, toGranularity: .month)
        }.count
        return historyCount
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false, tracksSolidBarCollapse: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // 顶栏（网页同款：衬线「我和橘子」+ 独立磨砂热牛奶胶囊 & 细线齿轮按钮）
                    HStack(alignment: .center) {
                        Text("我和橘子")
                            .font(.display(30, weight: .semibold))
                            .tracking(0.4)
                            .foregroundStyle(Palette.text)

                        Spacer(minLength: 8)

                        HStack(spacing: 2) {
                            Button {
                                HapticFeedback.light()
                                activeSheet = .warmMilk
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(milkActive ? Palette.peach : Palette.sage)
                                        .frame(width: 6, height: 6)
                                    Text(petStore.milkSupporter ? "热牛奶常留" : (petStore.milkServedTonight ? "已温热奶" : "热牛奶"))
                                        .font(.bodyFont(11.5, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .frame(minHeight: 32)
                                .contentShape(Capsule())
                                .warmGlassPill(in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.pressFeedback)
                            .accessibilityLabel("睡前热牛奶仪式")

                            JournalSettingsButton()
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                    .padding(.top, 12)

                    // 1. 阳光和纸胶带拍立得橘子名片（去 Lv.x / X/12）
                    petSummaryCard
                        .padding(.top, 14)

                    // 2. 实体横向凹槽共听票根（左景缩略图 + 右蜂蜜牛皮纸邮戳副券）
                    if let latest = latestMemory {
                        latestMemoryCard(latest)
                            .padding(.top, 12)
                    }

                    // 3. 这一周的陪伴（温润时长色阶鹅卵石 + 温柔留白文案）
                    if hasData || !petStore.memories.isEmpty {
                        weeklySection
                    } else {
                        emptyJournalCard
                    }

                    // 4. 共听票根墙
                    if !petStore.memories.isEmpty {
                        ticketWallSection
                    }

                    // 5. 更多陪伴（去掉连续打卡焦虑，保留状态签到 + 聆听科学 + 火漆印手账信）
                    toolsSection

                    Text("数据仅保存在本机，由你决定是否记录，并可随时删除。")
                        .font(.bodyFont(11))
                        .lineSpacing(6)
                        .foregroundStyle(Palette.muted.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 22)
                        .padding(.bottom, 28)
                }
                .padding(.horizontal, 20)
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topSafeArea = $0 }
            .background(Palette.background.ignoresSafeArea())
            .overlay(alignment: .top) {
                if topSafeArea > 0 {
                    LinearGradient(
                        colors: [Palette.background, Palette.background.opacity(0.92), Palette.background.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: topSafeArea + 12)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .journal:
                ListeningJournalView()
                    .environmentObject(player)
                    .environmentObject(petStore)
            case .warmMilk:
                WarmMilkRitualSheet()
                    .environmentObject(petStore)
                    .presentationDetents([.large, .fraction(0.82)])
                    .presentationDragIndicator(.visible)
            case .export(let scene, let memory):
                RoomExportView(initialScene: scene, initialMemory: memory)
                    .environmentObject(player)
                    .environmentObject(petStore)
                    .presentationDragIndicator(.visible)
            }
        }
    }

    // MARK: - 1. 阳光和纸胶带拍立得名片

    private var petSummaryCard: some View {
        let outfitText: String = {
            if let title = petStore.primaryWornOutfitTitle {
                return "正戴着\(title)，在窗边陪你慢慢过完今天。"
            }
            return "今天干干净净地窝在窗边，陪你慢慢过完今天。"
        }()

        let portrait = ZStack(alignment: .top) {
            ZStack {
                bundleArtwork("art-room", maxPixelSize: 220)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 72, height: 78)
                    .overlay(
                        Color(red: 0.18, green: 0.12, blue: 0.08).opacity(0.12)
                    )
                    .clipped()
                    .contentShape(Rectangle())

                MikanWholeCatSprite(
                    poseName: "KittenHero",
                    equipped: petStore.equippedSkins,
                    spriteSize: 64,
                    isPlaying: false,
                    compactThumbnail: true
                )
                .offset(y: 6)
            }
            .frame(width: 72, height: 78)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .padding(3.5)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.border, lineWidth: 1))
            .shadow(color: Palette.cardShadow, radius: 7, y: 3)

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Palette.peach.opacity(0.45))
                .frame(width: 30, height: 9)
                .overlay(
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .stroke(Color.white.opacity(0.56), lineWidth: 0.8)
                )
                .rotationEffect(.degrees(-3))
                .offset(y: -4.5)
        }
        .rotationEffect(.degrees(-2))

        let statistics = Group {
            HStack(spacing: 4) {
                Image(systemName: "star")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Palette.sage)
                Text("\(CatSkin.commemorativeCatalog.count) 件纪念穿搭")
                    .font(.bodyFont(11, weight: .medium))
                    .foregroundStyle(Palette.text)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Palette.kraftSoft, in: Capsule())

            HStack(spacing: 4) {
                Image(systemName: "moon")
                    .font(.caption2.weight(.medium))
                Text("本月共听 \(monthlySessionCount) 次")
                    .font(.bodyFont(11, weight: .medium))
            }
            .foregroundStyle(Palette.twilightPlum)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Palette.twilightPlum.opacity(0.11), in: Capsule())
        }

        let details = VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(petStore.profile.name)
                    .font(.display(21, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 4)
                Text("橘子空间 ›")
                    .font(.bodyFont(11, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Palette.sage.opacity(0.12), in: Capsule())
            }

            Text(outfitText)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.muted)
                .lineSpacing(3)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) { statistics }
                } else {
                    HStack(spacing: 6) { statistics }
                }
            }
            .padding(.top, 1)
        }

        return Button(action: onOpenPetSpace) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        portrait
                        details
                    }
                } else {
                    HStack(spacing: 14) {
                        portrait
                        details
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 15)
            .background {
                ZStack {
                    Palette.surface
                    RadialGradient(
                        colors: [Palette.peach.opacity(0.15), .clear],
                        center: UnitPoint(x: 0.92, y: 0.12),
                        startRadius: 8,
                        endRadius: 190
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.border, lineWidth: 0.9))
            .shadow(color: Palette.cardShadow, radius: 10, y: 4)
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("打开橘子空间")
    }

    // MARK: - 2. 实体横向凹槽共听票根

    private func latestMemoryCard(_ memory: ListeningMemory) -> some View {
        let scene = BossScene.from(name: memory.sceneName)
        let serialNo = "NO.\(String(format: "%03d", 20 + petStore.memories.count))"

        return Button {
            HapticFeedback.light()
            activeSheet = .export(scene, memory)
        } label: {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160)
                                .frame(width: 46, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.border, lineWidth: 0.8))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Palette.sage)
                                        .frame(width: 6, height: 6)
                                    Text("最近一张共听小票")
                                        .font(.bodyFont(10.5, weight: .semibold))
                                        .foregroundStyle(Palette.sage)
                                }

                                Text("和\(petStore.profile.name)在「\(memory.sceneName)」待了一会儿")
                                    .font(.bodyFont(13, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                    .multilineTextAlignment(.leading)

                                Text("\(shortDateText(memory.date)) · \(serialNo)")
                                    .font(.bodyFont(10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Divider().overlay(Palette.border)

                        HStack {
                            Text("共听 \(max(1, memory.minutes)) 分钟")
                                .font(.display(19, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.sage)
                            Spacer(minLength: 8)
                            Text("点击导出")
                                .font(.bodyFont(12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(14)
                    .paperCard(cornerRadius: 18, shadowRadius: 8)
                } else {
                    HStack(spacing: 0) {
                        HStack(spacing: 10) {
                            BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160)
                                .frame(width: 46, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.border, lineWidth: 0.8))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Palette.sage)
                                        .frame(width: 6, height: 6)
                                    Text("最近一张共听小票")
                                        .font(.bodyFont(10.5, weight: .semibold))
                                        .foregroundStyle(Palette.sage)
                                }

                                Text("和\(petStore.profile.name)在「\(memory.sceneName)」待了一会儿")
                                    .font(.bodyFont(13, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                    .lineLimit(1)

                                Text("\(shortDateText(memory.date)) · \(serialNo)")
                                    .font(.bodyFont(10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 12)
                        .padding(.leading, 12)
                        .padding(.trailing, 10)

                        TicketDashedDivider()
                            .stroke(style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                            .foregroundStyle(Palette.border)
                            .frame(width: 1)
                            .padding(.vertical, 10)

                        ZStack {
                            LinearGradient(
                                colors: [Palette.kraftWashTop, Palette.kraftWashBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )

                            // 淡雅邮戳圆纹
                            Circle()
                                .stroke(Palette.sage.opacity(0.16), style: StrokeStyle(lineWidth: 1.4, dash: [3, 2]))
                                .frame(width: 52, height: 52)
                                .offset(x: 16, y: 18)

                            VStack(spacing: 2) {
                                Text("\(max(1, memory.minutes))")
                                    .font(.display(23, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.sage)
                                Text("分钟 · 导出")
                                    .font(.bodyFont(10, weight: .medium))
                                    .foregroundStyle(Palette.muted)
                            }
                        }
                        .frame(width: 78)
                    }
                    .background {
                        HorizontalStubTicketShape(stubWidth: 78, notchRadius: 6)
                            .fill(Palette.surface)
                    }
                    .clipShape(HorizontalStubTicketShape(stubWidth: 78, notchRadius: 6))
                    .overlay(
                        HorizontalStubTicketShape(stubWidth: 78, notchRadius: 6)
                            .stroke(Palette.border, lineWidth: 0.9)
                    )
                    .shadow(color: Palette.cardShadow, radius: 10, y: 3)
                }
            }
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("导出最近一张共听小票")
    }

    // MARK: - 3. 这一周的陪伴（暖色调色阶鹅卵石 + 温柔留白）

    private var weeklySection: some View {
        let pebbles = weekPebbles
        let minutes = pebbles.reduce(0.0) { $0 + $1.minutes }
        let weekMinutesTotal = minutes > 0 ? max(1, Int(minutes.rounded())) : 0
        let elapsedDays = pebbles.filter { !$0.isFuture }
        let activeDays = elapsedDays.filter { $0.minutes > 0 }.count
        let blankDays = max(0, elapsedDays.count - activeDays)

        let weekTitle = Text("这一周的陪伴")
            .font(.bodyFont(11.5))
            .foregroundStyle(Palette.muted)
        let weekSummary = Text("\(activeDays)天共听 · \(blankDays)天留白")
            .font(.bodyFont(10.5, weight: .medium))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Palette.kraftSoft, in: Capsule())
        let calendarButton = Button {
            activeSheet = .journal
        } label: {
            Text("月历 ›")
                .font(.bodyFont(11, weight: .semibold))
                .foregroundStyle(Palette.sage)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Palette.sage.opacity(0.11), in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("打开共听月历")

        return VStack(alignment: .leading, spacing: 14) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    weekTitle
                    weekSummary
                    calendarButton
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    weekTitle
                    Spacer(minLength: 4)
                    weekSummary
                    calendarButton
                }
            }

            Text(weekMinutesTotal > 0 ? "和橘子一起待了 \(weekMinutesTotal) 分钟" : "这一周才刚刚开始")
                .font(.display(20, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.text)

            HStack(spacing: 0) {
                ForEach(pebbles) { item in
                    let isSelected = selectedDayIndex == item.id
                    let isDeep = item.minutes >= 18
                    let diameter = CGFloat(min(34, max(17, 13 + item.minutes * 0.75)))

                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            selectedDayIndex = isSelected ? nil : item.id
                        }
                    } label: {
                        VStack(spacing: 7) {
                            ZStack {
                                if isSelected {
                                    Circle()
                                        .stroke(Palette.text, lineWidth: 1.5)
                                        .frame(width: 38, height: 38)
                                }

                                if item.minutes > 0 {
                                    if item.isTop {
                                        Circle()
                                            .fill(Palette.peach.opacity(0.32))
                                            .frame(width: 38, height: 38)
                                            .blur(radius: 3.5)
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: [Color(red: 0.957, green: 0.765, blue: 0.478), Color(red: 0.875, green: 0.553, blue: 0.275)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: diameter, height: diameter)
                                        Image(systemName: "pawprint.fill")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Color.white)
                                    } else {
                                        Circle()
                                            .fill(isDeep ? Palette.sage : Palette.apricotLight)
                                            .frame(width: diameter, height: diameter)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.white.opacity(0.35), lineWidth: 0.8)
                                            )
                                    }
                                } else {
                                    ZStack {
                                        Circle()
                                            .stroke(style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                                            .foregroundStyle(Palette.muted.opacity(item.isFuture ? 0.38 : 0.62))
                                            .frame(width: 15, height: 15)
                                        Circle()
                                            .fill(Palette.muted.opacity(item.isFuture ? 0.42 : 0.68))
                                            .frame(width: 3.5, height: 3.5)
                                    }
                                }
                            }
                            .frame(height: 40)

                            Text(item.day)
                                .font(.bodyFont(11, weight: isSelected || item.isToday ? .semibold : .regular))
                                .foregroundStyle(isSelected || item.isToday ? Palette.text : Palette.muted)

                            Circle()
                                .fill(item.isToday ? Palette.sage : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityLabel("\(item.fullDay)\(item.isToday ? "，今天" : "")")
                    .accessibilityValue(item.minutes > 0 ? "共听 \(max(1, Int(item.minutes.rounded()))) 分钟" : (item.isFuture ? "未到" : "留白"))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            if let note = pebbleCaption(pebbles: pebbles) {
                HStack(spacing: 7) {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.peach)
                        .accessibilityHidden(true)
                    Text(note)
                        .font(.bodyFont(11.5, weight: .medium))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Palette.kraftSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Palette.sage.opacity(0.14), lineWidth: 0.8)
                )
            }
        }
        .padding(16)
        .paperCard(cornerRadius: 20, shadowRadius: 8)
        .padding(.top, 14)
    }

    // MARK: - 4. 共听票根墙（含声景缩略图与房间同色系印章）

    private var ticketWallSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("共听票根墙")
                    .font(.display(19.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text("轻点导出明信片")
                    .font(.bodyFont(11.5))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 2)

            VStack(spacing: 9) {
                ForEach(Array(petStore.memories.prefix(6).enumerated()), id: \.element.id) { idx, memory in
                    let scene = BossScene.from(name: memory.sceneName)
                    let stamp = memory.effectiveStamp
                    let tint = stampColor(stamp)
                    let serial = "NO.\(String(format: "%03d", max(10, 20 + petStore.memories.count - idx)))"

                    Button {
                        HapticFeedback.light()
                        activeSheet = .export(scene, memory)
                    } label: {
                        HStack(spacing: 11) {
                            BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160)
                                .frame(width: 42, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.border, lineWidth: 0.8))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(scene.name)
                                        .font(.display(16.5, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                    Text(stamp)
                                        .font(.bodyFont(10, weight: .semibold))
                                        .foregroundStyle(tint)
                                        .padding(.horizontal, 6.5)
                                        .padding(.vertical, 2)
                                        .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(tint, lineWidth: 1.1))
                                        .rotationEffect(.degrees(-4))
                                }

                                Text("\(shortDateText(memory.date))\(memory.weatherSummary.map { " · \($0)" } ?? "")")
                                    .font(.bodyFont(10.5))
                                    .foregroundStyle(Palette.muted)
                                    .lineLimit(1)

                                Text("橘子\(memory.wornSkinTitle == "无配饰" || memory.wornSkinTitle == "原装毛绒" ? "安静蹲在窗台" : "戴着\(memory.wornSkinTitle)")")
                                    .font(.bodyFont(10.5))
                                    .foregroundStyle(Palette.sage.opacity(0.88))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(max(1, memory.minutes))")
                                    .font(.display(20, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.text)
                                Text("分钟 · \(serial)")
                                    .font(.bodyFont(9.5))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.muted)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .paperCard(cornerRadius: 16, shadowRadius: 6)
                    }
                    .buttonStyle(.pressFeedback)
                }
            }
        }
        .padding(.top, 18)
    }

    // MARK: - 5. 更多陪伴（去连续打卡，暮色梅紫与橄榄绿小图标 + 火漆小爪手账折页）

    private var toolsSection: some View {
        let toolButtons = Group {
            Button(action: onOpenCheckIn) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Palette.twilightPlum)
                        .frame(width: 32, height: 32)
                        .background(Palette.twilightPlum.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text("状态签到")
                        .font(.bodyFont(13.5, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text(latestCheckInStatusText)
                        .font(.bodyFont(11, weight: .medium))
                        .foregroundStyle(Palette.twilightPlum)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .paperCard(cornerRadius: 16, shadowRadius: 6)
            }
            .buttonStyle(.pressFeedback)

            Button(action: onOpenScience) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "book.pages")
                        .font(.system(size: 15.5, weight: .medium))
                        .foregroundStyle(Palette.oliveLeaf)
                        .frame(width: 32, height: 32)
                        .background(Palette.oliveLeaf.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text("聆听科学")
                        .font(.bodyFont(13.5, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("声音如何让人静下来")
                        .font(.bodyFont(11, weight: .medium))
                        .foregroundStyle(Palette.oliveLeaf)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .paperCard(cornerRadius: 16, shadowRadius: 6)
            }
            .buttonStyle(.pressFeedback)
        }

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("给自己留一点空间")
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.muted)
                Text("更多陪伴")
                    .font(.display(19.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
            }
            .padding(.horizontal, 2)

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 10) { toolButtons }
                } else {
                    HStack(spacing: 10) { toolButtons }
                }
            }

            // 小爪火漆信封卡：橘子的窗边小记
            VStack(alignment: .leading, spacing: 9) {
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        scienceFootnoteExpanded.toggle()
                    }
                } label: {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.sage)
                                .frame(width: 24, height: 24)
                                .background(Palette.sage.opacity(0.12), in: Circle())
                                .overlay(Circle().stroke(Palette.sage.opacity(0.24), lineWidth: 0.8))
                            Text("橘子的窗边小记")
                                .font(.bodyFont(13, weight: .semibold))
                                .foregroundStyle(Palette.text)
                        }
                        Spacer()
                        Text(scienceFootnoteExpanded ? "收起" : "展开")
                            .font(.bodyFont(11.5, weight: .medium))
                            .foregroundStyle(Palette.sage)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressFeedback)

                if hasData {
                    journalNoteParagraph
                        .font(.bodyFont(12))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.text.opacity(0.86))
                } else {
                    Text("不需要每天打卡或完成清单，推开窗、听一会儿，就是今天很好的照顾。")
                        .font(.bodyFont(12))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.text.opacity(0.82))
                }

                if scienceFootnoteExpanded {
                    Text("稳定的粉红噪声与 26–42Hz 低频呼噜振动可以帮助副交感神经平缓下来，无需任何呼吸教程或效率评分，也能自然入静。")
                        .font(.bodyFont(11.5))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 8)
                        .overlay(alignment: .top) {
                            TicketDashedDivider()
                                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                .foregroundStyle(Palette.border)
                                .frame(height: 1)
                        }
                }
            }
            .padding(14)
            .background(
                LinearGradient(colors: [Palette.surface, Palette.surfaceLight], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.border, lineWidth: 0.9))
            .shadow(color: Palette.cardShadow, radius: 6, y: 2)
        }
        .padding(.top, 18)
    }

    private var emptyJournalCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "sun.haze.fill")
                .font(.system(size: 26))
                .foregroundStyle(Palette.sage.opacity(0.85))
            Text("手账还是空白的")
                .font(.display(18))
                .foregroundStyle(Palette.text)
            Text("回到「房间」和\(petStore.profile.name)听第一段声音，\n这里就会慢慢长出属于你的节奏。")
                .font(.bodyFont(12))
                .lineSpacing(5)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .paperCard(cornerRadius: 20)
        .padding(.top, 14)
    }

    // MARK: - Helpers

    private func stampColor(_ stamp: String) -> Color {
        switch stamp {
        case "专注": return Palette.oliveLeaf
        case "放空", "安眠": return Palette.twilightPlum
        default: return Palette.sage
        }
    }

    private var latestCheckInStatusText: String {
        guard let latest = player.checkInRecords.first else {
            return "记录此刻紧绷与松弛"
        }
        let ratio = Double(latest.score) / Double(max(latest.maximumScore, 1))
        switch ratio {
        case ..<0.25: return "此刻状态：松弛"
        case ..<0.50: return "此刻状态：平稳"
        default: return "此刻状态：需要休息"
        }
    }

    private func shortDateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: date)
    }

    private func pebbleCaption(pebbles: [WeekPebble]) -> String? {
        if let idx = selectedDayIndex, pebbles.indices.contains(idx) {
            let item = pebbles[idx]
            if item.minutes > 0 {
                let mins = max(1, Int(item.minutes.rounded()))
                return "\(item.fullDay)安静共听了 \(mins) 分钟"
            } else if item.isFuture {
                return "\(item.fullDay)还没到，到时再一起听吧"
            } else {
                return "\(item.fullDay)给自己留白的一天，不需要补卡"
            }
        }
        if let blank = pebbles.first(where: { !$0.isFuture && $0.minutes == 0 }) {
            return "\(blank.fullDay)给自己留白的一天，不需要补卡"
        }
        return favoriteSceneLine
    }

    private var journalNoteParagraph: Text {
        Text("这段时间，你最偏爱 \(Text(topCategoryName).foregroundStyle(Palette.sage).fontWeight(.semibold)) 类的声音，最常在 \(Text(peakHourLabel).foregroundStyle(Palette.text).fontWeight(.medium)) 来到这里，每次大概停留 \(Text(averageSessionLabel).foregroundStyle(Palette.text).fontWeight(.medium))。")
    }

    // MARK: - 数据计算

    private struct WeekPebble: Identifiable {
        let id: Int
        let day: String
        let fullDay: String
        let minutes: Double
        let fraction: Double
        let isTop: Bool
        let isToday: Bool
        let isFuture: Bool
    }

    private var currentWeekStart: Date? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let mondayOffset = (weekday + 5) % 7
        guard let rawMonday = calendar.date(byAdding: .day, value: -mondayOffset, to: today) else { return nil }
        return calendar.startOfDay(for: rawMonday)
    }

    private var weekPebbles: [WeekPebble] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let monday = currentWeekStart,
              let rawNextMonday = calendar.date(byAdding: .day, value: 7, to: monday) else { return [] }
        let nextMonday = calendar.startOfDay(for: rawNextMonday)
        var secondsByDay: [Date: Double] = [:]
        for record in player.listeningHistory where record.date >= monday && record.date < nextMonday {
            secondsByDay[calendar.startOfDay(for: record.date), default: 0] += record.seconds
        }

        var values: [Double] = []
        var isTodayFlags: [Bool] = []
        var isFutureFlags: [Bool] = []
        for index in 0..<7 {
            guard let rawDay = calendar.date(byAdding: .day, value: index, to: monday) else { return [] }
            let day = calendar.startOfDay(for: rawDay)
            let seconds = secondsByDay[day] ?? 0
            values.append(seconds / 60.0)
            isTodayFlags.append(calendar.isDate(day, inSameDayAs: today))
            isFutureFlags.append(day > today)
        }
        let maxValue = values.max() ?? 0
        let labels = ["一", "二", "三", "四", "五", "六", "日"]
        let fullLabels = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return values.enumerated().map { index, minutes in
            WeekPebble(
                id: index,
                day: labels[index],
                fullDay: fullLabels[index],
                minutes: minutes,
                fraction: maxValue > 0 ? minutes / maxValue : 0,
                isTop: minutes > 0 && minutes == maxValue,
                isToday: isTodayFlags[index],
                isFuture: isFutureFlags[index]
            )
        }
    }

    private var favoriteSceneLine: String? {
        let counts = Dictionary(grouping: player.listeningHistory, by: { $0.trackID })
            .mapValues { $0.count }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return nil }
        let track = player.track(for: top.key)
        return "最常一起待的地方：\(track.bossScene.name)"
    }

    private var topCategoryName: String {
        let counts = Dictionary(grouping: player.listeningHistory, by: { player.track(for: $0.trackID).category })
            .mapValues { $0.count }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return "还在摸索中" }
        let title = ExploreCategory.library(tracks: SoundTrack.all).first { $0.id == top.key }?.title
        return title ?? top.key
    }

    private var peakHourLabel: String {
        guard !player.listeningHistory.isEmpty else { return "安静的时段" }
        let hours = player.listeningHistory.map { Calendar.current.component(.hour, from: $0.date) }
        guard let top = Dictionary(grouping: hours, by: { $0 }).max(by: { $0.value.count < $1.value.count })?.key else {
            return "安静的时段"
        }
        return String(format: "%02d:00 前后", top)
    }

    private var averageSessionLabel: String {
        let average = player.averageListenedSeconds / 60
        guard average > 0 else { return "几分钟" }
        return "\(max(1, Int(average.rounded()))) 分钟"
    }
}

// MARK: - 睡前热牛奶仪式弹层（免费交互仪式 + 情绪陪伴权益 + 克制赞助卡片）

private struct WarmMilkRitualSheet: View {
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true

    private var stageSpec: (pose: String, line: String, btn: String, note: String) {
        switch petStore.milkStage % 3 {
        case 1:
            return (
                "KittenHeroSmug",
                "唔，温度刚刚好……今晚我也在窗边陪你待久一点。",
                "擦擦嘴边的小奶泡",
                "今夜热牛奶已温在窗台小杯里"
            )
        case 2:
            return (
                "KittenHeroBlink",
                "鼻子尖上也沾到了一点吗？呜，呼噜给你。",
                "再温一杯陪听",
                "轻触窗台上的瓷杯随时再温"
            )
        default:
            if petStore.milkServedTonight {
                return (
                    "KittenHero",
                    "奶锅里的温牛奶还剩半壶，要再替我吹一次吗？",
                    "再吹吹热气，端给橘子",
                    "今夜热牛奶已温在窗台小杯里"
                )
            }
            return (
                "KittenHero",
                "刚热好的牛奶冒着白气，要不要先帮我吹吹？",
                "吹吹热气，端给橘子",
                "免费睡前仪式 · 无需解锁也可互动"
            )
        }
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. 睡前免费互动热奶区
                    let spec = stageSpec
                    VStack(spacing: 12) {
                        HStack(alignment: .bottom, spacing: 14) {
                            MikanWholeCatSprite(
                                poseName: spec.pose,
                                equipped: petStore.equippedSkins,
                                spriteSize: 92,
                                isPlaying: false,
                                compactThumbnail: true
                            )
                            WarmMilkCeramicStageCup()
                                .padding(.bottom, 6)
                        }

                        Text("“\(spec.line)”")
                            .font(.bodyFont(12.5))
                            .foregroundStyle(Palette.text)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.border, lineWidth: 0.9))

                        Button {
                            if hapticsEnabled { HapticFeedback.soft(intensity: 0.85) }
                            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72)) {
                                petStore.serveWarmMilkRitual()
                            }
                        } label: {
                            Text(spec.btn)
                                .font(.bodyFont(13, weight: .semibold))
                                .foregroundStyle(Palette.surface)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Palette.text, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.pressFeedback)

                        Text(spec.note)
                            .font(.bodyFont(10.5))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(16)
                    .background(
                        LinearGradient(
                            colors: [Palette.mistSlate.opacity(0.11), Palette.honeyWarm.opacity(0.14)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Palette.border, lineWidth: 1))

                    VStack(spacing: 4) {
                        Text("请橘子喝杯热牛奶")
                            .font(.display(21, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("如果你愿意留一杯温牛奶在窗边，橘子会陪你走过更多季节。")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center)
                    }

                    // 2. 窗边常留仪式权益说明（诚实对齐当前免费本地体验版）
                    VStack(spacing: 11) {
                        perkRow(symbol: "✦", tint: Palette.honeyWarm, title: "窗台与明信片常留热牛奶", detail: "开启后会在播放页窗台与导出明信片旁常留一只温热的保温瓷杯")
                        perkRow(symbol: "❖", tint: Palette.mistSlate, title: "冬日雪屋与深夜电车全开放", detail: "全部 6 个窗景声景、调音台与手账功能均已在当前本地版完整开放")
                        perkRow(symbol: "❀", tint: Palette.calmSage, title: "纪念衣橱随心换穿", detail: "纪念穿搭与爪边小摆件无门槛换戴，随时搭配喜欢的声景")
                    }
                    .padding(14)
                    .paperCard(cornerRadius: 18, shadowRadius: 6)

                    // 3. 本地常留开启入口
                    if petStore.milkSupporter {
                        VStack(spacing: 10) {
                            Text("热牛奶已常留窗台 · 瓷杯会陪你每次共听")
                                .font(.bodyFont(13, weight: .semibold))
                                .foregroundStyle(Palette.calmSage)
                                .multilineTextAlignment(.center)
                            Button {
                                dismiss()
                            } label: {
                                Text("回窗边和橘子共听")
                                    .font(.bodyFont(13, weight: .semibold))
                                    .foregroundStyle(Palette.paperButtonInk)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.pressFeedback)
                        }
                        .padding(14)
                        .background(Palette.calmSage.opacity(0.11), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.calmSage, lineWidth: 1))
                    } else {
                        Button {
                            HapticFeedback.medium()
                            petStore.unlockWarmMilkSupporter()
                        } label: {
                            VStack(spacing: 5) {
                                Text("在窗台常留一杯热牛奶（本地免费体验）")
                                    .font(.bodyFont(13.5, weight: .semibold))
                                    .foregroundStyle(Palette.paperButtonInk)
                                Text("永久点亮播放页窗台与明信片上的热奶瓷杯")
                                    .font(.bodyFont(11))
                                    .foregroundStyle(Palette.paperButtonInk.opacity(0.84))
                            }
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.pressFeedback)
                    }

                    Text("本地体验版暂未接入支付，可直接开启窗台与明信片常驻热奶瓷杯；全部窗景与手账均已开放。")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 10)
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("睡前小仪式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Palette.muted)
                }
            }
        }
    }

    private func perkRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(symbol)
                .font(.bodyFont(12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.bodyFont(12.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(detail)
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(3)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct WarmMilkCeramicStageCup: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: scenePhase != .active || reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, _ in
                for i in 0..<3 {
                    let phase = ((t + Double(i) * 0.9).truncatingRemainder(dividingBy: 2.7)) / 2.7
                    let dy = -phase * 9.0
                    let x = 22.0 + Double(i) * 7.5
                    var wisp = Path()
                    wisp.move(to: CGPoint(x: x, y: 20 + dy))
                    wisp.addCurve(
                        to: CGPoint(x: x, y: 5 + dy),
                        control1: CGPoint(x: x - 3, y: 15 + dy),
                        control2: CGPoint(x: x + 3, y: 10 + dy)
                    )
                    ctx.opacity = sin(phase * .pi) * 0.85
                    ctx.stroke(wisp, with: .color(Color(red: 1.0, green: 0.99, blue: 0.96)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                ctx.opacity = 1
                ctx.fill(Path(ellipseIn: CGRect(x: 7, y: 49, width: 44, height: 10)), with: .color(Color(red: 0.910, green: 0.882, blue: 0.839)))
                var body = Path()
                body.move(to: CGPoint(x: 16, y: 31))
                body.addLine(to: CGPoint(x: 40, y: 31))
                body.addLine(to: CGPoint(x: 40, y: 45))
                body.addQuadCurve(to: CGPoint(x: 28, y: 53), control: CGPoint(x: 40, y: 52))
                body.addQuadCurve(to: CGPoint(x: 16, y: 45), control: CGPoint(x: 16, y: 52))
                body.closeSubpath()
                ctx.fill(body, with: .color(Color(red: 1.0, green: 0.992, blue: 0.976)))
                ctx.stroke(body, with: .color(Color(red: 0.773, green: 0.718, blue: 0.651)), lineWidth: 1.2)
                ctx.fill(Path(ellipseIn: CGRect(x: 16, y: 27.5, width: 24, height: 7.4)), with: .color(Color(red: 0.980, green: 0.957, blue: 0.910)))
                ctx.stroke(Path(ellipseIn: CGRect(x: 16, y: 27.5, width: 24, height: 7.4)), with: .color(Color(red: 0.843, green: 0.784, blue: 0.710)), lineWidth: 1)
                var handle = Path()
                handle.move(to: CGPoint(x: 40, y: 35))
                handle.addCurve(to: CGPoint(x: 40, y: 45.5), control1: CGPoint(x: 46, y: 35), control2: CGPoint(x: 46.5, y: 45))
                ctx.stroke(handle, with: .color(Color(red: 0.898, green: 0.851, blue: 0.792)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
            .frame(width: 58, height: 64)
        }
    }
}

// MARK: - 实体凹槽票根造型（副券分割线上缘/下缘各挖一对半圆孔）

private struct HorizontalStubTicketShape: Shape {
    var stubWidth: CGFloat = 78
    var notchRadius: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 18
        let seamX = rect.maxX - stubWidth
        var path = Path()

        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: seamX - notchRadius, y: rect.minY))
        path.addArc(center: CGPoint(x: seamX, y: rect.minY), radius: notchRadius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)

        path.addLine(to: CGPoint(x: seamX + notchRadius, y: rect.maxY))
        path.addArc(center: CGPoint(x: seamX, y: rect.maxY), radius: notchRadius, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)

        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)

        path.closeSubpath()
        return path
    }
}

private struct TicketDashedDivider: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        if rect.width > rect.height {
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        return path
    }
}
