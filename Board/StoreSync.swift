import Foundation
import SwiftUI

/// Store ↔ Sync 연결.
///  · 저장할 때마다 '마지막으로 서버와 맞춘 모습(snapshot)'과 비교해 바뀐 문서만 outbox로 보낸다.
///    snapshot은 파일로 남겨서, 앱을 다시 켜도 안 바뀐 문서를 다시 올려 남의 최신 수정을 덮어쓰지 않는다.
///  · 서버에서 온 문서는 로컬에 반영하고 snapshot도 같이 갱신한다(되돌려 보내지 않음).
extension Store {
    static let snapshotURL = AppGroup.container.appendingPathComponent("sync-snapshot.json")

    struct SyncMemo: Codable { var docs: [String: Data] = [:]; var me: Data? }

    var syncEnabled: Bool { !demo && Sync.shared.isSignedIn && Sync.shared.boardID != nil }

    private func loadMemo() -> SyncMemo { (try? JSONDecoder().decode(SyncMemo.self, from: Data(contentsOf: Self.snapshotURL))) ?? SyncMemo() }
    private func saveMemo(_ m: SyncMemo) { try? JSONEncoder().encode(m).write(to: Self.snapshotURL, options: .atomic) }

    private func currentDocs() -> [(String, Sync.Kind, Data)] {
        func enc<T: Encodable>(_ v: T) -> Data { (try? Wire.encoder.encode(v)) ?? Data() }
        var out: [(String, Sync.Kind, Data)] = []
        out += tracks.map { ($0.id.uuidString.lowercased(), .track, enc($0)) }
        out += pledges.filter { !$0.isExample }.map { ($0.id.uuidString.lowercased(), .pledge, enc($0)) }
        out += reviews.map { ($0.id.uuidString.lowercased(), .review, enc($0)) }
        out += records.map { ($0.id.uuidString.lowercased(), .record, enc($0)) }
        out += meetings.map { ($0.id.uuidString.lowercased(), .meeting, enc($0)) }
        return out
    }

    /// save()에서 호출: 바뀐 것만 outbox로
    func pushChanges() {
        guard syncEnabled else { return }
        var memo = loadMemo()
        let now = currentDocs()
        var out: [Sync.Outgoing] = []
        var seen = Set<String>()
        for (id, kind, data) in now {
            seen.insert(id)
            if memo.docs[id] != data { out.append(.init(id: id, kind: kind, data: data)); memo.docs[id] = data }
        }
        for id in memo.docs.keys where !seen.contains(id) {
            // 어떤 종류였는지 모르는 삭제: kind는 서버 행에 이미 있으므로 아무 값이나 OK
            out.append(.init(id: id, kind: .pledge, data: nil)); memo.docs[id] = nil
        }
        if let meData = try? JSONEncoder().encode(me), memo.me != meData {
            memo.me = meData
            Sync.shared.pushProfile(me)
        }
        saveMemo(memo)
        Sync.shared.enqueue(out)
    }

    /// 서버 → 로컬
    @MainActor func applyRemote(_ incoming: [Sync.Incoming], members: [Member]?) {
        var memo = loadMemo()
        var changed = false
        func upsert<T: Identifiable & Codable>(_ arr: inout [T], _ inc: Sync.Incoming, _ type: T.Type) where T.ID == UUID {
            guard let uuid = UUID(uuidString: inc.id) else { return }
            if inc.deleted {
                if arr.contains(where: { $0.id == uuid }) { arr.removeAll { $0.id == uuid }; changed = true }
                memo.docs[inc.id] = nil
                return
            }
            guard let v = try? Wire.decoder.decode(T.self, from: Wire.normalize(inc.data, kind: inc.kind)) else { return }
            memo.docs[inc.id] = (try? Wire.encoder.encode(v)) ?? inc.data
            if let i = arr.firstIndex(where: { $0.id == uuid }) { arr[i] = v } else { arr.append(v) }
            changed = true
        }
        withAnimation(DS.spring) {
            for inc in incoming {
                switch inc.kind {
                case .track: upsert(&tracks, inc, Track.self)
                case .pledge: upsert(&pledges, inc, Pledge.self)
                case .review: upsert(&reviews, inc, ReviewRequest.self)
                case .record: upsert(&records, inc, Record.self)
                case .meeting: upsert(&meetings, inc, Meeting.self)
                }
            }
            if let members, !members.isEmpty {
                let mine = me
                self.members = members.map { m in
                    guard m.id == meID else { return m }
                    var x = m; x.presence = mine.presence; x.nowDoing = mine.nowDoing; x.presenceSince = mine.presenceSince
                    return x
                }
                changed = true
            }
        }
        saveMemo(memo)
        if changed { persistOnly() }
    }

    /// 로그인 계정 + 이사회에 연결. 로컬에서 쓰던 'me' id를 계정 id로 바꾸고, 첫 연결이면 로컬 문서를 전부 올린다.
    @MainActor func connect(board: Sync.BoardRow, userID: UUID) async {
        let old = meID
        if old != userID {
            func re(_ id: UUID) -> UUID { id == old ? userID : id }
            func reO(_ id: UUID?) -> UUID? { id.map(re) }
            members = members.map { var m = $0; if m.id == old { m.id = userID }; return m }
            tracks = tracks.map { var t = $0; t.ownerIDs = t.ownerIDs.map(re); t.deciderID = reO(t.deciderID); return t }
            pledges = pledges.map { var p = $0; p.ownerID = re(p.ownerID); return p }
            reviews = reviews.map { var r = $0; r.fromID = re(r.fromID); r.toID = re(r.toID); r.comments = r.comments.map { var c = $0; c.authorID = re(c.authorID); return c }; return r }
            records = records.map { var r = $0; r.authorID = re(r.authorID); r.comments = r.comments.map { var c = $0; c.authorID = re(c.authorID); return c }; return r }
            meetings = meetings.map { var m = $0; m.attendeeIDs = m.attendeeIDs.map(re); m.agenda = m.agenda.map { var a = $0; a.ownerID = reO(a.ownerID); return a }; return m }
            meID = userID
        }
        if Sync.shared.boardID != board.id {
            try? FileManager.default.removeItem(at: Self.snapshotURL)   // 새 이사회: 로컬 문서를 전부 올린다
        }
        Sync.shared.boardID = board.id
        boardName = board.name
        onboarded = true
        save()
        await refresh()
    }

    /// 밀린 것 보내고 새것 받기
    @MainActor func refresh() async {
        guard syncEnabled else { return }
        await Sync.shared.flush()
        do {
            let inc = try await Sync.shared.pull()
            let ms = try await Sync.shared.fetchMembers()
            applyRemote(inc, members: ms)
            Sync.shared.status = .ok
        } catch {
            Sync.shared.status = .offline
        }
    }

    /// 로그아웃·계정 삭제·이사회 바꾸기: 이 기기의 데이터를 비운다
    @MainActor func resetLocal() {
        try? FileManager.default.removeItem(at: Self.snapshotURL)
        let seed = Seed.empty()
        meID = seed.meID; boardName = seed.boardName; members = seed.members; tracks = []; pledges = []
        reviews = []; records = []; meetings = []; onboarded = false
        checkInDate = nil; closedDate = nil; focusStart = nil; focusPledgeID = nil
        persistOnly()
    }
}
