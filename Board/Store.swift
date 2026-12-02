import Foundation
import SwiftUI
import Observation
import WidgetKit
import ActivityKit

/// 로컬 우선 저장소. 모든 쓰기는 즉시 디스크(앱 그룹)에 저장되고, 동기화 큐(outbox)를 거쳐 Supabase로 간다.
/// 오프라인에서도 전부 작성 가능 · 데이터 유실 없음이 목표.
@Observable
final class Store {
    var meID: UUID
    var boardName: String
    var members: [Member]
    var tracks: [Track]
    var pledges: [Pledge]
    var reviews: [ReviewRequest]
    var records: [Record]
    var meetings: [Meeting]
    var onboarded: Bool
    var checkInDate: Date?
    var closedDate: Date?
    var focusStart: Date?
    var focusPledgeID: UUID?
    var lastTrackID: UUID?
    var nudgesSent: [String: Date] = [:]   // memberID → 마지막 응원/찌르기

    // UI 상태 (저장 안 함)
    @ObservationIgnored var undoStack: [Snapshot] = []
    var toast: String?
    var syncPending = 0
    var signedInGate = false   // 로그인·이사회 연결 후 화면 전환 트리거

    struct Snapshot { let pledges: [Pledge]; let records: [Record]; let reviews: [ReviewRequest]; let tracks: [Track] }

    private struct Persisted: Codable {
        var meID: UUID; var boardName: String; var members: [Member]; var tracks: [Track]; var pledges: [Pledge]
        var reviews: [ReviewRequest]; var records: [Record]; var meetings: [Meeting]; var onboarded: Bool
        var checkInDate: Date?; var closedDate: Date?; var focusStart: Date?; var focusPledgeID: UUID?
        var lastTrackID: UUID?; var nudgesSent: [String: Date]
    }

    static let fileURL = AppGroup.container.appendingPathComponent("board.json")
    let demo: Bool

    init(demo: Bool = false, reset: Bool = false) {
        self.demo = demo
        if reset { try? FileManager.default.removeItem(at: Self.fileURL) }
        if !demo, let d = try? Data(contentsOf: Self.fileURL), let p = try? JSONDecoder().decode(Persisted.self, from: d) {
            meID = p.meID; boardName = p.boardName; members = p.members; tracks = p.tracks; pledges = p.pledges
            reviews = p.reviews; records = p.records; meetings = p.meetings; onboarded = p.onboarded
            checkInDate = p.checkInDate; closedDate = p.closedDate; focusStart = p.focusStart
            focusPledgeID = p.focusPledgeID; lastTrackID = p.lastTrackID; nudgesSent = p.nudgesSent
        } else {
            let seed = demo ? Seed.demo() : Seed.empty()
            meID = seed.meID; boardName = seed.boardName; members = seed.members; tracks = seed.tracks; pledges = seed.pledges
            reviews = seed.reviews; records = seed.records; meetings = seed.meetings; onboarded = demo
            checkInDate = nil; closedDate = nil; focusStart = nil; focusPledgeID = nil; lastTrackID = seed.tracks.first?.id
        }
    }

    func save() {
        persistOnly()
        pushChanges()
    }

    /// 디스크·위젯만 갱신 (서버로 보내지 않음)
    func persistOnly() {
        let p = Persisted(meID: meID, boardName: boardName, members: members, tracks: tracks, pledges: pledges, reviews: reviews,
                          records: records, meetings: meetings, onboarded: onboarded, checkInDate: checkInDate,
                          closedDate: closedDate, focusStart: focusStart, focusPledgeID: focusPledgeID,
                          lastTrackID: lastTrackID, nudgesSent: nudgesSent)
        if !demo { try? JSONEncoder().encode(p).write(to: Self.fileURL, options: .atomic) }
        writeWidgetSnapshot()
    }

    // MARK: - 조회

    var me: Member { members.first { $0.id == meID } ?? members[0] }
    func member(_ id: UUID?) -> Member? { members.first { $0.id == id } }
    func track(_ id: UUID?) -> Track? { tracks.first { $0.id == id } }
    var myTracks: [Track] { tracks.filter { $0.ownerIDs.contains(meID) } }
    var otherTracks: [Track] { tracks.filter { !$0.ownerIDs.contains(meID) } }

    /// 오늘 탭의 약속: 내 것 중 오늘 이전 마감이거나 오늘 끝낸 것
    var todayPledges: [Pledge] {
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!
        return pledges.filter { p in
            guard p.ownerID == meID else { return false }
            if p.state == .done || p.state == .dropped {
                return p.doneAt.map(Calendar.current.isDateInToday) ?? false
            }
            return (p.due ?? .distantPast) < end
        }
        .sorted { a, b in
            if a.isOpen != b.isOpen { return a.isOpen }
            return (a.due ?? .distantPast) < (b.due ?? .distantPast)
        }
    }
    var leftoverFromYesterday: [Pledge] {
        pledges.filter { $0.ownerID == meID && $0.isOpen && ($0.due.map { $0.isOverdue } ?? false) }
    }
    func pledges(of memberID: UUID, today: Bool = true) -> [Pledge] {
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!
        return pledges.filter { $0.ownerID == memberID && (!today || ($0.due ?? .distantPast) < end || ($0.doneAt.map(Calendar.current.isDateInToday) ?? false)) && $0.state != .dropped }
    }
    func todayProgress(of memberID: UUID) -> Double {
        let ps = pledges(of: memberID)
        guard !ps.isEmpty else { return 0 }
        return Double(ps.filter { $0.state == .done }.count) / Double(ps.count)
    }
    func pledges(in trackID: UUID) -> [Pledge] { pledges.filter { $0.trackID == trackID } }

    var inbox: [ReviewRequest] { reviews.filter { $0.toID == meID }.sorted { ($0.isOpen ? 0 : 1, $0.due) < ($1.isOpen ? 0 : 1, $1.due) } }
    var sent: [ReviewRequest] { reviews.filter { $0.fromID == meID }.sorted { $0.createdAt > $1.createdAt } }

    /// 이사회 기록: 약속 이행률과 리뷰 응답 속도 (점수가 아닌 기록)
    func keepRate(_ memberID: UUID) -> Double {
        let closed = pledges.filter { $0.ownerID == memberID && ($0.state == .done || $0.state == .dropped || ($0.due?.isOverdue ?? false)) }
        guard !closed.isEmpty else { return 1 }
        return Double(closed.filter { $0.state == .done }.count) / Double(closed.count)
    }
    func reviewHours(_ memberID: UUID) -> Double? {
        let answered = reviews.filter { $0.toID == memberID && $0.answeredAt != nil }
        guard !answered.isEmpty else { return nil }
        return answered.map { $0.answeredAt!.timeIntervalSince($0.createdAt) / 3600 }.reduce(0, +) / Double(answered.count)
    }

    var hasCheckedInToday: Bool { checkInDate.map(Calendar.current.isDateInToday) ?? false }
    var hasClosedToday: Bool { closedDate.map(Calendar.current.isDateInToday) ?? false }

    // MARK: - 되돌리기

    func remember() {
        undoStack.append(Snapshot(pledges: pledges, records: records, reviews: reviews, tracks: tracks))
        if undoStack.count > 20 { undoStack.removeFirst() }
    }
    func showToast(_ text: String) {
        withAnimation(DS.spring) { toast = text }
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.toast == current { withAnimation(DS.spring) { self?.toast = nil } }
        }
    }
    func undo() {
        guard let s = undoStack.popLast() else { return }
        withAnimation(DS.spring) {
            pledges = s.pledges; records = s.records; reviews = s.reviews; tracks = s.tracks
            toast = nil
        }
        Haptic.soft()
        save()
    }

    // MARK: - 약속

    @discardableResult
    func addPledge(_ title: String, trackID: UUID, due: Date?, owner: UUID? = nil) -> Pledge {
        remember()
        let p = Pledge(trackID: trackID, ownerID: owner ?? meID, title: title, due: due ?? Calendar.current.startOfDay(for: .now))
        pledges.removeAll { $0.trackID == trackID && $0.isExample }
        pledges.append(p)
        lastTrackID = trackID
        save()
        return p
    }

    func complete(_ id: UUID, artifact: Artifact?) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        withAnimation(DS.bouncy) {
            pledges[i].state = .done
            pledges[i].doneAt = .now
            pledges[i].artifact = artifact
        }
        Haptic.success()
        showToast(artifact == nil && Store.advanced ? "완료 · 증빙 대기" : "완료했어요")
        save()
    }
    func attach(_ id: UUID, artifact: Artifact) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        pledges[i].artifact = artifact
        if pledges[i].state != .done { pledges[i].state = .done; pledges[i].doneAt = .now }
        Haptic.success()
        save()
    }

    /// 내일로 미루기. 세 번째부터는 이유가 필요
    func needsReasonToPostpone(_ id: UUID) -> Bool {
        (pledges.first { $0.id == id }?.postponeCount ?? 0) >= 2
    }
    func postpone(_ id: UUID, reason: String? = nil) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        let cal = Calendar.current
        withAnimation(DS.spring) {
            pledges[i].due = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now))
            pledges[i].postponeCount += 1
            if let reason { pledges[i].postponeReason = reason }
        }
        Haptic.soft()
        showToast("내일로 미뤘어요")
        save()
    }
    func drop(_ id: UUID, reason: String) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        pledges[i].state = .dropped
        pledges[i].dropReason = reason
        pledges[i].doneAt = .now
        save()
    }
    func delete(_ id: UUID) {
        remember()
        withAnimation(DS.spring) { pledges.removeAll { $0.id == id } }
        showToast("삭제했어요")
        save()
    }
    func move(_ id: UUID, to state: PledgeState) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        if state == .done && pledges[i].artifact == nil { complete(id, artifact: nil); return }
        remember()
        withAnimation(DS.spring) { pledges[i].state = state }
        Haptic.tap()
        save()
    }
    func update(_ p: Pledge) {
        guard let i = pledges.firstIndex(where: { $0.id == p.id }) else { return }
        remember(); pledges[i] = p; save()
    }

    // MARK: - 출근 · 퇴근

    func checkIn(keep: [UUID], newTitles: [(String, UUID, Date?)]) {
        remember()
        let today = Calendar.current.startOfDay(for: .now)
        for id in keep { if let i = pledges.firstIndex(where: { $0.id == id }) { pledges[i].due = today } }
        for (t, tr, d) in newTitles where !t.isEmpty {
            pledges.append(Pledge(trackID: tr, ownerID: meID, title: t, due: d ?? today))
            lastTrackID = tr
        }
        checkInDate = .now
        setPresence(.checkedIn)
        Haptic.success()
        save()
    }

    func startFocus(pledgeID: UUID?) {
        if !hasCheckedInToday { checkInDate = .now }
        focusStart = .now
        focusPledgeID = pledgeID ?? todayPledges.first(where: \.isOpen)?.id
        setPresence(.working, note: pledges.first { $0.id == focusPledgeID }?.title)
        if let i = pledges.firstIndex(where: { $0.id == focusPledgeID }), pledges[i].state == .todo { pledges[i].state = .doing }
        Haptic.rigid()
        FocusLive.start(store: self)
        save()
    }
    func endFocus() {
        focusStart = nil
        setPresence(.checkedIn)
        FocusLive.end()
        save()
    }

    func closeDay(dropReasons: [UUID: String]) {
        remember()
        for (id, reason) in dropReasons {
            if let i = pledges.firstIndex(where: { $0.id == id }) {
                pledges[i].state = .dropped; pledges[i].dropReason = reason; pledges[i].doneAt = .now
            }
        }
        // 정리 안 한 열린 약속은 내일로
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!
        for i in pledges.indices where pledges[i].ownerID == meID && pledges[i].isOpen && (pledges[i].due ?? .distantPast) < tomorrow {
            pledges[i].due = tomorrow
            pledges[i].postponeCount += 1
        }
        let done = pledges.filter { $0.ownerID == meID && $0.state == .done && ($0.doneAt.map(Calendar.current.isDateInToday) ?? false) }
        records.append(Record(authorID: meID, kind: .daily, title: "오늘 마감",
                              body: done.map { "✓ \($0.title)" + ($0.artifact.map { " — \($0.value)" } ?? "") }.joined(separator: "\n")))
        closedDate = .now
        if focusStart != nil { endFocus() }
        setPresence(.idle)
        Haptic.success()
        save()
    }

    func setPresence(_ p: Presence, note: String? = nil) {
        guard let i = members.firstIndex(where: { $0.id == meID }) else { return }
        if members[i].presence == .resting && p != .working { return }
        members[i].presence = p
        members[i].nowDoing = note
        members[i].presenceSince = .now
    }

    // MARK: - 트랙

    @discardableResult
    func addTrack(title: String, emoji: String, kind: TrackKind, members ids: [UUID], decider: UUID?) -> Track {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: kind.cycleDays, to: start)!
        var t = Track(title: title, emoji: emoji, kind: kind, ownerIDs: ids.isEmpty ? [meID] : ids, deciderID: decider)
        if kind != .blank { t.cycle = Cycle(title: "사이클 1", start: start, end: end, ritual: kind.ritual) }
        if kind == .discussion { t.discussionDate = end }
        tracks.append(t)
        // 빈 화면 없음: 예시 약속 하나를 회색으로
        pledges.append(Pledge(trackID: t.id, ownerID: meID, title: kind.examplePledge, due: cal.date(byAdding: .day, value: 2, to: start), isExample: true))
        lastTrackID = t.id
        Haptic.success()
        save()
        return t
    }
    func updateTrack(_ t: Track) {
        guard let i = tracks.firstIndex(where: { $0.id == t.id }) else { return }
        tracks[i] = t; save()
    }
    func toggleRest(_ trackID: UUID) {
        guard let i = tracks.firstIndex(where: { $0.id == trackID }) else { return }
        tracks[i].resting.toggle()
        let anyResting = myTracks.contains(where: \.resting)
        if let m = members.firstIndex(where: { $0.id == meID }) {
            members[m].presence = anyResting ? .resting : (hasCheckedInToday ? .checkedIn : .idle)
        }
        Haptic.soft()
        save()
    }

    // MARK: - 리뷰

    func requestReview(title: String, to: UUID, due: Date, questions: [String], pledgeID: UUID? = nil, recordID: UUID? = nil) {
        remember()
        reviews.append(ReviewRequest(fromID: meID, toID: to, title: title, subjectRecordID: recordID, subjectPledgeID: pledgeID,
                                     questions: questions.filter { !$0.isEmpty }, due: due))
        if let pledgeID, let i = pledges.firstIndex(where: { $0.id == pledgeID }), pledges[i].state != .done { pledges[i].state = .review }
        Haptic.success()
        showToast("\(member(to)?.name ?? "")님에게 리뷰를 요청했어요")
        save()
    }
    func answer(_ id: UUID, verdict: Verdict, summary: String, comments: [Comment]) {
        guard let i = reviews.firstIndex(where: { $0.id == id }) else { return }
        reviews[i].verdict = verdict
        reviews[i].summary = summary
        reviews[i].comments += comments
        reviews[i].answeredAt = .now
        Haptic.success()
        save()
    }

    // MARK: - 기록

    func addRecord(_ r: Record) {
        remember()
        records.append(r)
        Haptic.success()
        save()
    }
    func comment(on recordID: UUID, _ body: String, anchor: String? = nil) {
        guard let i = records.firstIndex(where: { $0.id == recordID }) else { return }
        records[i].comments.append(Comment(authorID: meID, body: body, anchor: anchor))
        save()
    }
    func decisions(track: UUID? = nil) -> [Record] {
        records.filter { $0.kind == .decision && (track == nil || $0.trackID == track) }.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - 같이 있는 느낌

    func canNudge(_ id: UUID) -> Bool { !(nudgesSent[id.uuidString].map(Calendar.current.isDateInToday) ?? false) }
    func nudge(_ id: UUID, cheer: Bool) {
        guard canNudge(id) else { return }
        nudgesSent[id.uuidString] = .now
        Haptic.success()
        showToast(cheer ? "\(member(id)?.name ?? "")님을 응원했어요 👏" : "\(member(id)?.name ?? "")님을 콕 찔렀어요 👉")
        save()
    }

    // MARK: - 이사회 안건 자동 생성

    func autoAgenda() -> [AgendaItem] {
        var items: [AgendaItem] = []
        for t in tracks {
            let ps = pledges(in: t.id).filter { !$0.isExample }
            let done = ps.filter { $0.state == .done }.count
            let open = ps.filter(\.isOpen).count
            items.append(AgendaItem(title: "\(t.emoji) \(t.title) — 완료 \(done) · 남음 \(open)", ownerID: t.ownerIDs.first))
            for m in t.milestones where !m.done && m.due.isOverdue {
                items.append(AgendaItem(title: "⚠︎ 마일스톤 지남: \(m.title)", ownerID: t.ownerIDs.first))
            }
        }
        if let last = meetings.sorted(by: { $0.date > $1.date }).first(where: \.finalized) {
            items += last.agenda.filter { !$0.done }.map { AgendaItem(title: $0.title, ownerID: $0.ownerID, carried: true) }
        }
        return items
    }

    func finalize(_ meeting: Meeting, decisions: [String], actions: [(String, UUID)]) {
        var m = meeting
        m.finalized = true
        if let i = meetings.firstIndex(where: { $0.id == m.id }) { meetings[i] = m } else { meetings.append(m) }
        records.append(Record(authorID: meID, kind: .meeting, title: m.title, body: m.notes))
        for d in decisions where !d.isEmpty {
            records.append(Record(authorID: meID, kind: .decision, title: d, body: "\(m.title)에서 결정"))
        }
        for (t, owner) in actions where !t.isEmpty {
            let trackID = tracks.first { $0.ownerIDs.contains(owner) }?.id ?? tracks.first!.id
            pledges.append(Pledge(trackID: trackID, ownerID: owner, title: t, due: Calendar.current.date(byAdding: .day, value: 7, to: .now)))
        }
        Haptic.success()
        save()
    }

    // MARK: - 내보내기

    func markdown(for trackID: UUID) -> String {
        guard let t = track(trackID) else { return "" }
        var s = "# \(t.emoji) \(t.title)\n\n"
        if let c = t.cycle { s += "**\(c.title)** \(c.start.formatted(date: .abbreviated, time: .omitted)) – \(c.end.formatted(date: .abbreviated, time: .omitted)) · \(c.ritual)\n\n" }
        if !t.goals.isEmpty {
            s += "## 목표\n"
            for g in t.goals { s += "- \(g.title) (\(g.metric)) — \(g.health.label) \(Int(t.progress(of: g) * 100))%\n" }
            s += "\n"
        }
        s += "## 약속\n"
        for p in pledges(in: t.id) where !p.isExample {
            let box = p.state == .done ? "[x]" : "[ ]"
            s += "- \(box) \(p.title)" + (p.due.map { " · \($0.dueLabel)" } ?? "") + (p.artifact.map { " → \($0.value)" } ?? "") + "\n"
        }
        let recs = records.filter { $0.trackID == t.id }
        if !recs.isEmpty {
            s += "\n## 기록\n"
            for r in recs { s += "### \(r.kind.label) · \(r.title)\n\(r.body)\n\n" }
        }
        return s
    }

    // MARK: - 위젯 스냅샷

    func writeWidgetSnapshot() {
        let today = todayPledges.filter { $0.state != .dropped }
        let next = today.first(where: \.isOpen)
        let review = inbox.filter(\.isOpen).min { $0.due < $1.due }
        WidgetSnapshot(
            doneToday: today.filter { $0.state == .done }.count, totalToday: today.count,
            nextPledge: next?.title, nextPledgeID: next?.id,
            nearestReview: review?.title, nearestReviewDue: review?.due,
            members: members.map { .init(name: $0.name, color: $0.color, presence: $0.presence, progress: todayProgress(of: $0.id)) },
            updated: .now
        ).save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Live Activity

enum FocusLive {
    static func start(store: Store) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        let others = store.members.filter { $0.id != store.meID && $0.presence == .working }
        let state = FocusActivityAttributes.ContentState(
            pledge: store.pledges.first { $0.id == store.focusPledgeID }?.title ?? "집중",
            startedAt: store.focusStart ?? .now,
            companions: others.map(\.initial), companionColors: others.map(\.color))
        let emoji = store.track(store.pledges.first { $0.id == store.focusPledgeID }?.trackID)?.emoji ?? "☀️"
        _ = try? Activity.request(attributes: FocusActivityAttributes(trackEmoji: emoji),
                                  content: .init(state: state, staleDate: nil))
    }
    static func end() {
        for a in Activity<FocusActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
