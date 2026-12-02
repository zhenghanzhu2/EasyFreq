import SwiftUI

/// 共听手账：按日历回看真实聆听记录，不支持补录时长或打卡任务。
struct ListeningJournalView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.dismiss) private var dismiss

    @State private var displayedMonth = Date()
    @State private var selectedDate = Date()
    @State private var sceneFilter: BossScene?

    private var calendar: Calendar { .current }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年 M月"
        return formatter.string(from: displayedMonth)
    }

    private var selectedDayRecords: [ListeningRecord] {
        player.listeningHistory.filter { record in
            calendar.isDate(record.date, inSameDayAs: selectedDate) && sceneMatches(record)
        }
    }

    private var selectedDayDisplayMinutes: Int {
        guard !selectedDayRecords.isEmpty else { return 0 }
        let totalMinutes = selectedDayRecords.reduce(0) { $0 + $1.seconds } / 60
        return max(1, Int(totalMinutes.rounded()))
    }

    private var selectedDayMemories: [ListeningMemory] {
        let recordIDs = Set(selectedDayRecords.map(\.id))
        return petStore.memories.filter { memory in
            guard sceneFilter == nil || memory.sceneName == sceneFilter?.name else { return false }
            if let sourceRecordID = memory.sourceRecordID {
                return recordIDs.contains(sourceRecordID)
            }
            return calendar.isDate(memory.date, inSameDayAs: selectedDate)
        }
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    monthNavigator
                    scenePicker
                    calendarGrid
                    dayDetail
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("共听手账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var monthNavigator: some View {
        HStack {
            Button {
                displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("上个月")
            Spacer()
            Text(monthTitle)
                .font(.display(22, weight: .semibold))
                .foregroundStyle(Palette.text)
            Spacer()
            Button {
                displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("下个月")
        }
        .foregroundStyle(Palette.sage)
        .padding(.top, 8)
    }

    private var scenePicker: some View {
        ResponsiveScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                journalFilterButton(title: "全部", scene: nil)
                ForEach(BossScene.allCases) { scene in
                    journalFilterButton(title: scene.name, scene: scene)
                }
            }
        }
    }

    private func journalFilterButton(title: String, scene: BossScene?) -> some View {
        let selected = sceneFilter == scene
        return Button {
            sceneFilter = scene
        } label: {
            Text(title)
                .font(.bodyFont(12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Palette.paperButtonInk : Palette.text.opacity(0.84))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(selected ? Palette.paperButtonFill : Palette.surface.opacity(0.55), in: Capsule())
                .overlay(Capsule().stroke(selected ? Palette.paperButtonFill : Palette.border, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var calendarGrid: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { day in
                    Text(day)
                        .font(.bodyFont(11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            let savedDays = Set(petStore.memories.lazy.filter {
                $0.sourceRecordID == nil && (sceneFilter == nil || $0.sceneName == sceneFilter?.name)
            }.map { calendar.startOfDay(for: $0.date) })
            let secondsByDay = monthlyListeningSeconds
            let days = monthDays
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 10) {
                ForEach(days.indices, id: \.self) { index in
                    if let date = days[index] {
                        let seconds = secondsByDay[date] ?? 0
                        let minutes = seconds > 0 ? max(1, Int((seconds / 60).rounded())) : 0
                        dayCell(date, minutes: minutes, hasTicket: savedDays.contains(date))
                    } else {
                        Color.clear.frame(minHeight: 46)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(14)
        .paperCard(cornerRadius: 22, shadowRadius: 8)
    }

    private var monthDays: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth) else { return [] }
        var days: [Date?] = []
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leading = (firstWeekday + 5) % 7
        days.append(contentsOf: Array(repeating: nil, count: leading))
        var date = calendar.startOfDay(for: interval.start)
        while date < interval.end {
            days.append(date)
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = calendar.startOfDay(for: next)
        }
        return days
    }

    private func dayCell(_ date: Date, minutes: Int, hasTicket: Bool) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let detail = hasTicket && minutes == 0 ? "留有共听票根" : "共听 \(minutes) 分钟"
        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 4) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.bodyFont(13, weight: selected ? .semibold : .medium))
                if minutes > 0 {
                    Text("\(minutes)分")
                        .font(.bodyFont(9, weight: .medium))
                        .foregroundStyle(selected ? Palette.paperButtonInk : Palette.sage)
                } else if hasTicket {
                    Image(systemName: "ticket")
                        .font(.caption2)
                        .foregroundStyle(selected ? Palette.paperButtonInk : Palette.sage)
                } else {
                    Circle()
                        .fill(selected ? Palette.paperButtonInk.opacity(0.65) : Palette.border)
                        .frame(width: 3, height: 3)
                }
            }
            .foregroundStyle(selected ? Palette.paperButtonInk : Palette.text)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(selected ? Palette.paperButtonFill : (minutes > 0 ? Palette.peach.opacity(0.13) : Color.clear), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("\(date.formatted(date: .abbreviated, time: .omitted))，\(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var monthlyListeningSeconds: [Date: TimeInterval] {
        guard let month = calendar.dateInterval(of: .month, for: displayedMonth) else { return [:] }
        var totals: [Date: TimeInterval] = [:]
        for record in player.listeningHistory where record.date >= month.start && record.date < month.end && sceneMatches(record) {
            totals[calendar.startOfDay(for: record.date), default: 0] += record.seconds
        }
        return totals
    }

    private func sceneMatches(_ record: ListeningRecord) -> Bool {
        guard let sceneFilter else { return true }
        if let recordedScene = record.sceneName, !recordedScene.isEmpty {
            return recordedScene == sceneFilter.name
        }
        return player.track(for: record.trackID).bossScene == sceneFilter
    }

    @ViewBuilder
    private var dayDetail: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(selectedDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.display(21, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(selectedDayRecords.isEmpty && !selectedDayMemories.isEmpty ? "留存 \(selectedDayMemories.count) 张票根" : "共听 \(selectedDayDisplayMinutes) 分钟")
                    .font(.bodyFont(12, weight: .medium))
                    .foregroundStyle(Palette.sage)
            }

            if selectedDayRecords.isEmpty && selectedDayMemories.isEmpty {
                Text("这一天还没有共听记录。不需要补卡，下一次打开声音时会自然写进来。")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(4)
            } else if selectedDayMemories.isEmpty {
                Text("这一天有聆听记录，还没有留存的票根。")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.muted)
            } else {
                ForEach(selectedDayMemories) { memory in
                    HStack(spacing: 10) {
                        Image(systemName: "ticket.fill")
                            .foregroundStyle(Palette.peach)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(memory.sceneName)
                                .font(.bodyFont(13, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text("\(memory.date.formatted(date: .omitted, time: .shortened)) · \(max(1, memory.minutes)) 分钟 · \(memory.wornSkinTitle)")
                                .font(.bodyFont(10.5))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(18)
        .paperCard(cornerRadius: 22, shadowRadius: 8)
    }
}
