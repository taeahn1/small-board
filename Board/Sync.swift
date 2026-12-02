import Foundation
import AuthenticationServices

/// Supabase 동기화 (REST · PostgREST). 앱은 로컬 우선이고, 서버 설정(SUPABASE_URL/ANON_KEY)이 비어 있으면 로컬 전용으로 동작한다.
/// 같은 DB를 데스크탑 웹이 그대로 쓴다 (supabase/schema.sql).
final class Sync {
    static let shared = Sync()

    let baseURL: URL?
    let anonKey: String
    private(set) var accessToken: String? {
        didSet { UserDefaults(suiteName: AppGroup.id)?.set(accessToken, forKey: "sb.token") }
    }
    var boardID: String? {
        get { UserDefaults(suiteName: AppGroup.id)?.string(forKey: "sb.board") }
        set { UserDefaults(suiteName: AppGroup.id)?.set(newValue, forKey: "sb.board") }
    }
    private var pushTask: Task<Void, Never>?

    var isConfigured: Bool { baseURL != nil && !anonKey.isEmpty }
    var isSignedIn: Bool { accessToken != nil }

    private init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let url = (info["SupabaseURL"] as? String) ?? ""
        baseURL = url.isEmpty ? nil : URL(string: url)
        anonKey = (info["SupabaseAnonKey"] as? String) ?? ""
        accessToken = UserDefaults(suiteName: AppGroup.id)?.string(forKey: "sb.token")
    }

    // MARK: Sign in with Apple → Supabase 세션

    func signIn(idToken: String, nonce: String?) async throws {
        guard let baseURL else { return }
        var req = URLRequest(url: baseURL.appendingPathComponent("auth/v1/token").appending(queryItems: [.init(name: "grant_type", value: "id_token")]))
        req.httpMethod = "POST"
        req.setValue(anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: String] = ["provider": "apple", "id_token": idToken]
        if let nonce { body["nonce"] = nonce }
        req.httpBody = try JSONEncoder().encode(body)
        let (data, _) = try await URLSession.shared.data(for: req)
        struct R: Decodable { let access_token: String }
        accessToken = try JSONDecoder().decode(R.self, from: data).access_token
    }

    func joinBoard(code: String) async throws {
        let data = try await rpc("join_board", ["code": code])
        boardID = String(data: data, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\" \n"))
    }

    // MARK: 변경분 push (디바운스 · 같은 id upsert라 여러 번 와도 한 번 반영)

    func enqueueChanges(from store: Store) {
        guard isConfigured, isSignedIn, boardID != nil, !store.demo else { return }
        let pledges = store.pledges.filter { !$0.isExample }
        let tracks = store.tracks
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            try? await self.upsert("tracks", tracks.map { self.row($0) })
            try? await self.upsert("pledges", pledges.map { self.row($0) })
        }
    }

    private func row(_ t: Track) -> [String: AnyEncodable] {
        ["id": .init(t.id.uuidString), "board_id": .init(boardID), "title": .init(t.title), "emoji": .init(t.emoji),
         "kind": .init(t.kind.rawValue), "owner_ids": .init(t.ownerIDs.map(\.uuidString)), "resting": .init(t.resting)]
    }
    private func row(_ p: Pledge) -> [String: AnyEncodable] {
        let f = ISO8601DateFormatter()
        return ["id": .init(p.id.uuidString), "track_id": .init(p.trackID.uuidString), "owner_id": .init(p.ownerID.uuidString),
                "title": .init(p.title), "due_on": .init(p.due.map { String(f.string(from: $0).prefix(10)) }),
                "state": .init(p.state.rawValue), "artifact_kind": .init(p.artifact?.kind.rawValue), "artifact": .init(p.artifact?.value),
                "postpone_count": .init(p.postponeCount), "drop_reason": .init(p.dropReason)]
    }

    private func upsert(_ table: String, _ rows: [[String: AnyEncodable]]) async throws {
        guard let baseURL, !rows.isEmpty else { return }
        var req = authed(baseURL.appendingPathComponent("rest/v1/\(table)"))
        req.httpMethod = "POST"
        req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        req.httpBody = try JSONEncoder().encode(rows)
        _ = try await URLSession.shared.data(for: req)
    }
    private func rpc(_ fn: String, _ args: [String: String]) async throws -> Data {
        guard let baseURL else { return Data() }
        var req = authed(baseURL.appendingPathComponent("rest/v1/rpc/\(fn)"))
        req.httpMethod = "POST"
        req.httpBody = try JSONEncoder().encode(args)
        return try await URLSession.shared.data(for: req).0
    }
    private func authed(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue(anonKey, forHTTPHeaderField: "apikey")
        // publishable 키는 JWT가 아니라서 Bearer로 보내지 않는다. 로그인 세션이 있을 때만 사용자 토큰을 붙인다.
        if let accessToken { r.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization") }
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return r
    }
}

struct AnyEncodable: Encodable {
    private let enc: (Encoder) throws -> Void
    init<T: Encodable>(_ v: T?) {
        enc = { e in var c = e.singleValueContainer(); if let v { try c.encode(v) } else { try c.encodeNil() } }
    }
    func encode(to encoder: Encoder) throws { try enc(encoder) }
}
