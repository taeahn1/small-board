import Foundation

/// '금요일까지', '내일', '이번 사이클', '3일 뒤', '12/5' 같은 말을 날짜로 바꾼다.
/// 반환값: (날짜, 문장에서 날짜 표현을 뺀 나머지 제목)
enum NaturalDate {
    static let weekdays: [(String, Int)] = [("일요일", 1), ("월요일", 2), ("화요일", 3), ("수요일", 4), ("목요일", 5), ("금요일", 6), ("토요일", 7),
                                           ("일욜", 1), ("월욜", 2), ("화욜", 3), ("수욜", 4), ("목욜", 5), ("금욜", 6), ("토욜", 7)]

    static func parse(_ text: String, cycleEnd: Date? = nil, now: Date = .now) -> (date: Date, phrase: String, rest: String)? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let suffix = #"(\s*(까지|에|마감))?"#

        func hit(_ pattern: String) -> Range<String.Index>? {
            text.range(of: pattern + suffix, options: .regularExpression)
        }
        func result(_ date: Date, _ r: Range<String.Index>) -> (Date, String, String) {
            var rest = text
            rest.removeSubrange(r)
            rest = rest.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
            return (date, String(text[r]).trimmingCharacters(in: .whitespaces), rest)
        }

        if let r = hit("오늘") { return result(today, r) }
        if let r = hit("내일") { return result(cal.date(byAdding: .day, value: 1, to: today)!, r) }
        if let r = hit("모레") { return result(cal.date(byAdding: .day, value: 2, to: today)!, r) }
        if let r = hit("이번 ?사이클"), let end = cycleEnd { return result(cal.startOfDay(for: end), r) }
        if let r = hit("이번 ?주말") {
            return result(next(weekday: 7, from: today, cal: cal, allowToday: true), r)
        }
        if let r = text.range(of: #"(\d{1,2})일 ?(뒤|후)"#, options: .regularExpression) {
            let n = Int(text[r].prefix { $0.isNumber }) ?? 1
            return result(cal.date(byAdding: .day, value: n, to: today)!, r)
        }
        if let r = text.range(of: #"(\d{1,2})월\s*(\d{1,2})일"# + suffix, options: .regularExpression) {
            let parts = text[r].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if parts.count >= 2 {
                var c = cal.dateComponents([.year], from: today)
                c.month = parts[0]; c.day = parts[1]
                if var d = cal.date(from: c) {
                    if d < today { d = cal.date(byAdding: .year, value: 1, to: d)! }
                    return result(d, r)
                }
            }
        }
        if let r = text.range(of: #"(\d{1,2})/(\d{1,2})"# + suffix, options: .regularExpression) {
            let parts = text[r].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if parts.count >= 2 {
                var c = cal.dateComponents([.year], from: today)
                c.month = parts[0]; c.day = parts[1]
                if var d = cal.date(from: c) {
                    if d < today { d = cal.date(byAdding: .year, value: 1, to: d)! }
                    return result(d, r)
                }
            }
        }
        for (name, wd) in weekdays {
            if let r = hit("다음 ?주 ?" + name) {
                let thisWeek = next(weekday: wd, from: today, cal: cal, allowToday: true)
                return result(cal.date(byAdding: .day, value: 7, to: thisWeek)!, r)
            }
            if let r = hit("(이번 ?주 ?)?" + name) {
                return result(next(weekday: wd, from: today, cal: cal, allowToday: true), r)
            }
        }
        if let r = hit("다음 ?주") {
            return result(next(weekday: 2, from: cal.date(byAdding: .day, value: 1, to: today)!, cal: cal, allowToday: true), r)
        }
        return nil
    }

    static func next(weekday: Int, from date: Date, cal: Calendar, allowToday: Bool) -> Date {
        let cur = cal.component(.weekday, from: date)
        var diff = (weekday - cur + 7) % 7
        if diff == 0 && !allowToday { diff = 7 }
        return cal.date(byAdding: .day, value: diff, to: date)!
    }
}
