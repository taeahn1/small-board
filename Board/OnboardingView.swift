import SwiftUI
import AuthenticationServices

/// 첫 실행 60초: Sign in with Apple → 이름 → 첫 트랙 → 초대 링크 공유
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var step = Sync.shared.isSignedIn ? 1 : 0   // 로그인 후라면 환영 화면은 건너뜀
    @State private var name = ""
    @State private var color: MemberColor = .blue
    @State private var kind: TrackKind = .personal
    @State private var trackTitle = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step + 1), total: 4).tint(.accentColor).padding(.horizontal, 24).padding(.top, 12)
            TabView(selection: $step) {
                welcome.tag(0)
                profile.tag(1)
                firstTrack.tag(2)
                invite.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(DS.spring, value: step)
        }
        .background(Color(.systemGroupedBackground))
    }

    var welcome: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                ForEach(0..<3) { i in
                    Circle().fill([Color.blue, .orange, .green][i].gradient)
                        .frame(width: 70, height: 70)
                        .offset(x: CGFloat(i - 1) * 46)
                }
            }
            VStack(spacing: 10) {
                Text("Crew").font(.largeTitle.bold())
                Text("같이 일하고 같이 자라는\n우리끼리의 이사회").font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
            Spacer()
            Button { next() } label: {
                Text("시작하기").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .accessibilityIdentifier("onboardingNext")
        }
        .padding(24)
    }

    var profile: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("이사회에서 뭐라고\n부를까요?").font(.title.bold())
            TextField("이름", text: $name)
                .font(.title2)
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .focused($nameFocused)
                .accessibilityIdentifier("nameField")
            Text("내 색").font(.headline)
            Text("아바타 링 · 약속 칩 · 코멘트 하이라이트에 같은 색이 쓰여요").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                ForEach(MemberColor.allCases, id: \.self) { c in
                    Button { Haptic.tap(); withAnimation(DS.bouncy) { color = c } } label: {
                        Circle().fill(c.color.gradient).frame(width: 52, height: 52)
                            .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 3 : 0).padding(-4))
                            .overlay(Text(String(name.prefix(1))).font(.title3.bold()).foregroundStyle(.white))
                    }
                    .buttonStyle(Pressable())
                }
            }
            Spacer()
            Button { nameFocused = false; next() } label: { Text("다음").font(.headline).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("onboardingNext")
        }
        .padding(24)
        .onAppear { nameFocused = name.isEmpty }
    }

    var firstTrack: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("지금 진행 중인 일\n하나를 골라요").font(.title.bold())
            Text("공부, 앱 개발, 글쓰기, 독서 — 무엇이든 트랙이 돼요").foregroundStyle(.secondary)
            VStack(spacing: 10) {
                ForEach(TrackKind.allCases.filter { $0 != .blank && $0 != .shared }) { k in
                    Button { Haptic.tap(); kind = k } label: {
                        HStack(spacing: 14) {
                            Text(k.defaultEmoji).font(.title2)
                            VStack(alignment: .leading) {
                                Text(k.title).font(.headline).foregroundStyle(.primary)
                                Text(k.blurb).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: kind == k ? "checkmark.circle.fill" : "circle").foregroundStyle(kind == k ? Color.accentColor : Color(.tertiaryLabel))
                                .font(.title3)
                        }
                        .card(padding: 14)
                    }
                    .buttonStyle(Pressable(scale: 0.98))
                    .accessibilityIdentifier("kind-\(k.rawValue)")
                }
            }
            TextField("트랙 이름 · 예) \(kind == .exam ? "본2 순환기" : "수학 과외 앱")", text: $trackTitle)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            Spacer()
            Button { next() } label: { Text("다음").font(.headline).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .accessibilityIdentifier("onboardingNext")
        }
        .padding(24)
    }

    var invite: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "person.2.wave.2.fill").font(.system(size: 64)).foregroundStyle(.tint)
            Text("이사회 멤버를 초대해요").font(.title.bold())
            Text("링크를 누르면 바로 이 이사회로 들어와요.\n내 결과물을 누군가 기다리게 만드는 게 시작이에요.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            ShareLink(item: inviteURL, message: Text("우리 크루에 들어와요")) {
                Label("초대 링크 보내기", systemImage: "square.and.arrow.up").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("나중에 초대할게요") { finish() }
                .accessibilityIdentifier("onboardingDone")
        }
        .padding(24)
    }

    var inviteURL: URL { Sync.shared.inviteLink(UserDefaults.standard.string(forKey: "crew.inviteCode") ?? "demo") }

    func next() {
        Haptic.tap()
        if step == 3 { finish() } else { withAnimation(DS.spring) { step += 1 } }
    }

    func finish() {
        if let i = store.members.firstIndex(where: { $0.id == store.meID }) {
            store.members[i].name = name.isEmpty ? "나" : name
            store.members[i].color = color
        }
        if store.myTracks.isEmpty {
            store.addTrack(title: trackTitle.isEmpty ? kind.title : trackTitle, emoji: kind.defaultEmoji, kind: kind, members: [store.meID], decider: store.meID)
        }
        store.onboarded = true
        Haptic.success()
        store.save()
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("morningHour") private var morning = 9
    @AppStorage("eveningHour") private var evening = 21

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Avatar(member: store.me, size: 52, showRing: false)
                        VStack(alignment: .leading) {
                            Text(store.me.name).font(.title3.bold())
                            Text(store.boardName).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("내 색") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(MemberColor.allCases, id: \.self) { c in
                                Button {
                                    if let i = store.members.firstIndex(where: { $0.id == store.meID }) { store.members[i].color = c; store.save() }
                                } label: {
                                    Circle().fill(c.color).frame(width: 32, height: 32)
                                        .overlay(Circle().stroke(Color.primary, lineWidth: store.me.color == c ? 2.5 : 0).padding(-3))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                    }
                }
                Section {
                    Stepper("아침 출근 알림 \(morning)시", value: $morning, in: 5...12)
                    Stepper("저녁 마감 알림 \(evening)시", value: $evening, in: 17...24)
                } header: { Text("알림") } footer: {
                    Text("예약 알림은 하루 두 번뿐이에요. 즉시 알림은 24시간 안 리뷰 마감, 멘션, 이사회 시작만.")
                }
                .onChange(of: morning) { _, _ in Notifications.schedule(morning: morning, evening: evening) }
                .onChange(of: evening) { _, _ in Notifications.schedule(morning: morning, evening: evening) }
                Section {
                    TextField("이사회 이름", text: $store.boardName)
                        .onSubmit { Task { await Sync.shared.renameBoard(store.boardName) } }
                    if let code = UserDefaults.standard.string(forKey: "crew.inviteCode") {
                        ShareLink(item: Sync.shared.inviteLink(code), message: Text("우리 크루에 들어와요")) {
                            Label("초대 링크 보내기", systemImage: "person.badge.plus")
                        }
                        LabeledContent("초대 코드", value: code).textSelection(.enabled)
                    }
                } header: { Text("이사회") } footer: { Text("링크를 누르거나 앱·웹에서 코드를 입력하면 합류해요.") }
                if Sync.shared.isSignedIn {
                    Section("계정") {
                        LabeledContent("이메일", value: Sync.shared.email ?? "Apple 계정")
                        Button("이사회 바꾸기") { switchBoard() }
                        Button("로그아웃") { signOut() }
                        Button("계정 삭제…", role: .destructive) { confirmDelete = true }
                    }
                }
                Section {
                    LabeledContent("동기화", value: syncLabel)
                    ShareLink(item: store.tracks.map { store.markdown(for: $0.id) }.joined(separator: "\n\n---\n\n"),
                              preview: SharePreview("Crew.md")) {
                        Label("전체 마크다운 내보내기", systemImage: "square.and.arrow.up")
                    }
                } header: { Text("데이터는 우리 것") }
            }
            .navigationTitle("설정").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { store.save(); Task { await Sync.shared.renameBoard(store.boardName) }; dismiss() } } }
            .alert("계정을 삭제할까요?", isPresented: $confirmDelete) {
                Button("영구 삭제", role: .destructive) {
                    Task { @MainActor in
                        try? await Sync.shared.deleteAccount()
                        store.resetLocal(); store.signedInGate.toggle(); dismiss()
                    }
                }
                Button("취소", role: .cancel) {}
            } message: { Text("계정과 프로필이 영구 삭제되고 모든 이사회에서 나가요. 되돌릴 수 없어요.") }
        }
    }

    @State private var confirmDelete = false

    var syncLabel: String {
        guard Sync.shared.isConfigured else { return "이 기기에만 저장" }
        guard Sync.shared.isSignedIn else { return "로그인 필요" }
        switch Sync.shared.status {
        case .ok: return "켜짐 · 최신"
        case .syncing: return "보내는 중…"
        case .offline: return "오프라인 · 연결되면 자동 전송"
        case .off: return "켜짐"
        }
    }

    func signOut() {
        Sync.shared.signOut(); store.resetLocal(); store.signedInGate.toggle(); dismiss()
    }
    func switchBoard() {
        Sync.shared.boardID = nil; store.resetLocal(); store.signedInGate.toggle(); dismiss()
    }
}
