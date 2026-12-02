import Foundation
import SwiftUI

/// 단순 모드: 개념은 '약속'과 '크루' 두 개.
///  · 트랙은 #태그로만 보인다 (태그가 없으면 기본 트랙 '내 일')
///  · 며칠 계획 = 약속 + 날짜. 목록은 오늘 / 내일 / 이번 주 / 나중에 로 묶어서 본다
///  · '매일 … 금요일까지' 는 날마다 약속 하나씩
extension Store {
    /// 고급 기능(트랙·목표·이사회·라운지 탭) — 설정에서 켠다
    static var advanced: Bool { UserDefaults.standard.bool(forKey: "advanced") }

    // MARK: - 기본 트랙 · 태그

    /// 태그 없는 약속이 들어가는 트랙
    var defaultTrackID: UUID {
        if let t = myTracks.first(where: { $0.title == "내 일" }) ?? myTracks.first { return t.id }
        let t = Track(title: "내 일", emoji: "✅", kind: .blank, ownerIDs: [meID], deciderID: meID)
        tracks.append(t)
        save()
        return t.id
    }

    func isDefaultTrack(_ id: UUID) -> Bool { id == myTracks.first(where: { $0.title == "내 일" })?.id }

    /// #태그 → 같은 이름의 트랙 (없으면 새로)
    func trackForTag(_ tag: String) -> UUID {
        let key = tag.lowercased()
        if let t = tracks.first(where: { $0.title.lowercased() == key && $0.ownerIDs.contains(meID) }) { return t.id }
        let t = Track(title: tag, emoji: "#", kind: .blank, ownerIDs: [meID], deciderID: meID)
        tracks.append(t)
        return t.id
    }

    func tag(of p: Pledge) -> String? {
        guard let t = track(p.trackID), !isDefaultTrack(t.id) else { return nil }
        return t.title
    }

    // MARK: - 날짜 묶음

    enum Bucket: Int, CaseIterable, Identifiable {
        case today, tomorrow, week, later
        var id: Int { rawValue }
        var title: String {
            switch self { case .today: "오늘"; case .tomorrow: "내일"; case .week: "이번 주"; case .later: "나중에" }
        }
    }

    func bucket(of p: Pledge) -> Bucket {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let due = p.due else { return .later }
        let d = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: due)).day ?? 0
        if d <= 0 { return .today }
        if d == 1 { return .tomorrow }
        if d <= 7 { return .week }
        return .later
    }

    /// 내 약속을 묶음별로. 오늘 묶음엔 오늘 끝낸 것도 아래에 흐리게
    func myPledges(in b: Bucket) -> [Pledge] {
        let mine = pledges.filter { $0.ownerID == meID && !$0.isExample }
        let open = mine.filter { $0.isOpen && bucket(of: $0) == b }
            .sorted { ($0.due ?? .distantFuture, $0.createdAt) < ($1.due ?? .distantFuture, $1.createdAt) }
        guard b == .today else { return open }
        let doneToday = mine.filter { $0.state == .done && ($0.doneAt.map(Calendar.current.isDateInToday) ?? false) }
            .sorted { ($0.doneAt ?? .now) < ($1.doneAt ?? .now) }
        return open + doneToday
    }

    // MARK: - 한 줄 입력: '금요일까지 #수학앱 랜딩 배포', '매일 기출 30문제 금요일까지'

    struct Parsed { var title: String; var due: Date?; var tag: String?; var daily: Bool; var until: Date? }

    func parse(_ raw: String) -> Parsed {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var tag: String?
        if let r = text.range(of: #"#([^\s#]+)"#, options: .regularExpression) {
            tag = String(text[r].dropFirst())
            text.removeSubrange(r)
        }
        var daily = false
        if let r = text.range(of: #"^매일\s*|\s*매일\s*"#, options: .regularExpression) {
            daily = true
            text.replaceSubrange(r, with: " ")
        }
        text = text.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
        var due: Date?
        if let p = NaturalDate.parse(text, cycleEnd: nil) {
            due = p.date
            if !p.rest.isEmpty { text = p.rest }
        }
        return Parsed(title: text, due: daily ? nil : due, tag: tag, daily: daily, until: daily ? due : nil)
    }

    /// 입력 한 줄을 약속으로. 반환: 만든 약속 수
    @discardableResult
    func addSmart(_ raw: String, date: Date? = nil) -> Int {
        var p = parse(raw)
        if let date { p.due = Calendar.current.startOfDay(for: date); p.daily = false }
        guard !p.title.isEmpty else { return 0 }
        remember()
        let trackID = p.tag.map(trackForTag) ?? defaultTrackID
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var made = 0
        if p.daily {
            let end = p.until ?? cal.date(byAdding: .day, value: 6, to: today)!
            var d = today
            while d <= end && made < 31 {
                pledges.append(Pledge(trackID: trackID, ownerID: meID, title: p.title, due: d))
                d = cal.date(byAdding: .day, value: 1, to: d)!
                made += 1
            }
        } else {
            pledges.append(Pledge(trackID: trackID, ownerID: meID, title: p.title, due: p.due ?? today))
            made = 1
        }
        lastTrackID = trackID
        Haptic.success()
        if made > 1 { showToast("\(made)일 동안 매일 약속을 만들었어요") }
        save()
        return made
    }

    // MARK: - 빠른 동작

    /// 동그라미 한 번 = 완료 (결과물은 나중에 원할 때)
    func quickComplete(_ id: UUID) {
        complete(id, artifact: nil)
        if focusPledgeID == id, focusStart != nil { endFocus() }
        if me.presence == .idle { setPresence(.checkedIn); save() }
    }

    func reopen(_ id: UUID) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        withAnimation(DS.spring) { pledges[i].state = .todo; pledges[i].doneAt = nil }
        save()
    }

    /// 구체적인 날짜로 (nil = 나중에)
    func setDue(_ id: UUID, _ date: Date?) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        withAnimation(DS.spring) { pledges[i].due = date.map { Calendar.current.startOfDay(for: $0) } }
        Haptic.soft()
        showToast(date.map { "\($0.dueLabel)로 정했어요" } ?? "나중에로 옮겼어요")
        save()
    }

    /// 다른 묶음으로 옮기기
    func move(_ id: UUID, to b: Bucket) {
        guard let i = pledges.firstIndex(where: { $0.id == id }) else { return }
        remember()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let due: Date? = switch b {
        case .today: today
        case .tomorrow: cal.date(byAdding: .day, value: 1, to: today)
        case .week: NaturalDate.next(weekday: 6, from: cal.date(byAdding: .day, value: 2, to: today)!, cal: cal, allowToday: true)
        case .later: nil
        }
        withAnimation(DS.spring) { pledges[i].due = due }
        Haptic.soft()
        showToast("\(b.title)로 옮겼어요")
        save()
    }

    /// '봐 줘': 크루에게 이 약속을 봐 달라고 (마감 하루 뒤, 질문 없이)
    func askLook(_ pledgeID: UUID, to member: UUID) {
        guard let p = pledges.first(where: { $0.id == pledgeID }) else { return }
        requestReview(title: p.title, to: member,
                      due: Calendar.current.date(byAdding: .day, value: 1, to: .now)!, questions: [], pledgeID: pledgeID)
    }

    /// '봐 줘'에 한 번에 답하기
    func quickAnswer(_ reviewID: UUID, good: Bool, note: String = "") {
        answer(reviewID, verdict: good ? .good : .revise, summary: note, comments: [])
        showToast(good ? "👍 보냈어요" : "✍️ 의견을 보냈어요")
    }
}
