import SwiftUI
import AuthenticationServices

/// 로그인(이메일 6자리 코드 · Apple) → 이사회 선택 · 만들기 · 초대 코드로 합류
struct AuthView: View {
    @Environment(Store.self) private var store
    @State private var step: Step = Sync.shared.isSignedIn ? .board : .email
    @State private var email = ""
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    @State private var boards: [Sync.BoardRow]?
    @State private var boardName = "우리 크루"
    @State private var joinCode = PendingJoin.code ?? ""
    @FocusState private var focus: Field?

    enum Step { case email, code, board }
    enum Field { case email, code, join, create }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch step {
                    case .email: emailStep
                    case .code: codeStep
                    case .board: boardStep
                    }
                    if let error {
                        Text(error).font(.subheadline).foregroundStyle(.red).transition(.opacity)
                    }
                }
                .padding(24)
                .animation(DS.spring, value: step)
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
        }
    }

    // MARK: 이메일

    var emailStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Logo().padding(.top, 40)
            VStack(alignment: .leading, spacing: 6) {
                Text("Crew").font(.largeTitle.bold())
                Text("같이 일하고 같이 자라는\n우리끼리의 이사회").font(.title3).foregroundStyle(.secondary)
            }
            TextField("이메일", text: $email)
                .textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(.title3).padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .focused($focus, equals: .email)
                .submitLabel(.send).onSubmit(sendCode)
                .accessibilityIdentifier("emailField")
            Text("웹과 같은 이메일로 로그인하면 같은 계정이에요. 비밀번호 없이 6자리 코드를 보내 드려요.")
                .font(.footnote).foregroundStyle(.secondary)
            Button(action: sendCode) {
                Group { if busy { ProgressView().tint(.white) } else { Text("코드 받기").font(.headline) } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).tint(Color(red: 0.04, green: 0.04, blue: 0.05))
            .disabled(!email.contains("@") || busy)
            .accessibilityIdentifier("sendCode")

            HStack { Rectangle().frame(height: 1).foregroundStyle(Color(.separator)); Text("또는").font(.caption).foregroundStyle(.secondary); Rectangle().frame(height: 1).foregroundStyle(Color(.separator)) }
            SignInWithAppleButton(.continue) { $0.requestedScopes = [.fullName, .email] } onCompletion: { r in
                guard case .success(let auth) = r, let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                      let token = cred.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
                run { try await Sync.shared.signInWithApple(idToken: token); step = .board }
            }
            .signInWithAppleButtonStyle(.whiteOutline)
            .frame(height: 50)
            Text("웹에서도 같은 계정을 쓰려면 Apple 로그인 때 ‘나의 이메일 공유’를 고르거나, 이메일 코드로 로그인하세요.")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .onAppear { focus = .email }
    }

    // MARK: 코드

    var codeStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "envelope.badge").font(.system(size: 44)).foregroundStyle(.tint).padding(.top, 40)
            Text("메일을 확인해 주세요").font(.title.bold())
            Text("\(email)로 로그인 메일을 보냈어요.\n이 아이폰에서 메일을 열고 링크를 누르면 바로 로그인돼요.").foregroundStyle(.secondary)
            Button { if let u = URL(string: "message://") { UIApplication.shared.open(u) } } label: {
                Label("메일 앱 열기", systemImage: "envelope.open").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Text("메일에 6자리 코드가 있다면 아래에 입력해도 돼요.").font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
            TextField("000000", text: $code)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                .multilineTextAlignment(.center).kerning(10)
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .focused($focus, equals: .code)
                .accessibilityIdentifier("codeField")
                .onChange(of: code) { _, v in
                    let digits = String(v.filter(\.isNumber).prefix(6))
                    if digits != v { code = digits }
                    if digits.count == 6 { run { try await Sync.shared.verify(email: email, code: digits); step = .board } }
                }
            if busy { ProgressView().frame(maxWidth: .infinity) }
            HStack {
                Button("← 이메일 바꾸기") { code = ""; step = .email }
                Spacer()
                Button("코드 다시 받기") { run { try await Sync.shared.sendCode(email: email) } }
            }
            .font(.subheadline)
        }
        .onChange(of: Sync.shared.isSignedIn) { _, signedIn in if signedIn { step = .board } }
    }

    // MARK: 이사회

    var boardStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("이사회").font(.title.bold()).padding(.top, 40)
            if let e = Sync.shared.email { Text(e).foregroundStyle(.secondary) }
            if boards == nil { ProgressView().frame(maxWidth: .infinity) }
            ForEach(boards ?? []) { b in
                Button { run { await store.connect(board: b, userID: Sync.shared.userID!); finish(b, isNew: false) } } label: {
                    HStack {
                        Image(systemName: "person.3.fill").foregroundStyle(.tint)
                        Text(b.name).font(.headline).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .card()
                }
                .buttonStyle(Pressable(scale: 0.98))
            }
            Text("초대 코드로 합류").font(.headline).padding(.top, 8)
            HStack {
                TextField("초대 코드", text: $joinCode).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(14).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .focused($focus, equals: .join)
                Button("합류") { run { let b = try await Sync.shared.joinBoard(code: joinCode); await store.connect(board: b, userID: Sync.shared.userID!); finish(b, isNew: true) } }
                    .buttonStyle(.bordered).controlSize(.large).disabled(joinCode.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("새 이사회 만들기").font(.headline).padding(.top, 8)
            HStack {
                TextField("이름", text: $boardName)
                    .padding(14).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .focused($focus, equals: .create)
                Button("만들기") { run { let b = try await Sync.shared.createBoard(name: boardName); await store.connect(board: b, userID: Sync.shared.userID!); finish(b, isNew: true) } }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(boardName.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("createBoard")
            }
            Button("다른 계정으로 로그인") { Sync.shared.signOut(); boards = nil; step = .email }
                .font(.subheadline).padding(.top, 12)
        }
        .task { boards = (try? await Sync.shared.myBoards()) ?? [] }
    }

    // MARK: -

    func sendCode() {
        guard email.contains("@") else { return }
        run { try await Sync.shared.sendCode(email: email); step = .code }
    }

    func finish(_ b: Sync.BoardRow, isNew: Bool) {
        UserDefaults.standard.set(b.invite_code, forKey: "crew.inviteCode")
        PendingJoin.code = nil
        // 처음 들어온 이사회면 이름·색·첫 트랙 온보딩으로
        store.onboarded = !isNew && !store.myTracks.isEmpty
        if isNew, let e = Sync.shared.email, store.me.name == "나", let i = store.members.firstIndex(where: { $0.id == store.meID }) {
            store.members[i].name = String(e.split(separator: "@").first ?? "")
        }
        store.signedInGate.toggle()
        store.save()
    }

    func run(_ f: @escaping () async throws -> Void) {
        Task { @MainActor in
            busy = true; error = nil
            do { try await f() } catch { self.error = error.localizedDescription; Haptic.warn() }
            busy = false
        }
    }
}

/// 초대 링크로 앱이 열렸는데 아직 로그인 전이면 코드를 잠시 보관
enum PendingJoin {
    static var code: String? {
        get { UserDefaults.standard.string(forKey: "crew.pendingJoin") }
        set { UserDefaults.standard.set(newValue, forKey: "crew.pendingJoin") }
    }
}

struct Logo: View {
    var size: CGFloat = 64
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(Color(red: 0.04, green: 0.04, blue: 0.05))
            Text("C").font(.system(size: size * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Circle().fill(Color(red: 0.18, green: 0.70, blue: 0.35)).frame(width: size * 0.12).padding(size * 0.2)
        }
        .frame(width: size, height: size)
    }
}
