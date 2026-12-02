import SwiftUI
import UserNotifications
import AppIntents

@main
struct BoardApp: App {
    @State private var store: Store
    @State private var router = Router()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        let args = ProcessInfo.processInfo.arguments
        let s = Store(demo: args.contains("-demo"), reset: args.contains("-reset"))
        if args.contains("-onboarded") { s.onboarded = true }
        if args.contains("-demo") { UserDefaults.standard.set("a1b2c3d4e5f6", forKey: "crew.inviteCode") }
        if args.contains("-advanced") { UserDefaults.standard.set(true, forKey: "advanced") }
        if args.contains("-simple") { UserDefaults.standard.set(false, forKey: "advanced") }
        if args.contains("-fresh") { s.onboarded = false }
        _store = State(initialValue: s)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .onOpenURL { router.handle($0, store: store) }
                .onReceive(NotificationCenter.default.publisher(for: .quickAction)) { n in
                    if let t = n.object as? String, let u = URL(string: "smallboard://\(t)") { router.handle(u, store: store) }
                }
        }
    }
}

extension Notification.Name { static let quickAction = Notification.Name("quickAction") }

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if !ProcessInfo.processInfo.arguments.contains("-demo") {
            UNUserNotificationCenter.current().delegate = self
            Notifications.setup()
        }
        return true
    }

    /// 알림 동작 버튼: 앱을 열지 않고 처리
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let target: String? = switch response.actionIdentifier {
        case "KEEP": "checkin"
        case "EDIT": "checkin"
        case "CLOSE": "checkout"
        case "DONE": "complete?id=\(response.notification.request.content.userInfo["id"] as? String ?? "")"
        default: nil
        }
        if let target {
            await MainActor.run { NotificationCenter.default.post(name: .quickAction, object: target) }
        }
    }

    func application(_ application: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .quickAction, object: item.type) }
        }
        let c = UISceneConfiguration(name: nil, sessionRole: s.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        NotificationCenter.default.post(name: .quickAction, object: item.type)
        completionHandler(true)
    }
}

enum Tab: Hashable { case today, tracks, board, lounge }

enum SheetRoute: Identifiable, Hashable {
    case add, checkIn, closeDay, complete(UUID), review(pledge: UUID?, record: UUID?, title: String)
    case newTrack, shareLink, settings, member(UUID), answer(UUID), meeting(UUID), newRecord(RecordKind, UUID?)
    var id: String { String(describing: self) }
}

@Observable
final class Router {
    var tab: Tab = .today
    var sheet: SheetRoute?

    /// smallboard://add · checkin · checkout · complete?id= · join?c=
    func handle(_ url: URL, store: Store) {
        let host = url.host() ?? ""
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        switch host {
        case "add": tab = .today; sheet = .add
        case "checkin": tab = .today; sheet = store.hasCheckedInToday ? nil : .checkIn
            if store.hasCheckedInToday { store.startFocus(pledgeID: nil) }
        case "checkout": tab = .today; sheet = .closeDay
        case "complete":
            if let s = q.first(where: { $0.name == "id" })?.value, let id = UUID(uuidString: s) { tab = .today; sheet = .complete(id) }
        case "share": tab = .lounge; sheet = .shareLink
        case "auth-callback":
            Task { @MainActor in
                do { try await Sync.shared.handleAuthCallback(url) } catch { store.showToast(error.localizedDescription) }
                store.signedInGate.toggle()
            }
        case "join":
            guard let c = q.first(where: { $0.name == "c" })?.value else { break }
            if Sync.shared.isSignedIn, let uid = Sync.shared.userID {
                Task { @MainActor in
                    guard let b = try? await Sync.shared.joinBoard(code: c) else { return }
                    if Sync.shared.boardID != b.id { store.resetLocal() }
                    await store.connect(board: b, userID: uid)
                    UserDefaults.standard.set(b.invite_code, forKey: "crew.inviteCode")
                    store.signedInGate.toggle()
                    store.showToast("\(b.name)에 합류했어요")
                }
            } else {
                PendingJoin.code = c
                store.signedInGate.toggle()
            }
        default: break
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("advanced") private var advanced = false

    /// 서버 설정이 있으면 로그인 + 이사회가 있어야 들어간다 (데모 모드는 예외)
    var needsAuth: Bool {
        _ = store.signedInGate
        return !store.demo && Sync.shared.isConfigured && (!Sync.shared.isSignedIn || Sync.shared.boardID == nil)
    }

    var body: some View {
        @Bindable var router = router
        Group {
            if needsAuth {
                AuthView()
            } else if store.onboarded && !advanced {
                TabView(selection: $router.tab) {     // 단순 모드: 오늘 · 공유
                    HomeView().tabItem { Label("오늘", systemImage: "checklist") }.tag(Tab.today)
                    LoungeView(simple: true).tabItem { Label("공유", systemImage: "square.and.arrow.up.on.square") }.tag(Tab.lounge)
                }
                .sheet(item: $router.sheet) { SheetHost(route: $0) }
            } else if store.onboarded {
                TabView(selection: $router.tab) {
                    TodayView().tabItem { Label("오늘", systemImage: "sun.max") }.tag(Tab.today)
                    BoardView().tabItem { Label("이사회", systemImage: "person.3") }.tag(Tab.board)
                        .badge(store.inbox.filter(\.isOpen).count)
                    LoungeView().tabItem { Label("라운지", systemImage: "cup.and.saucer") }.tag(Tab.lounge)
                }
                .sheet(item: $router.sheet) { SheetHost(route: $0) }
            } else {
                OnboardingView()
            }
        }
        .overlay(alignment: .bottom) {
            if let t = store.toast {
                UndoToast(text: t) { store.undo() }
                    .padding(.bottom, 58)
            }
        }
        .onShake { store.undo() }
        // 앱이 켜져 있는 동안 10초마다 동기화 (포그라운드로 돌아오면 바로 한 번)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await store.refresh()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
}

struct SheetHost: View {
    let route: SheetRoute
    var body: some View {
        switch route {
        case .add: QuickAddSheet()
        case .checkIn: CheckInSheet()
        case .closeDay: CloseDaySheet()
        case .complete(let id): CompleteSheet(pledgeID: id)
        case .review(let p, let r, let t): ReviewRequestSheet(pledgeID: p, recordID: r, title: t)
        case .newTrack: NewTrackSheet()
        case .shareLink: ShareLinkSheet()
        case .settings: SettingsView()
        case .member(let id): MemberSheet(memberID: id)
        case .answer(let id): AnswerReviewView(reviewID: id)
        case .meeting(let id): MeetingView(meetingID: id)
        case .newRecord(let kind, let track): NewRecordSheet(kind: kind, trackID: track)
        }
    }
}

/// 모든 탭 공통: 왼쪽 위 아바타(프로필·설정), 오른쪽 위 + (새로 만들기)
struct TabChrome: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var plus: SheetRoute
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { router.sheet = .settings } label: {
                    ZStack(alignment: .bottomTrailing) {
                        Avatar(member: store.me, size: 28, showRing: false)
                        // 동기화 상태: 작은 점 하나
                        Circle().fill(Sync.shared.isSignedIn ? Color.green : Color.secondary.opacity(0.4))
                            .frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.5))
                    }
                }
                .accessibilityLabel("프로필과 설정")
                .accessibilityIdentifier("profileButton")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { Haptic.tap(); router.sheet = plus } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold))
                }
                .accessibilityLabel("새로 만들기")
                .accessibilityIdentifier("plusButton")
            }
        }
    }
}
extension View { func tabChrome(_ plus: SheetRoute) -> some View { modifier(TabChrome(plus: plus)) } }

// MARK: - 흔들어서 실행 취소

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .deviceShaken, object: nil) }
        super.motionEnded(motion, with: event)
    }
}
extension Notification.Name { static let deviceShaken = Notification.Name("deviceShaken") }
extension View {
    func onShake(_ action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .deviceShaken)) { _ in action() }
    }
}
