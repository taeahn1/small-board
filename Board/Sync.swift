import Foundation
import Observation

/// Supabase 동기화 (REST). 웹(web/src/supabase.ts)과 같은 서버 · 같은 docs 테이블 · 같은 JSON 형식.
///  · 로그인: 이메일 6자리 코드 (앱과 웹이 같은 계정), Apple 로그인도 지원
///  · 쓰기: 바뀐 문서를 outbox(파일)에 쌓았다가 upsert → 오프라인에서도 유실 없음, 재전송해도 한 번만 반영
///  · 읽기: 마지막 동기화 이후 바뀐 문서만 (앱이 켜져 있는 동안 10초마다 + 포그라운드 복귀 시)
@Observable
final class Sync {
    static let shared = Sync()

    enum Status: String { case off, syncing, ok, offline }
    var status: Status = .off
    var userID: UUID? { session.flatMap { UUID(uuidString: $0.userID) } }
    var email: String? { session?.email }
    var isSignedIn: Bool { session != nil }

    let baseURL: URL?
    let anonKey: String
    var isConfigured: Bool { baseURL != nil && !anonKey.isEmpty }

    struct Session: Codable { var accessToken: String; var refreshToken: String; var expiresAt: Date; var userID: String; var email: String? }
    private var session: Session? { didSet { saveSession() } }
    @ObservationIgnored private let defaults = UserDefaults(suiteName: AppGroup.id) ?? .standard
    var boardID: String? {
        get { defaults.string(forKey: "crew.board") }
        set { defaults.set(newValue, forKey: "crew.board") }
    }

    private init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let url = (info["SupabaseURL"] as? String) ?? ""
        baseURL = url.isEmpty ? nil : URL(string: url)
        anonKey = (info["SupabaseAnonKey"] as? String) ?? ""
        if let d = defaults.data(forKey: "crew.session") { session = try? JSONDecoder().decode(Session.self, from: d) }
    }
    private func saveSession() {
        if let session, let d = try? JSONEncoder().encode(session) { defaults.set(d, forKey: "crew.session") }
        else { defaults.removeObject(forKey: "crew.session") }
    }

    // MARK: - 로그인

    /// 로그인 메일 보내기. 메일의 링크를 누르면 smallboard://auth-callback#access_token=… 으로 앱이 열린다.
    func sendCode(email: String) async throws {
        _ = try await request("auth/v1/otp?redirect_to=smallboard://auth-callback",
                              body: ["email": AnyEncodable(email.trimmingCharacters(in: .whitespaces)), "create_user": AnyEncodable(true)], auth: false)
    }

    /// 메일 링크로 앱이 열렸을 때: URL 조각의 토큰으로 세션을 만든다
    func handleAuthCallback(_ url: URL) async throws {
        let frag = url.fragment ?? URLComponents(url: url, resolvingAgainstBaseURL: false)?.query ?? ""
        var p: [String: String] = [:]
        for kv in frag.split(separator: "&") {
            let parts = kv.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
            if parts.count == 2 { p[parts[0]] = parts[1] }
        }
        if let err = p["error_description"] { throw HTTPError(code: 400, body: err.replacingOccurrences(of: "+", with: " ")) }
        guard let access = p["access_token"], let refresh = p["refresh_token"] else { throw HTTPError(code: 400, body: "로그인 링크가 올바르지 않아요") }
        // 사용자 정보
        var r = URLRequest(url: URL(string: "auth/v1/user", relativeTo: baseURL)!)
        r.setValue(anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        let (d, _) = try await URLSession.shared.data(for: r)
        struct U: Decodable { let id: String; let email: String? }
        let u = try JSONDecoder().decode(U.self, from: d)
        session = Session(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval((Double(p["expires_in"] ?? "3600") ?? 3600) - 60),
                          userID: u.id.lowercased(), email: u.email)
    }
    func verify(email: String, code: String) async throws {
        let d = try await request("auth/v1/verify", body: ["type": "email", "email": email.trimmingCharacters(in: .whitespaces), "token": code], auth: false)
        try takeSession(d)
    }
    func signInWithApple(idToken: String) async throws {
        let d = try await request("auth/v1/token?grant_type=id_token", body: ["provider": "apple", "id_token": idToken], auth: false)
        try takeSession(d)
    }
    func signOut() {
        session = nil; boardID = nil; status = .off
        try? FileManager.default.removeItem(at: Self.outboxURL)
    }
    func deleteAccount() async throws {
        _ = try await request("rest/v1/rpc/delete_account", body: [String: String]())
        signOut()
    }

    private func takeSession(_ d: Data) throws {
        struct R: Decodable { let access_token: String; let refresh_token: String; let expires_in: Double; let user: U; struct U: Decodable { let id: String; let email: String? } }
        let r = try JSONDecoder().decode(R.self, from: d)
        session = Session(accessToken: r.access_token, refreshToken: r.refresh_token, expiresAt: Date().addingTimeInterval(r.expires_in - 60), userID: r.user.id.lowercased(), email: r.user.email)
    }
    private func refreshIfNeeded() async throws {
        guard let s = session, s.expiresAt < Date() else { return }
        let d = try await request("auth/v1/token?grant_type=refresh_token", body: ["refresh_token": s.refreshToken], auth: false)
        try takeSession(d)
    }

    // MARK: - 이사회

    struct BoardRow: Codable, Identifiable, Hashable { let id: String; let name: String; let invite_code: String }

    func myBoards() async throws -> [BoardRow] {
        try JSONDecoder().decode([BoardRow].self, from: try await get("rest/v1/boards?select=id,name,invite_code&order=created_at"))
    }
    func createBoard(name: String) async throws -> BoardRow {
        try JSONDecoder().decode(BoardRow.self, from: try await request("rest/v1/rpc/create_board", body: ["board_name": name]))
    }
    func joinBoard(code: String) async throws -> BoardRow {
        try JSONDecoder().decode(BoardRow.self, from: try await request("rest/v1/rpc/join_board", body: ["code": code]))
    }
    func renameBoard(_ name: String) async {
        guard let boardID else { return }
        _ = try? await request("rest/v1/boards?id=eq.\(boardID)", method: "PATCH", body: ["name": name])
    }
    func inviteLink(_ code: String) -> URL { URL(string: "https://taeahn1.github.io/small-board/join.html?c=\(code)")! }

    // MARK: - 프로필 (이름 · 색 · 출근 상태)

    func pushProfile(_ m: Member) {
        guard isSignedIn, let uid = session?.userID else { return }
        let iso = ISO8601DateFormatter()
        let body: [String: AnyEncodable] = [
            "name": .init(m.name), "color": .init(m.color.rawValue), "status": .init(m.presence.rawValue),
            "status_note": .init(m.nowDoing), "status_since": .init(m.presenceSince.map { iso.string(from: $0) }),
        ]
        Task { _ = try? await request("rest/v1/profiles?id=eq.\(uid)", method: "PATCH", body: body) }
    }

    func fetchMembers() async throws -> [Member] {
        guard let boardID else { return [] }
        struct Row: Decodable { let profiles: P?; struct P: Decodable { let id: String; let name: String?; let color: String?; let status: String?; let status_note: String?; let status_since: String? } }
        let rows = try JSONDecoder().decode([Row].self, from: try await get("rest/v1/board_members?select=profiles(id,name,color,status,status_note,status_since)&board_id=eq.\(boardID)"))
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso2 = ISO8601DateFormatter()
        return rows.compactMap(\.profiles).compactMap { p in
            guard let id = UUID(uuidString: p.id) else { return nil }
            return Member(id: id, name: (p.name?.isEmpty == false ? p.name! : "멤버"), color: MemberColor(rawValue: p.color ?? "") ?? .blue,
                          presence: Presence(rawValue: p.status ?? "") ?? .idle, nowDoing: p.status_note,
                          presenceSince: p.status_since.flatMap { iso.date(from: $0) ?? iso2.date(from: $0) })
        }
    }

    // MARK: - 문서 outbox

    enum Kind: String, Codable, CaseIterable { case track, pledge, review, record, meeting }
    struct Outgoing: Codable { var id: String; var kind: Kind; var data: Data? }   // data == nil → 삭제

    static let outboxURL = AppGroup.container.appendingPathComponent("outbox.json")
    private func readOutbox() -> [Outgoing] { (try? JSONDecoder().decode([Outgoing].self, from: Data(contentsOf: Self.outboxURL))) ?? [] }
    private func writeOutbox(_ o: [Outgoing]) { try? JSONEncoder().encode(o).write(to: Self.outboxURL, options: .atomic) }

    func enqueue(_ items: [Outgoing]) {
        guard !items.isEmpty else { return }
        var map = Dictionary(readOutbox().map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        for it in items { map[it.id] = it }
        writeOutbox(Array(map.values))
        Task { await flush() }
    }

    private var flushing = false
    @MainActor func flush() async {
        guard isSignedIn, let boardID, !flushing else { return }
        let box = readOutbox()
        guard !box.isEmpty else { return }
        flushing = true; defer { flushing = false }
        status = .syncing
        let now = ISO8601DateFormatter().string(from: Date())
        var rows: [[String: Any]] = []
        for o in box {
            let data: Any = o.data.flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? [String: Any]()
            rows.append(["id": o.id.lowercased(), "board_id": boardID, "kind": o.kind.rawValue, "data": data, "deleted_at": o.data == nil ? now : NSNull()])
        }
        do {
            _ = try await request("rest/v1/docs", raw: try JSONSerialization.data(withJSONObject: rows),
                                  headers: ["Prefer": "resolution=merge-duplicates,return=minimal"])
            let sent = Set(box.map { $0.id + ($0.data?.base64EncodedString() ?? "-") })
            writeOutbox(readOutbox().filter { !sent.contains($0.id + ($0.data?.base64EncodedString() ?? "-")) })
            status = .ok
        } catch {
            status = .offline
        }
    }

    // MARK: - 내려받기

    struct Incoming { let id: String; let kind: Kind; let data: Data; let deleted: Bool }

    func pull() async throws -> [Incoming] {
        guard let boardID else { return [] }
        let key = "crew.cursor.\(boardID)"
        let since = defaults.string(forKey: key) ?? "1970-01-01T00:00:00Z"
        var out: [Incoming] = []
        var latest = since
        var offset = 0
        while true {
            let q = "rest/v1/docs?select=id,kind,data,updated_at,deleted_at&board_id=eq.\(boardID)&updated_at=gt.\(since.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? since)&order=updated_at&limit=1000&offset=\(offset)"
            let d = try await get(q)
            guard let arr = try JSONSerialization.jsonObject(with: d) as? [[String: Any]], !arr.isEmpty else { break }
            for r in arr {
                guard let id = r["id"] as? String, let k = Kind(rawValue: r["kind"] as? String ?? ""), let data = r["data"] else { continue }
                out.append(Incoming(id: id, kind: k, data: (try? JSONSerialization.data(withJSONObject: data)) ?? Data(), deleted: !(r["deleted_at"] is NSNull) && r["deleted_at"] != nil))
            }
            latest = (arr.last?["updated_at"] as? String) ?? latest
            if arr.count < 1000 { break }
            offset += 1000
        }
        defaults.set(latest, forKey: key)
        return out
    }
    func resetCursor() { if let boardID { defaults.removeObject(forKey: "crew.cursor.\(boardID)") } }

    // MARK: - HTTP

    struct HTTPError: LocalizedError { let code: Int; let body: String
        var errorDescription: String? {
            if body.contains("invalid") || body.contains("expired") { return "코드가 맞지 않거나 만료됐어요" }
            if let d = body.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                return (j["msg"] ?? j["message"] ?? j["error_description"]) as? String ?? body
            }
            return body
        }
    }

    private func get(_ path: String) async throws -> Data { try await request(path, method: "GET", raw: nil) }

    private func request<B: Encodable>(_ path: String, method: String = "POST", body: B, auth: Bool = true) async throws -> Data {
        try await request(path, method: method, raw: try JSONEncoder().encode(body), auth: auth)
    }

    private func request(_ path: String, method: String = "POST", raw: Data?, auth: Bool = true, headers: [String: String] = [:]) async throws -> Data {
        guard let baseURL else { throw HTTPError(code: 0, body: "서버 설정 없음") }
        if auth { try await refreshIfNeeded() }
        var r = URLRequest(url: URL(string: path, relativeTo: baseURL)!)
        r.httpMethod = method
        r.httpBody = raw
        r.timeoutInterval = 20
        r.setValue(anonKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let t = session?.accessToken { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let (d, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 && auth && session != nil {
            session?.expiresAt = .distantPast
            try await refreshIfNeeded()
            return try await request(path, method: method, raw: raw, auth: auth, headers: headers)
        }
        guard (200..<300).contains(code) else { throw HTTPError(code: code, body: String(data: d, encoding: .utf8) ?? "") }
        return d
    }
}

struct AnyEncodable: Encodable {
    private let enc: (Encoder) throws -> Void
    init<T: Encodable>(_ v: T?) {
        enc = { e in var c = e.singleValueContainer(); if let v { try c.encode(v) } else { try c.encodeNil() } }
    }
    func encode(to encoder: Encoder) throws { try enc(encoder) }
}

// MARK: - 웹과 같은 JSON 형식 (키 이름 ownerId · 날짜는 밀리초)

enum Wire {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        e.keyEncodingStrategy = .custom { keys in WireKey(keys.last!.stringValue.replacingOccurrences(of: "IDs", with: "Ids").replacingOccurrences(of: "ID", with: "Id")) }
        return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        d.keyDecodingStrategy = .custom { keys in
            let s = keys.last!.stringValue
            return WireKey(s.hasSuffix("Ids") ? String(s.dropLast(3)) + "IDs" : s.hasSuffix("Id") ? String(s.dropLast(2)) + "ID" : s)
        }
        return d
    }()

    /// 웹이 생략할 수 있는 값을 채워서 Swift 모델이 엄격하게 디코딩되도록
    static func normalize(_ data: Data, kind: Sync.Kind) -> Data {
        guard var o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return data }
        switch kind {
        case .pledge:
            o["isExample"] = o["isExample"] ?? false
            o["postponeCount"] = o["postponeCount"] ?? 0
            o["state"] = o["state"] ?? "todo"
        case .track:
            o["goals"] = o["goals"] ?? []; o["milestones"] = o["milestones"] ?? []; o["resting"] = o["resting"] ?? false
            if var ms = o["milestones"] as? [[String: Any]] {
                for i in ms.indices { ms[i]["doneWhen"] = ms[i]["doneWhen"] ?? ""; ms[i]["done"] = ms[i]["done"] ?? false }
                o["milestones"] = ms
            }
            if var gs = o["goals"] as? [[String: Any]] {
                for i in gs.indices { gs[i]["healthNote"] = gs[i]["healthNote"] ?? ""; gs[i]["health"] = gs[i]["health"] ?? "onTrack" }
                o["goals"] = gs
            }
        case .review:
            o["summary"] = o["summary"] ?? ""; o["comments"] = o["comments"] ?? []; o["questions"] = o["questions"] ?? []
        case .record:
            o["body"] = o["body"] ?? ""; o["comments"] = o["comments"] ?? []
        case .meeting:
            o["asyncMode"] = o["asyncMode"] ?? false; o["notes"] = o["notes"] ?? ""; o["place"] = o["place"] ?? "FaceTime"
            o["finalized"] = o["finalized"] ?? false
            if var ag = o["agenda"] as? [[String: Any]] {
                for i in ag.indices { ag[i]["carried"] = ag[i]["carried"] ?? false; ag[i]["done"] = ag[i]["done"] ?? false }
                o["agenda"] = ag
            } else { o["agenda"] = [] }
        }
        return (try? JSONSerialization.data(withJSONObject: o)) ?? data
    }
}

struct WireKey: CodingKey {
    var stringValue: String; var intValue: Int?
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { self.stringValue = "\(intValue)"; self.intValue = intValue }
}
