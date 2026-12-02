import AppIntents
import Foundation

/// Siri · 단축어: '오늘 약속 추가', '출근 시작', '퇴근'
struct AddPledgeIntent: AppIntent {
    static var title: LocalizedStringResource = "오늘 약속 추가"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .quickAction, object: "add") }
        return .result()
    }
}
struct CheckInIntent: AppIntent {
    static var title: LocalizedStringResource = "출근 시작"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .quickAction, object: "checkin") }
        return .result()
    }
}
struct CheckOutIntent: AppIntent {
    static var title: LocalizedStringResource = "퇴근"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .quickAction, object: "checkout") }
        return .result()
    }
}

struct BoardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddPledgeIntent(), phrases: ["\(.applicationName)에 약속 추가", "\(.applicationName) 약속"],
                    shortTitle: "약속 추가", systemImageName: "plus.circle")
        AppShortcut(intent: CheckInIntent(), phrases: ["\(.applicationName) 출근", "\(.applicationName)에서 출근 시작"],
                    shortTitle: "출근", systemImageName: "sunrise")
        AppShortcut(intent: CheckOutIntent(), phrases: ["\(.applicationName) 퇴근"],
                    shortTitle: "퇴근", systemImageName: "moon")
    }
}
