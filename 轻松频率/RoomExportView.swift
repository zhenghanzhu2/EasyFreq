import SwiftUI
import UniformTypeIdentifiers

/// 统一导出两种纪念画面：棉纸票根（与实景房间 1:1 比例同步） & 窗景明信片（与窗台共坐 2.0 同步）。
private struct RoomPosterExport: Transferable {
    let sceneName: String
    let render: @MainActor @Sendable () throws -> UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            let image = try await item.render()
            return try await Task.detached(priority: .userInitiated) {
                guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }.value
        }
        .suggestedFileName { item in
            "轻松频率-\(item.sceneName).png"
        }
    }
}

enum ExportCardMode: String, CaseIterable, Identifiable {
    case ticket = "棉纸票根"
    case postcard = "窗景明信片"

    var id: String { rawValue }
}

struct RoomExportView: View {
    @EnvironmentObject private var player: CalmPlayer
    @AppStorage("quietflow.roomLampOn") private var roomLampOn = true
    @AppStorage("quietflow.sessionLampOn") private var sessionLampOn = true
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var initialScene: BossScene? = nil
    var initialMemory: ListeningMemory? = nil

    @State private var mode: ExportCardMode = .ticket
    @State private var selectedTicketIndex: Int = 0
    @State private var overrideScene: BossScene? = nil
    @State private var hasInitialized = false

    private var resolvedMemory: ListeningMemory? {
        if !hasInitialized, let initialMemory { return initialMemory }
        if overrideScene != nil { return nil }
        if petStore.memories.indices.contains(selectedTicketIndex) {
            return petStore.memories[selectedTicketIndex]
        }
        return initialMemory ?? petStore.memories.first
    }

    private var resolvedScene: BossScene {
        if let overrideScene { return overrideScene }
        if let mem = resolvedMemory {
            return BossScene.from(name: mem.sceneName)
        }
        return initialScene ?? player.activeScene
    }

    private var serialNumberText: String {
        let count = max(1, petStore.memories.count)
        let num = max(10, 20 + count - selectedTicketIndex)
        return String(format: "共听纪念 NO.%03d", num)
    }

    @ViewBuilder
    private var poster: some View {
        Group {
            if mode == .ticket {
                RoomTicketPosterView(
                    scene: resolvedScene,
                    stage: petStore.stage,
                    equipped: petStore.equippedSkins,
                    wornSummary: petStore.wornSummaryLine,
                    isLampOn: roomLampOn,
                    memory: resolvedMemory,
                    serialText: serialNumberText,
                    includeCaption: true
                )
            } else {
                WindowPostcardPosterView(
                    scene: resolvedScene,
                    equipped: petStore.equippedSkins,
                    wornSummary: petStore.wornSummaryLine,
                    isLampOn: sessionLampOn,
                    showWarmMilkMug: petStore.milkSupporter || petStore.milkServedTonight,
                    memory: resolvedMemory,
                    includeCaption: true
                )
            }
        }
        .dynamicTypeSize(.large)
    }

    private var exportItem: RoomPosterExport {
        // Freeze the selected card before the sharing service asks for its bytes.
        let card = poster.frame(width: 340, height: 490)
        return RoomPosterExport(sceneName: resolvedScene.name) {
            try autoreleasepool {
                let renderer = ImageRenderer(content: card)
                renderer.scale = 2
                guard let image = renderer.uiImage else { throw CocoaError(.fileWriteUnknown) }
                return image
            }
        }
    }

    private func initializeSelection() {
        guard !hasInitialized else { return }
        hasInitialized = true
        if let initialMemory, let idx = petStore.memories.firstIndex(of: initialMemory) {
            selectedTicketIndex = idx
            overrideScene = nil
        } else if let initialScene {
            if let idx = petStore.memories.firstIndex(where: { BossScene.from(name: $0.sceneName) == initialScene }) {
                selectedTicketIndex = idx
                overrideScene = nil
            } else {
                selectedTicketIndex = 0
                overrideScene = initialScene
            }
        } else {
            selectedTicketIndex = 0
            overrideScene = nil
        }
    }

    private func cycleTicket() {
        HapticFeedback.light()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            if petStore.memories.count > 1 {
                if overrideScene != nil {
                    overrideScene = nil
                    selectedTicketIndex = 0
                } else {
                    selectedTicketIndex = (selectedTicketIndex + 1) % petStore.memories.count
                }
            } else if let onlyMemory = petStore.memories.first {
                let savedScene = BossScene.from(name: onlyMemory.sceneName)
                let current = resolvedScene
                let all = BossScene.allCases
                let idx = all.firstIndex(of: current) ?? 0
                let nextScene = all[(idx + 1) % all.count]
                if nextScene == savedScene {
                    overrideScene = nil
                    selectedTicketIndex = 0
                } else {
                    overrideScene = nextScene
                }
            } else {
                let current = resolvedScene
                let all = BossScene.allCases
                let idx = all.firstIndex(of: current) ?? 0
                overrideScene = all[(idx + 1) % all.count]
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PaperSheetHeader(title: "分享共听记忆", close: { dismiss() }) {
                Button(action: cycleTicket) {
                    Text("换一张")
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.sage)
                        .frame(minWidth: 48, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
            }

            // 居中紧凑模式切换胶囊：棉纸票根 / 窗景明信片
            HStack(spacing: 8) {
                ForEach(ExportCardMode.allCases) { item in
                    let active = mode == item
                    Button {
                        HapticFeedback.light()
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { mode = item }
                    } label: {
                        Text(item.rawValue)
                            .font(.bodyFont(12.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Palette.paperButtonInk : Palette.muted)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7.5)
                            .background(active ? Palette.paperButtonFill : Palette.surface, in: Capsule())
                            .overlay(Capsule().stroke(active ? Palette.paperButtonFill : Palette.border, lineWidth: 1))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(.bottom, 14)

            ResponsiveScrollView(showsIndicators: false) {
                poster
                    .frame(width: 306, height: 442)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: Color(red: 0.149, green: 0.122, blue: 0.102).opacity(0.16), radius: 22, y: 10)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }

            ShareLink(
                item: exportItem,
                preview: SharePreview("轻松频率 · \(resolvedScene.name)", image: Image(systemName: "photo.fill"))
            ) {
                Text("分享或保存图片")
                    .font(.bodyFont(14, weight: .semibold))
                    .foregroundStyle(Palette.paperButtonInk)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.pressFeedback)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 22)
        }
        .background(Palette.background.ignoresSafeArea())
        .onAppear(perform: initializeSelection)
    }
}

// MARK: - 1. 棉纸票根导出卡片（1:1 复刻房间实景构图 + 双侧锯齿缺口）

private struct RoomTicketPosterView: View {
    let scene: BossScene
    let stage: PetStage
    let equipped: [CatSkinSlot: CatSkin]
    let wornSummary: String
    let isLampOn: Bool
    let memory: ListeningMemory?
    let serialText: String
    let includeCaption: Bool

    private var minutes: Int { max(1, memory?.minutes ?? 18) }
    private var stamp: String { memory?.effectiveStamp ?? "松弛" }
    private var dateLine: String {
        let d = memory?.date ?? Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: d) + (memory?.weatherSummary.map { "  \($0)" } ?? "")
    }
    private var noteText: String {
        memory?.note ?? scene.description
    }

    var body: some View {
        let shape = VerticalPosterTicketShape(notchFromBottom: includeCaption ? 62 : nil, notchRadius: 8.5, cornerRadius: 20)

        ZStack(alignment: .top) {
            shape.fill(Color(red: 1.0, green: 0.992, blue: 0.984))

            VStack(spacing: 0) {
                // 顶部网页同构 552:428 裁切房间构图（去掉天花板与底部地面玩具，突出木窗/高墙隔板挂画/坐实橘子）
                ExportRoomCanvasView(
                    scene: scene,
                    equipped: equipped,
                    isLampOn: isLampOn
                )
                .aspectRatio(552.0 / 428.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .padding(.horizontal, 14)
                .padding(.top, 14)

                if includeCaption {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(scene.name)
                                .font(.display(21, weight: .semibold))
                                .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                            Spacer()
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text("\(minutes)")
                                    .font(.display(25, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.800, green: 0.427, blue: 0.275))
                                Text("分钟")
                                    .font(.bodyFont(10.5, weight: .medium))
                                    .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365))
                            }
                        }

                        Text(dateLine)
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365))

                        Rectangle()
                            .fill(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.08))
                            .frame(height: 1)
                            .padding(.vertical, 2)

                        HStack(alignment: .center) {
                            Text(noteText)
                                .font(.bodyFont(11))
                                .lineSpacing(3.5)
                                .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                                .lineLimit(2)
                            Spacer(minLength: 10)
                            PosterPawSeal(label: stamp)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 11)

                    Spacer(minLength: 0)

                    // 撕纸虚线
                    PosterDashedRule()
                        .stroke(style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
                        .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.18))
                        .frame(height: 1)
                        .padding(.horizontal, 12)

                    // 底部副券信息
                    HStack {
                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(wornSummary)
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365))
                                .lineLimit(1)
                            Text(serialText)
                                .font(.system(size: 9, design: .rounded))
                                .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365).opacity(0.75))
                        }
                        Spacer(minLength: 8)
                        Text("轻松频率")
                            .font(.display(12.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 62)
                    .background(Color(red: 0.969, green: 0.941, blue: 0.898))
                } else {
                    Spacer(minLength: 0)
                }
            }
            .clipShape(shape)

            shape.stroke(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.10), lineWidth: 1)
        }
        .padding(14)
        .background(Color(red: 0.929, green: 0.906, blue: 0.875))
    }
}

// MARK: - 网页端 1:1 比例房间导出画布（无天花板/玩具裁切，严丝合缝对齐窗框与右墙挂画）

private struct ExportRoomCanvasView: View {
    let scene: BossScene
    let equipped: [CatSkinSlot: CatSkin]
    let isLampOn: Bool

    private var isDarkRoom: Bool { !scene.fullScreenTopUsesDarkInk }

    var body: some View {
        GeometryReader { geo in
            let artW = geo.size.width
            let artH = geo.size.height
            let roomW: CGFloat = 900.0
            let roomH: CGFloat = 1284.0
            let liveScale: CGFloat = 800.0 / roomH
            let liveSrcX0: CGFloat = (roomW - 374.0 / liveScale) / 2.0
            let cropY: CGFloat = roomH * 0.146
            let scFactor: CGFloat = artW / roomW

            let mapPt: (CGFloat, CGFloat) -> CGPoint = { pctX, pctY in
                CGPoint(
                    x: (liveSrcX0 + (pctX * 374.0) / liveScale) * scFactor,
                    y: ((pctY * 800.0) / liveScale - cropY) * scFactor
                )
            }
            let mapLen: (CGFloat) -> CGFloat = { px in
                (px / liveScale) * scFactor
            }

            let s = mapLen(1.0)
            let winPt = mapPt(0.50, 0.295)
            let winOutW = mapLen(126)
            let winOutH = mapLen(96)
            let winPad = mapLen(5)
            let shelfPt = mapPt(0.832, 0.206)
            let plankW = 78 * s
            let plankH = 6 * s
            let plankY = shelfPt.y + 7.5 * s
            let cardPt = mapPt(0.832, 0.268)
            let hcW = 36 * s
            let hcH = 42 * s
            let hcTopY = cardPt.y - hcH * 0.5
            let catSize = mapLen(184)
            let catCenterX = mapPt(0.50, 0.61).x

            ZStack(alignment: .topLeading) {
                // 1. 房间底图精确裁切（用定高容器 + overlay(.top) 锚定，避免超框撑高 ZStack 导致向上偏位）
                Color.clear
                    .frame(width: artW, height: artH)
                    .overlay(alignment: .top) {
                        bundleArtwork("art-room", maxPixelSize: 960)
                            .resizable()
                            .frame(width: artW, height: roomH * scFactor)
                            .offset(y: -cropY * scFactor)
                    }
                    .clipped()

                if isDarkRoom {
                    Color(red: 0.102, green: 0.067, blue: 0.075).opacity(0.42)
                }

                // 2. 居中 4:3 木质窗框与窗格线
                ZStack {
                    RoundedRectangle(cornerRadius: 15 * s, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.431, green: 0.314, blue: 0.231),
                                    Color(red: 0.290, green: 0.204, blue: 0.145)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: Color(red: 0.133, green: 0.086, blue: 0.055).opacity(0.28), radius: 6, y: 2)

                    BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 320)
                        .frame(width: winOutW - winPad * 2, height: winOutH - winPad * 2)
                        .overlay {
                            ZStack {
                                Rectangle()
                                    .fill(Color(red: 0.267, green: 0.184, blue: 0.129).opacity(0.88))
                                    .frame(height: max(1.8, 2.5 * s))
                                Rectangle()
                                    .fill(Color(red: 0.267, green: 0.184, blue: 0.129).opacity(0.88))
                                    .frame(width: max(1.8, 2.5 * s))
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10 * s, style: .continuous))
                }
                .frame(width: winOutW, height: winOutH)
                .position(winPt)

                // 柔和窗光外溢
                RadialGradient(
                    colors: [
                        (isDarkRoom ? Color(red: 0.922, green: 0.573, blue: 0.420).opacity(0.14) : Color(red: 1.0, green: 0.961, blue: 0.878).opacity(0.22)),
                        .clear
                    ],
                    center: .center,
                    startRadius: 6,
                    endRadius: 96
                )
                .frame(width: 192, height: 150)
                .position(winPt)
                .allowsHitTesting(false)

                // 3. 右侧高墙橡木隔板 + 牛腿支架 + 垂挂明信片（位于猫砂盆上方、远离白帐篷）
                if isLampOn {
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.776, blue: 0.478).opacity(isDarkRoom ? 0.42 : 0.24),
                            .clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: 42 * s
                    )
                    .frame(width: 84 * s, height: 84 * s)
                    .position(x: shelfPt.x - 14 * s, y: plankY - 8 * s)
                }

                // 挂绳（从木板底连向明信片顶部铜钉）
                Path { p in
                    let plankBottomY = plankY + plankH - 1 * s
                    p.move(to: CGPoint(x: cardPt.x, y: plankBottomY))
                    p.addLine(to: CGPoint(x: cardPt.x - 8 * s, y: hcTopY + 1 * s))
                    p.move(to: CGPoint(x: cardPt.x, y: plankBottomY))
                    p.addLine(to: CGPoint(x: cardPt.x + 8 * s, y: hcTopY + 1 * s))
                }
                .stroke(Color(red: 0.420, green: 0.310, blue: 0.227), style: StrokeStyle(lineWidth: 1.3 * s, lineCap: .round))

                // 墙面垂挂明信片框
                VStack(alignment: .leading, spacing: 2 * s) {
                    BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160)
                        .frame(width: hcW - 7 * s, height: 27 * s)
                        .clipShape(RoundedRectangle(cornerRadius: 2 * s, style: .continuous))
                    Capsule()
                        .fill(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.28))
                        .frame(width: hcW * 0.58, height: 1.8 * s)
                }
                .padding(3.5 * s)
                .frame(width: hcW, height: hcH)
                .background(Color(red: 1.0, green: 0.992, blue: 0.984), in: RoundedRectangle(cornerRadius: 5 * s, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5 * s, style: .continuous).stroke(Color(red: 0.486, green: 0.361, blue: 0.267), lineWidth: 1.8 * s))
                .shadow(color: Color(red: 0.133, green: 0.086, blue: 0.055).opacity(0.24), radius: 3.5 * s, y: 1.5 * s)
                .position(cardPt)

                // 挂画顶部双铜钉
                Circle()
                    .fill(Color(red: 0.710, green: 0.537, blue: 0.345))
                    .frame(width: 2.6 * s, height: 2.6 * s)
                    .position(x: cardPt.x - 8 * s, y: hcTopY + 1 * s)
                Circle()
                    .fill(Color(red: 0.710, green: 0.537, blue: 0.345))
                    .frame(width: 2.6 * s, height: 2.6 * s)
                    .position(x: cardPt.x + 8 * s, y: hcTopY + 1 * s)

                // 双胡桃木支撑角架
                HStack(spacing: 45 * s) {
                    PosterBracketShape()
                        .fill(Color(red: 0.369, green: 0.259, blue: 0.188))
                        .frame(width: 10 * s, height: 10 * s)
                    PosterBracketShape()
                        .fill(Color(red: 0.369, green: 0.259, blue: 0.188))
                        .frame(width: 10 * s, height: 10 * s)
                        .scaleEffect(x: -1, y: 1)
                }
                .position(x: shelfPt.x, y: plankY + plankH + 4 * s)

                // 橡木隔板条
                RoundedRectangle(cornerRadius: 2.5 * s, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.780, green: 0.612, blue: 0.431),
                                Color(red: 0.588, green: 0.427, blue: 0.278),
                                Color(red: 0.463, green: 0.318, blue: 0.196)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: plankW, height: plankH)
                    .shadow(color: Color(red: 0.165, green: 0.102, blue: 0.055).opacity(0.28), radius: 3 * s, y: 1.5 * s)
                    .position(x: shelfPt.x, y: plankY + plankH * 0.5)

                // 台灯与唱片机（紧贴木板顶面）
                HStack(alignment: .bottom, spacing: 5 * s) {
                    VStack(spacing: 0) {
                        TrapezoidShade()
                            .fill(isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745) : Color(red: 0.651, green: 0.588, blue: 0.533))
                            .frame(width: 20 * s, height: 10 * s)
                            .overlay(TrapezoidShade().stroke(Color(red: 0.651, green: 0.510, blue: 0.357), lineWidth: 0.9 * s))
                        Rectangle()
                            .fill(Color(red: 0.478, green: 0.353, blue: 0.259))
                            .frame(width: 2 * s, height: 6 * s)
                        Capsule()
                            .fill(Color(red: 0.478, green: 0.353, blue: 0.259))
                            .frame(width: 12 * s, height: 2.8 * s)
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 4.5 * s, style: .continuous)
                            .fill(Color(red: 0.349, green: 0.239, blue: 0.176))
                            .frame(width: 36 * s, height: 25 * s)
                            .overlay(RoundedRectangle(cornerRadius: 4.5 * s, style: .continuous).stroke(Color(red: 0.541, green: 0.408, blue: 0.322), lineWidth: 0.9 * s))
                        Circle()
                            .fill(Color(red: 0.114, green: 0.094, blue: 0.082))
                            .frame(width: 17 * s, height: 17 * s)
                            .overlay(Circle().fill(Color(red: 0.910, green: 0.651, blue: 0.392)).frame(width: 5 * s, height: 5 * s))
                            .offset(x: -2 * s)
                        Circle()
                            .fill(Color(red: 0.910, green: 0.651, blue: 0.392))
                            .opacity(0.85)
                            .frame(width: 3.6 * s, height: 3.6 * s)
                            .offset(x: 12.5 * s, y: 7.5 * s)
                    }
                }
                .position(x: shelfPt.x - 1 * s, y: plankY - 12 * s)

                // 4. 坐实在开阔橡木地板上的橘子与双层暖接触影（随房间主光源方向偏移）
                let shadowOffsetX: CGFloat = isDarkRoom ? (isLampOn ? -6 : 0) : 5
                ZStack {
                    Ellipse()
                        .fill(Color(red: 0.149, green: 0.086, blue: 0.047).opacity(0.24))
                        .frame(width: catSize * 0.80, height: catSize * 0.19)
                        .blur(radius: 7)
                    Ellipse()
                        .fill(Color(red: 0.149, green: 0.086, blue: 0.047).opacity(0.42))
                        .frame(width: catSize * 0.58, height: catSize * 0.12)
                        .blur(radius: 3)
                }
                .position(x: catCenterX + shadowOffsetX, y: artH - 12)

                MikanWholeCatSprite(
                    poseName: "KittenHeroSmug",
                    equipped: equipped,
                    spriteSize: catSize,
                    isPlaying: false,
                    compactThumbnail: false
                )
                .position(x: catCenterX, y: artH - catSize * 0.5 - 6)

                // 5. 统一房间整体光影叠层（仅在台灯开启时渲染右上角暖灯漫射）
                if isDarkRoom {
                    RadialGradient(
                        stops: [
                            .init(color: isLampOn ? Color(red: 1.0, green: 0.769, blue: 0.471).opacity(0.16) : Color(red: 0.086, green: 0.055, blue: 0.063).opacity(0.14), location: 0.0),
                            .init(color: Color(red: 0.173, green: 0.094, blue: 0.086).opacity(0.12), location: 0.6),
                            .init(color: Color(red: 0.086, green: 0.055, blue: 0.063).opacity(0.28), location: 1.0)
                        ],
                        center: UnitPoint(x: 0.78, y: 0.24),
                        startRadius: 8,
                        endRadius: artW * 0.92
                    )
                    .allowsHitTesting(false)
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.957, blue: 0.863).opacity(0.12),
                            Color(red: 0.800, green: 0.427, blue: 0.275).opacity(0.05)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .allowsHitTesting(false)
                }

                RadialGradient(
                    colors: [.clear, Color(red: 0.110, green: 0.071, blue: 0.047).opacity(0.18)],
                    center: .center,
                    startRadius: artW * 0.35,
                    endRadius: artW * 0.72
                )
                .allowsHitTesting(false)
            }
            .frame(width: artW, height: artH)
            .clipped()
        }
    }
}

private struct PosterBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.30))
        p.addQuadCurve(
            to: CGPoint(x: rect.width * 0.30, y: rect.maxY),
            control: CGPoint(x: rect.width * 0.50, y: rect.height * 0.30)
        )
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 2. 窗景明信片导出卡片（无缝实景窗 + 实木窗台台面对齐坐实的橘子/台灯/热奶杯/收音机）

private struct WindowPostcardPosterView: View {
    let scene: BossScene
    let equipped: [CatSkinSlot: CatSkin]
    let wornSummary: String
    let isLampOn: Bool
    let showWarmMilkMug: Bool
    let memory: ListeningMemory?
    let includeCaption: Bool

    private var darkSky: Bool { !scene.fullScreenTopUsesDarkInk }
    private var minutes: Int { max(1, memory?.minutes ?? 18) }
    private var stamp: String { memory?.effectiveStamp ?? "松弛" }
    private var noteText: String { memory?.note ?? scene.description }
    private var dateLine: String {
        let d = memory?.date ?? Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: d) + (memory?.weatherSummary.map { "  \($0)" } ?? "")
    }

    var body: some View {
        GeometryReader { geo in
            let innerHeight = max(240, geo.size.height - 28)
            let windowHeight: CGFloat = includeCaption ? round(innerHeight * 0.56) : max(240, innerHeight - 28)
            let catSize = min(128, max(108, round(windowHeight * 0.48)))

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.992, blue: 0.984))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.10), lineWidth: 1)
                    )

                VStack(spacing: 0) {
                    // 完整无框窗景 + 同一深度的橡木窗台摆件
                    ZStack(alignment: .bottom) {
                        BossSceneArt(scene: scene, active: false, painterly: true, portrait: true)
                            .frame(maxWidth: .infinity)
                            .frame(height: windowHeight)

                        // 单道微弱玻璃竖线反光
                        Rectangle()
                            .fill((darkSky ? Color(red: 1.0, green: 0.97, blue: 0.92) : Color(red: 0.24, green: 0.17, blue: 0.12)).opacity(0.14))
                            .frame(width: 1.2, height: min(240, windowHeight * 0.84))
                            .offset(x: -38, y: -windowHeight * 0.24)

                        // 底部实体木窗台 + 坐实的左台灯/牛奶杯与右侧橘子/收音机（与播放页共用同一套物理光学）
                        let lampIntensity: Double = isLampOn ? (darkSky ? 0.92 : 0.48) : 0
                        let catAmbient: Double = darkSky ? (isLampOn ? 0.86 : 0.74) : 0.98
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: darkSky
                                            ? [Color(red: 0.416, green: 0.294, blue: 0.216), Color(red: 0.306, green: 0.212, blue: 0.153)]
                                            : [Color(red: 0.620, green: 0.471, blue: 0.345), Color(red: 0.482, green: 0.357, blue: 0.255)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: 28)
                                .overlay {
                                    LinearGradient(
                                        stops: [
                                            .init(color: Color(red: 1.0, green: 0.78, blue: 0.46).opacity(0.38 * lampIntensity), location: 0.00),
                                            .init(color: Color(red: 1.0, green: 0.75, blue: 0.42).opacity(0.20 * lampIntensity), location: 0.28),
                                            .init(color: .clear, location: 0.86)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                    .blendMode(.screen)
                                }
                                .overlay(alignment: .top) {
                                    Rectangle()
                                        .fill((darkSky ? Color(red: 0.957, green: 0.698, blue: 0.518) : Color.white).opacity(0.28))
                                        .frame(height: 1.6)
                                }

                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: darkSky
                                            ? [Color(red: 0.200, green: 0.133, blue: 0.094), Color(red: 0.133, green: 0.086, blue: 0.063)]
                                            : [Color(red: 0.337, green: 0.239, blue: 0.169), Color(red: 0.243, green: 0.169, blue: 0.118)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: 48)
                        }
                        .overlay(alignment: .bottom) {
                            HStack(alignment: .bottom) {
                                // 台灯 + 可选热牛奶瓷杯（同桌深对齐）
                                HStack(alignment: .bottom, spacing: 8) {
                                    WindowsillTableLampView(
                                        isLit: isLampOn,
                                        ambientLevel: darkSky ? 0.78 : 0.96,
                                        lampIntensity: lampIntensity
                                    )
                                    .scaleEffect(0.88, anchor: .bottom)

                                    if showWarmMilkMug {
                                        SteamingMilkCupView(
                                            animated: false,
                                            ambientLevel: darkSky ? 0.78 : 0.96,
                                            lampIntensity: lampIntensity
                                        )
                                        .scaleEffect(0.92, anchor: .bottom)
                                        .offset(y: 1)
                                    }
                                }
                                .padding(.leading, 16)
                                .padding(.bottom, 54)

                                Spacer()

                                // 右侧坐实的蜷眠/坐姿橘子 + 收音机（共用低角度毛尖逆光与顺光投影）
                                WindowsillLitCatView(
                                    poseName: darkSky ? "KittenSleep" : "KittenHeroSmug",
                                    equipped: equipped,
                                    spriteSize: catSize,
                                    isPlaying: false,
                                    animatesPoses: false,
                                    isLampLit: isLampOn,
                                    ambientLevel: catAmbient,
                                    lampIntensity: lampIntensity
                                )
                                .padding(.trailing, 12)
                                .padding(.bottom, 54)
                            }
                        }

                        // 统一窗台与天色光影融合 pass（光源对齐左下台灯位置，关灯时无残余橙光）
                        if darkSky {
                            RadialGradient(
                                stops: [
                                    .init(color: isLampOn ? Color(red: 0.980, green: 0.745, blue: 0.455).opacity(0.16) : Color(red: 0.071, green: 0.047, blue: 0.071).opacity(0.12), location: 0),
                                    .init(color: Color(red: 0.149, green: 0.086, blue: 0.133).opacity(0.12), location: 0.55),
                                    .init(color: Color(red: 0.071, green: 0.047, blue: 0.071).opacity(0.28), location: 1)
                                ],
                                center: UnitPoint(x: 0.14, y: 0.78),
                                startRadius: 10,
                                endRadius: 240
                            )
                            .allowsHitTesting(false)
                        } else {
                            LinearGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.957, blue: 0.878).opacity(0.14),
                                    Color(red: 0.910, green: 0.651, blue: 0.392).opacity(0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .allowsHitTesting(false)
                        }
                    }
                    .frame(height: windowHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color(red: 0.110, green: 0.071, blue: 0.047).opacity(0.24), lineWidth: 2)
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 14)

                    if includeCaption {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(scene.name)
                                        .font(.display(21, weight: .semibold))
                                        .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                                    Text("\(dateLine)  共听 \(minutes) 分钟")
                                        .font(.bodyFont(10.5))
                                        .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365))
                                }
                                Spacer()
                                PosterPawSeal(label: "\(stamp) \(minutes)分")
                            }

                            Text(noteText)
                                .font(.bodyFont(11.5))
                                .lineSpacing(4)
                                .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                                .lineLimit(2)
                                .padding(.top, 2)

                            Spacer(minLength: 0)

                            HStack(spacing: 8) {
                                Text("轻松频率")
                                    .font(.display(10.5, weight: .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(wornSummary)
                                    .font(.system(size: 10, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.78)
                            }
                            .foregroundStyle(Color(red: 0.498, green: 0.427, blue: 0.365))
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(14)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color(red: 0.929, green: 0.906, blue: 0.875))
    }
}

private struct PosterPawSeal: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.bodyFont(11, weight: .semibold))
            .foregroundStyle(Color(red: 0.800, green: 0.427, blue: 0.275))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Color(red: 0.800, green: 0.427, blue: 0.275).opacity(0.08),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color(red: 0.800, green: 0.427, blue: 0.275), lineWidth: 1.5)
            )
            .rotationEffect(.degrees(-8))
    }
}

struct VerticalPosterTicketShape: Shape {
    let notchFromBottom: CGFloat?
    let notchRadius: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard let notchFromBottom else {
            return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
        }
        let ny = min(max(rect.maxY - notchFromBottom, rect.minY + cornerRadius + notchRadius + 4), rect.maxY - cornerRadius - notchRadius - 4)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + cornerRadius, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + cornerRadius), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: ny - notchRadius))
        p.addArc(center: CGPoint(x: rect.maxX, y: ny), radius: notchRadius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerRadius))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - cornerRadius), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: ny + notchRadius))
        p.addArc(center: CGPoint(x: rect.minX, y: ny), radius: notchRadius, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cornerRadius))
        p.addQuadCurve(to: CGPoint(x: rect.minX + cornerRadius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

struct PosterDashedRule: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

private struct TrapezoidShade: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.24, y: 0))
        p.addLine(to: CGPoint(x: rect.width * 0.76, y: 0))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}
