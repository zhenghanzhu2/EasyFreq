import Foundation

struct ListeningRecord: Codable, Identifiable {
    let id: UUID
    let trackID: String
    let date: Date
    var seconds: TimeInterval
    var sceneName: String? = nil

    init(id: UUID = UUID(), trackID: String, date: Date = Date(), seconds: TimeInterval = 0, sceneName: String? = nil) {
        self.id = id
        self.trackID = trackID
        self.date = date
        self.seconds = seconds
        self.sceneName = sceneName
    }
}

enum CheckInKind: String, Codable, CaseIterable, Identifiable {
    case anxiety
    case stress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .anxiety: "焦虑自查"
        case .stress: "压力自查"
        }
    }

    var subtitle: String {
        switch self {
        case .anxiety: "用 7 个简单问题，记录最近的紧绷感受。"
        case .stress: "用 10 个简单问题，看看此刻的压力负担。"
        }
    }

    var questions: [String] {
        switch self {
        case .anxiety:
            return [
                "我感到紧张或身体难以放松。",
                "我会反复担心还没有发生的事情。",
                "我很难让自己的思绪停下来。",
                "我容易因为小事感到不安。",
                "我感到心跳、呼吸或肌肉有些紧绷。",
                "我难以安心地休息或入睡。",
                "我需要花一些时间才能恢复平静。"
            ]
        case .stress:
            return [
                "我觉得近期需要处理的事情有些多。",
                "我难以安排出真正属于自己的休息时间。",
                "我会因为计划变化而感到压力。",
                "我觉得自己的精力不太够用。",
                "我难以专注于当下正在做的事情。",
                "我会把未完成的任务一直放在心上。",
                "我感到自己缺少可以倾诉或求助的支持。",
                "我因为压力而影响了饮食、睡眠或作息。",
                "我很难从日常小事中感受到轻松。",
                "我需要主动给自己留出恢复状态的时间。"
            ]
        }
    }
}

struct CheckInRecord: Codable, Identifiable {
    let id: UUID
    let kind: CheckInKind
    let date: Date
    let answers: [Int]

    init(id: UUID = UUID(), kind: CheckInKind, date: Date = Date(), answers: [Int]) {
        self.id = id
        self.kind = kind
        self.date = date
        self.answers = answers
    }

    var score: Int { answers.reduce(0, +) }
    var maximumScore: Int { kind.questions.count * 3 }

    var summary: String {
        let ratio = Double(score) / Double(max(maximumScore, 1))
        switch ratio {
        case ..<0.25: return "此刻的负担相对较轻，继续保持适合你的节奏。"
        case ..<0.50: return "你有一些紧绷感，可以尝试一段安静聆听。"
        case ..<0.75: return "最近的负担值得被看见，建议多给自己一些休息时间。"
        default: return "你正承受较明显的负担，可以优先休息，并考虑向可信任的人或专业人士寻求支持。"
        }
    }
}

enum CheckInOptions {
    static let titles = ["很少", "偶尔", "经常", "几乎每天"]
}
