import Foundation
import UserNotifications

/// 알림이 많으면 앱을 지운다. 예약 알림은 아침·저녁 두 번. 알림마다 바로 처리할 동작 버튼.
enum Notifications {
    static func setup() {
        let c = UNUserNotificationCenter.current()
        let morning = UNNotificationCategory(identifier: "MORNING", actions: [
            UNNotificationAction(identifier: "KEEP", title: "어제 남은 것 그대로", options: []),
            UNNotificationAction(identifier: "EDIT", title: "수정", options: [.foreground]),
        ], intentIdentifiers: [])
        let evening = UNNotificationCategory(identifier: "EVENING", actions: [
            UNNotificationAction(identifier: "CLOSE", title: "마감하기", options: [.foreground]),
        ], intentIdentifiers: [])
        let pledge = UNNotificationCategory(identifier: "PLEDGE", actions: [
            UNNotificationAction(identifier: "DONE", title: "완료", options: [.foreground]),
            UNNotificationAction(identifier: "TOMORROW", title: "내일로", options: []),
        ], intentIdentifiers: [])
        c.setNotificationCategories([morning, evening, pledge])
        c.requestAuthorization(options: [.alert, .sound, .badge, .timeSensitive]) { ok, _ in
            if ok { schedule(morning: UserDefaults.standard.object(forKey: "morningHour") as? Int ?? 9,
                             evening: UserDefaults.standard.object(forKey: "eveningHour") as? Int ?? 21) }
        }
    }

    static func schedule(morning: Int, evening: Int) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ["morning", "evening"])
        func add(_ id: String, _ hour: Int, _ title: String, _ body: String, _ cat: String) {
            let content = UNMutableNotificationContent()
            content.title = title; content.body = body; content.categoryIdentifier = cat
            content.threadIdentifier = "daily"
            var dc = DateComponents(); dc.hour = hour % 24
            c.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)))
        }
        add("morning", morning, "출근할 시간이에요 ☀️", "길게 눌러 어제 남은 약속을 그대로 이어가요", "MORNING")
        add("evening", evening, "오늘 마감 🌙", "완료·미룸·버림으로 정리하고 이사회에 공유해요", "EVENING")
    }
}
