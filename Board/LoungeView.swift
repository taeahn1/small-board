import SwiftUI
import LinkPresentation

/// 라운지: 같이 자라기 — 소식 공유 · 독서·영상 토론 · 글
struct LoungeView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var filter = 0
    var simple = false   // 단순 모드: '공유' 탭 = 소식만

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !simple {
                        Picker("", selection: $filter) { Text("소식").tag(0); Text("토론").tag(1); Text("글").tag(2) }
                            .pickerStyle(.segmented)
                    }
                    switch filter {
                    case 0: feed
                    case 1: discussions
                    default: writings
                    }
                }
                .padding(16)
                .animation(DS.spring, value: filter)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(simple ? "공유" : "라운지")
            .navigationDestination(for: UUID.self) { RecordDetailView(recordID: $0) }
            .tabChrome(.shareLink)
        }
    }

    var feed: some View {
        let links = store.records.filter { $0.kind == .link }.sorted { $0.createdAt > $1.createdAt }
        return VStack(spacing: 12) {
            if links.isEmpty { EmptyHint(symbol: "link", text: "링크를 붙이고 왜 공유하는지 한 줄 남겨요") }
            ForEach(links) { r in NavigationLink(value: r.id) { RecordCard(record: r) }.buttonStyle(Pressable(scale: 0.98)) }
        }
    }

    var discussions: some View {
        let ts = store.tracks.filter { $0.kind == .discussion }
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(ts) { t in
                let notes = store.records.filter { $0.trackID == t.id && $0.kind == .discussionNote }
                let locked = (t.discussionDate ?? .distantPast) > .now
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(t.emoji).font(.largeTitle)
                        VStack(alignment: .leading) {
                            Text(t.title).font(.headline)
                            if let d = t.discussionDate { Text("토론일 \(d.dueLabel)").font(.subheadline).foregroundStyle(.secondary) }
                        }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        ForEach(t.ownerIDs.compactMap { store.member($0) }) { m in
                            let wrote = notes.contains { $0.authorID == m.id }
                            VStack(spacing: 3) {
                                Avatar(member: m, size: 30, showRing: false).opacity(wrote ? 1 : 0.35)
                                Image(systemName: wrote ? "checkmark.circle.fill" : "circle.dashed").font(.caption2)
                                    .foregroundStyle(wrote ? .green : .secondary)
                            }
                        }
                        Spacer()
                    }
                    if locked {
                        Label("토론일까지 서로의 메모는 잠겨 있어요 (먼저 보면 생각이 오염되니까)", systemImage: "lock.fill")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(notes) { n in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(n.title).font(.subheadline.weight(.semibold))
                                Text(n.body).font(.subheadline)
                                Text(store.member(n.authorID)?.name ?? "").font(.caption).foregroundStyle(store.member(n.authorID)?.color.color ?? .secondary)
                            }
                        }
                    }
                    Button { router.sheet = .newRecord(.discussionNote, t.id) } label: {
                        Label(notes.contains { $0.authorID == store.meID } ? "내 메모 더하기" : "내 메모 쓰기", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .card()
            }
            if ts.isEmpty { EmptyHint(symbol: "bubble.left.and.text.bubble.right", text: "트랙 탭에서 ‘독서·영상 토론’ 트랙을 열어요") }
        }
    }

    var writings: some View {
        let ws = store.records.filter { $0.kind == .writing }.sorted { $0.createdAt > $1.createdAt }
        return VStack(spacing: 12) {
            Button { router.sheet = .newRecord(.writing, nil) } label: {
                Label("새 글 쓰기", systemImage: "square.and.pencil").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            ForEach(ws) { r in NavigationLink(value: r.id) { RecordCard(record: r) }.buttonStyle(Pressable(scale: 0.98)) }
        }
    }
}

struct RecordCard: View {
    @Environment(Store.self) private var store
    let record: Record
    var body: some View {
        let author = store.member(record.authorID)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let author { Avatar(member: author, size: 24, showRing: false) }
                Text(author?.name ?? "").font(.subheadline.weight(.semibold))
                Text("· \(record.kind.label)").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(record.createdAt.formatted(.relative(presentation: .named).locale(Locale(identifier: "ko_KR"))))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let why = record.why {
                Text(why).font(.body)
            }
            if let url = record.url {
                LinkPreviewView(url: url, title: record.title, timestamp: record.timestamp)
            } else {
                Text(record.title).font(.headline)
                if !record.body.isEmpty { Text(record.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
            }
            if !record.comments.isEmpty {
                Label("\(record.comments.count)", systemImage: "bubble.left").font(.caption).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct LinkPreviewView: View {
    let url: String
    let title: String
    var timestamp: Int?
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isYouTube ? Color.red.gradient : Color.accentColor.gradient)
                .frame(width: 64, height: 64)
                .overlay(Image(systemName: isYouTube ? "play.fill" : "link").font(.title3).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(2)
                HStack(spacing: 6) {
                    Text(URL(string: url)?.host() ?? url).lineLimit(1)
                    if let t = timestamp { Text("▶︎ \(t / 60):" + String(format: "%02d", t % 60)).foregroundStyle(.red) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    var isYouTube: Bool { url.contains("youtu") }
}

// MARK: - 기록 상세 (스레드 · 타임스탬프 메모)

struct RecordDetailView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL
    let recordID: UUID
    @State private var reply = ""
    @State private var stampMin = ""

    var body: some View {
        if let r = store.records.first(where: { $0.id == recordID }) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(r.kind.label, systemImage: r.kind.symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(r.title).font(.title2.bold())
                        if let why = r.why { Text(why).font(.body) }
                        if let u = r.url {
                            Button { if let url = URL(string: jump(u, r.timestamp)) { openURL(url) } } label: {
                                LinkPreviewView(url: u, title: r.title, timestamp: r.timestamp)
                            }
                            .buttonStyle(.plain)
                        }
                        if !r.body.isEmpty { Text(r.body).font(.body).textSelection(.enabled) }
                    }
                    .listRowBackground(Color.clear)
                }
                Section("스레드") {
                    if r.comments.isEmpty { Text("첫 코멘트를 남겨요").foregroundStyle(.secondary) }
                    ForEach(r.comments) { c in
                        HStack(alignment: .top, spacing: 10) {
                            if let m = store.member(c.authorID) { Avatar(member: m, size: 26, showRing: false) }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(store.member(c.authorID)?.name ?? "").font(.subheadline.weight(.semibold))
                                    if let a = c.anchor, let s = Int(a), let u = r.url {
                                        Button("▶︎ \(s / 60):" + String(format: "%02d", s % 60)) {
                                            if let url = URL(string: jump(u, s)) { openURL(url) }
                                        }
                                        .font(.caption.weight(.semibold)).foregroundStyle(.red).buttonStyle(.borderless)
                                    }
                                }
                                Text(c.body).font(.subheadline)
                            }
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.sheet = .review(pledge: nil, record: r.id, title: r.title) } label: {
                        Label("리뷰 요청", systemImage: "person.badge.clock")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    if r.url?.contains("youtu") == true {
                        TextField("분:초", text: $stampMin).frame(width: 56).keyboardType(.numbersAndPunctuation)
                            .padding(8).background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    TextField("코멘트", text: $reply, axis: .vertical)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                    Button {
                        store.comment(on: r.id, reply, anchor: seconds(stampMin).map(String.init))
                        reply = ""; stampMin = ""
                    } label: { Image(systemName: "arrow.up.circle.fill").font(.title) }
                    .disabled(reply.isEmpty)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.bar)
            }
        }
    }

    func seconds(_ s: String) -> Int? {
        let p = s.split(separator: ":").compactMap { Int($0) }
        guard !p.isEmpty else { return nil }
        return p.count == 2 ? p[0] * 60 + p[1] : p[0] * 60
    }
    func jump(_ url: String, _ t: Int?) -> String {
        guard let t else { return url }
        return url + (url.contains("?") ? "&" : "?") + "t=\(t)"
    }
}

// MARK: - 링크 공유 (왜 공유하는지 한 줄 필수)

struct ShareLinkSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var title = ""
    @State private var why = ""
    @State private var loading = false
    @State private var trackID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("링크 붙여넣기", text: $url).keyboardType(.URL).textInputAutocapitalization(.never)
                        .onChange(of: url) { _, v in fetchTitle(v) }
                        .accessibilityIdentifier("shareURL")
                    if loading { ProgressView() }
                    if !title.isEmpty { LinkPreviewView(url: url, title: title, timestamp: timestamp(url)) }
                }
                Section {
                    TextField("왜 공유하나요? (필수)", text: $why, axis: .vertical).accessibilityIdentifier("shareWhy")
                } footer: { Text("한 줄이면 충분해요. 이유가 있어야 대화가 시작돼요.") }
                Section("어디에") {
                    Picker("공유 위치", selection: $trackID) {
                        Text("라운지").tag(UUID?.none)
                        ForEach(store.tracks) { Text("\($0.emoji) \($0.title)").tag(UUID?.some($0.id)) }
                    }
                }
            }
            .navigationTitle("소식 공유").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("공유") {
                        store.addRecord(Record(trackID: trackID, authorID: store.meID, kind: .link, title: title.isEmpty ? url : title,
                                               url: url, why: why, timestamp: timestamp(url)))
                        dismiss()
                    }
                    .disabled(url.isEmpty || why.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("confirmShare")
                }
            }
            .onAppear { if let u = UIPasteboard.general.url { url = u.absoluteString } }
        }
        .presentationDetents([.medium, .large])
    }

    /// 유튜브 URL의 t= 정보는 타임스탬프로 자동 저장
    func timestamp(_ s: String) -> Int? {
        guard let q = URLComponents(string: s)?.queryItems?.first(where: { $0.name == "t" })?.value else { return nil }
        return Int(q.trimmingCharacters(in: CharacterSet(charactersIn: "s")))
    }

    func fetchTitle(_ s: String) {
        guard let u = URL(string: s), u.scheme?.hasPrefix("http") == true else { return }
        loading = true
        LPMetadataProvider().startFetchingMetadata(for: u) { meta, _ in
            DispatchQueue.main.async {
                loading = false
                title = meta?.title ?? u.host() ?? s
            }
        }
    }
}

// MARK: - 새 기록 (메모 · 결정 · 글 · 토론 메모)

struct NewRecordSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let kind: RecordKind
    let trackID: UUID?
    @State private var title = ""
    @State private var bodyText = ""
    @State private var track: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(kind == .decision ? "무엇을 결정했나" : "제목", text: $title).font(.headline)
                    TextField(kind == .decision ? "왜 · 누가 (나중에 다시 논쟁하지 않게)" : "내용", text: $bodyText, axis: .vertical)
                        .lineLimit(6...20)
                }
                Section {
                    Picker("트랙", selection: $track) {
                        Text("없음").tag(UUID?.none)
                        ForEach(store.tracks) { Text("\($0.emoji) \($0.title)").tag(UUID?.some($0.id)) }
                    }
                }
                if kind == .discussionNote {
                    Section { Label("토론일 전까지 다른 멤버에게 보이지 않아요", systemImage: "lock") }
                }
            }
            .navigationTitle(kind.label).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        store.addRecord(Record(trackID: track, authorID: store.meID, kind: kind, title: title, body: bodyText,
                                               revealAt: kind == .discussionNote ? store.track(track)?.discussionDate : nil))
                        dismiss()
                    }
                    .disabled(title.isEmpty)
                }
            }
        }
        .onAppear { track = trackID ?? store.lastTrackID }
    }
}
