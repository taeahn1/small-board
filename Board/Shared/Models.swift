import Foundation
import SwiftUI

// 다섯 블록: 트랙 · 사이클 · 약속 · 리뷰 요청 · 기록
// 앱과 위젯이 함께 컴파일하는 파일이라 UIKit 의존 없이 유지한다.

enum MemberColor: String, Codable, CaseIterable {
    case blue, green, orange, pink, purple, teal, indigo, red

    var color: Color {
        switch self {
        case .blue: .blue
        case .green: .green
        case .orange: .orange
        case .pink: .pink
        case .purple: .purple
        case .teal: .teal
        case .indigo: .indigo
        case .red: .red
        }
    }
}

enum Presence: String, Codable {
    case idle       // 아직
    case working    // 출근 중
    case checkedIn  // 오늘 체크인함
    case resting    // 쉼 모드

    var label: String {
        switch self {
        case .idle: "아직"
        case .working: "출근 중"
        case .checkedIn: "체크인"
        case .resting: "쉼 모드"
        }
    }
}

struct Member: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var color: MemberColor
    var presence: Presence = .idle
    var nowDoing: String? = nil
    var presenceSince: Date? = nil
    var timeZoneID: String = TimeZone.current.identifier

    var initial: String { String(name.prefix(1)) }
}

enum TrackKind: String, Codable, CaseIterable, Identifiable {
    case personal, exam, shared, discussion, writing, blank
    var id: String { rawValue }

    var title: String {
        switch self {
        case .personal: "개인 프로젝트"
        case .exam: "시험 공부"
        case .shared: "공동 트랙"
        case .discussion: "독서·영상 토론"
        case .writing: "글쓰기"
        case .blank: "빈 트랙"
        }
    }
    var symbol: String {
        switch self {
        case .personal: "hammer"
        case .exam: "book.closed"
        case .shared: "person.2"
        case .discussion: "bubble.left.and.text.bubble.right"
        case .writing: "pencil.line"
        case .blank: "square.dashed"
        }
    }
    var blurb: String {
        switch self {
        case .personal: "2주 스프린트 · 금요일 시연"
        case .exam: "시험일까지 · 매일 범위 약속"
        case .shared: "담당자와 최종 결정권자"
        case .discussion: "범위·토론일 · 토론일에 공개"
        case .writing: "초안 → 리뷰 → 고쳐쓰기"
        case .blank: "블록을 직접 조합"
        }
    }
    var defaultEmoji: String {
        switch self {
        case .personal: "🛠️"
        case .exam: "📚"
        case .shared: "🤝"
        case .discussion: "🎬"
        case .writing: "✍️"
        case .blank: "📌"
        }
    }
    var cycleDays: Int {
        switch self {
        case .exam: 7
        case .discussion: 30
        default: 14
        }
    }
    var ritual: String {
        switch self {
        case .personal, .shared: "매주 금요일 시연"
        case .exam: "매일 저녁 범위 체크"
        case .discussion: "토론일에 메모 공개"
        case .writing: "격주 합평"
        case .blank: ""
        }
    }
    var examplePledge: String {
        switch self {
        case .personal: "랜딩페이지 배포"
        case .exam: "3단원 기출 30문제"
        case .shared: "역할 나누기 문서"
        case .discussion: "1~3장 읽고 메모"
        case .writing: "초안 1,000자"
        case .blank: "첫 약속 하나"
        }
    }
}

struct Cycle: Codable, Hashable {
    var title: String
    var start: Date
    var end: Date
    var ritual: String

    var progress: Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(1, max(0, Date().timeIntervalSince(start) / total))
    }
    var daysLeft: Int {
        max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: end).day ?? 0)
    }
}

enum Health: String, Codable, CaseIterable {
    case onTrack, atRisk, offTrack
    var label: String { switch self { case .onTrack: "순항"; case .atRisk: "주의"; case .offTrack: "위험" } }
    var color: Color { switch self { case .onTrack: .green; case .atRisk: .orange; case .offTrack: .red } }
}

struct Goal: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var metric: String
    var health: Health = .onTrack
    var healthNote: String = ""
}

struct Milestone: Identifiable, Codable, Hashable {
    var id = UUID()
    var goalID: UUID?
    var title: String
    var doneWhen: String = ""
    var due: Date
    var done: Bool = false
}

struct Track: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var emoji: String
    var kind: TrackKind
    var ownerIDs: [UUID]
    var deciderID: UUID?
    var resting: Bool = false
    var cycle: Cycle?
    var goals: [Goal] = []
    var milestones: [Milestone] = []
    var discussionDate: Date? = nil
    var mediaURL: String? = nil

    /// 목표 진행률은 하위 마일스톤에서 자동 계산
    func progress(of goal: Goal) -> Double {
        let ms = milestones.filter { $0.goalID == goal.id }
        guard !ms.isEmpty else { return 0 }
        return Double(ms.filter(\.done).count) / Double(ms.count)
    }
}

enum PledgeState: String, Codable, CaseIterable {
    case todo, doing, review, done, dropped
    var label: String {
        switch self {
        case .todo: "할 일"
        case .doing: "진행 중"
        case .review: "리뷰 대기"
        case .done: "완료"
        case .dropped: "버림"
        }
    }
}

enum ArtifactKind: String, Codable {
    case link, photo, file, note
    var symbol: String {
        switch self {
        case .link: "link"
        case .photo: "photo"
        case .file: "doc"
        case .note: "text.alignleft"
        }
    }
}

struct Artifact: Codable, Hashable {
    var kind: ArtifactKind
    var value: String
}

struct Pledge: Identifiable, Codable, Hashable {
    var id = UUID()
    var trackID: UUID
    var ownerID: UUID
    var title: String
    var due: Date?
    var state: PledgeState = .todo
    var artifact: Artifact? = nil
    var postponeCount: Int = 0
    var postponeReason: String? = nil
    var dropReason: String? = nil
    var repeatWeekday: Int? = nil
    var createdAt: Date = .now
    var doneAt: Date? = nil
    var isExample: Bool = false

    /// 완료했지만 산출물이 아직 없는 상태
    var awaitingProof: Bool { state == .done && artifact == nil }
    var isOpen: Bool { state == .todo || state == .doing || state == .review }
}

enum Verdict: String, Codable { case good, revise
    var label: String { self == .good ? "좋음" : "고쳐보기" }
}

struct Comment: Identifiable, Codable, Hashable {
    var id = UUID()
    var authorID: UUID
    var body: String
    var anchor: String? = nil   // 문장 인덱스 또는 영상 초
    var createdAt: Date = .now
}

struct ReviewRequest: Identifiable, Codable, Hashable {
    var id = UUID()
    var fromID: UUID
    var toID: UUID
    var title: String
    var subjectRecordID: UUID?
    var subjectPledgeID: UUID?
    var questions: [String]
    var due: Date
    var verdict: Verdict? = nil
    var summary: String = ""
    var answeredAt: Date? = nil
    var comments: [Comment] = []
    var createdAt: Date = .now

    var isOpen: Bool { answeredAt == nil }
}

enum RecordKind: String, Codable, CaseIterable {
    case note, link, writing, meeting, decision, daily, weekly, discussionNote
    var label: String {
        switch self {
        case .note: "메모"
        case .link: "소식"
        case .writing: "글"
        case .meeting: "회의록"
        case .decision: "결정"
        case .daily: "데일리 로그"
        case .weekly: "주간 보고"
        case .discussionNote: "토론 메모"
        }
    }
    var symbol: String {
        switch self {
        case .note: "note.text"
        case .link: "link"
        case .writing: "doc.richtext"
        case .meeting: "person.3"
        case .decision: "checkmark.seal"
        case .daily: "sun.max"
        case .weekly: "calendar"
        case .discussionNote: "quote.bubble"
        }
    }
}

struct Record: Identifiable, Codable, Hashable {
    var id = UUID()
    var trackID: UUID?
    var authorID: UUID
    var kind: RecordKind
    var title: String
    var body: String = ""
    var url: String? = nil
    var why: String? = nil
    var revealAt: Date? = nil
    var timestamp: Int? = nil       // 영상 타임스탬프(초)
    var createdAt: Date = .now
    var comments: [Comment] = []

    var isHidden: Bool { if let r = revealAt { return r > .now } else { return false } }
}

struct AgendaItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var ownerID: UUID?
    var carried: Bool = false
    var done: Bool = false
}

struct Meeting: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var date: Date
    var attendeeIDs: [UUID]
    var place: String = "FaceTime"
    var agenda: [AgendaItem] = []
    var notes: String = ""
    var asyncMode: Bool = false
    var finalized: Bool = false
}
