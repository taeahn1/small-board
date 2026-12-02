import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// 앱 그룹: 앱 · 위젯 · Live Activity가 데이터를 공유하는 곳
enum AppGroup {
    static let id = "group.io.github.taeahn1.smallboard"
    static var container: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}

/// 위젯이 읽는 가벼운 스냅샷 (앱이 저장할 때마다 갱신)
struct WidgetSnapshot: Codable {
    struct MemberLine: Codable, Hashable {
        var name: String
        var color: MemberColor
        var presence: Presence
        var progress: Double
    }
    var doneToday: Int
    var totalToday: Int
    var nextPledge: String?
    var nextPledgeID: UUID?
    var nearestReview: String?
    var nearestReviewDue: Date?
    var members: [MemberLine]
    var updated: Date

    static let url = AppGroup.container.appendingPathComponent("widget.json")

    static func load() -> WidgetSnapshot {
        if let d = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: d) { return s }
        return .placeholder
    }
    func save() { try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic) }

    static let placeholder = WidgetSnapshot(
        doneToday: 2, totalToday: 4, nextPledge: "랜딩페이지 배포", nextPledgeID: nil,
        nearestReview: "앱 UX 리뷰", nearestReviewDue: Date().addingTimeInterval(86400),
        members: [
            .init(name: "태", color: .blue, presence: .working, progress: 0.5),
            .init(name: "형", color: .orange, presence: .checkedIn, progress: 0.3),
            .init(name: "지", color: .green, presence: .resting, progress: 1),
        ],
        updated: .now)
}

#if canImport(ActivityKit)
/// 출근 세션 Live Activity · Dynamic Island
struct FocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var pledge: String
        var startedAt: Date
        var companions: [String]          // 같이 출근 중인 멤버 이니셜
        var companionColors: [MemberColor]
    }
    var trackEmoji: String
}
#endif
