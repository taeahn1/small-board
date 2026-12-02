import SwiftUI
import UIKit

// 시스템 기본을 존중한다: SF Pro, Dynamic Type, 다크 모드, 시스템 머티리얼.
// 커스텀은 멤버 색 · 완료/출근/마감 순간의 스프링과 햅틱에만.

enum DS {
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.8)
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.62)
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.7)
    static let corner: CGFloat = 18
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func rigid() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

struct Pressable: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(DS.press, value: configuration.isPressed)
    }
}

/// 카드 배경: 시스템 그룹 배경 위의 보조 배경
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
    }
}
extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }
}

// MARK: - 멤버 아바타 (테두리 색 = 상태)

struct Avatar: View {
    let member: Member
    var size: CGFloat = 44
    var showRing = true
    @State private var breathe = false

    var body: some View {
        ZStack {
            Circle().fill(member.color.color.gradient)
            Text(member.initial)
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .padding(3)
        .overlay {
            if showRing { ring }
        }
        .accessibilityElement()
        .accessibilityLabel("\(member.name), \(member.presence.label)")
    }

    @ViewBuilder var ring: some View {
        switch member.presence {
        case .working:
            Circle().stroke(Color.green, lineWidth: 2.5)
                .scaleEffect(breathe ? 1.08 : 1)
                .opacity(breathe ? 0.55 : 1)
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: breathe)
                .onAppear { breathe = true }
        case .checkedIn:
            Circle().stroke(member.color.color, lineWidth: 2.5)
        case .resting:
            Circle().stroke(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        case .idle:
            Circle().stroke(Color(.separator), lineWidth: 1)
        }
    }
}

struct ProgressRing: View {
    var value: Double
    var color: Color = .accentColor
    var line: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, value))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(DS.spring, value: value)
        }
    }
}

struct Chip: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = .accentColor
    var selected = false
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 11).padding(.vertical, 7)
        .foregroundStyle(selected ? Color.white : tint)
        .background(selected ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)), in: Capsule())
        .contentShape(Capsule())
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 4)
    }
}

struct EmptyHint: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.tertiary)
            Text(text).foregroundStyle(.secondary)
            Spacer()
        }
        .font(.subheadline)
        .card()
    }
}

// MARK: - 날짜 표기

extension Date {
    var dueLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "오늘" }
        if cal.isDateInTomorrow(self) { return "내일" }
        if cal.isDateInYesterday(self) { return "어제" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: self)).day ?? 0
        if days < 0 { return "\(-days)일 지남" }
        if days < 7 { return formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "ko_KR"))) }
        return formatted(.dateTime.month().day().locale(Locale(identifier: "ko_KR")))
    }
    var isOverdue: Bool { Calendar.current.startOfDay(for: self) < Calendar.current.startOfDay(for: .now) }
    var shortTime: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "ko_KR"))) }
}

// MARK: - 되돌리기 토스트

struct UndoToast: View {
    let text: String
    let undo: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(text).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 8)
            Button("되돌리기") { Haptic.tap(); undo() }
                .font(.subheadline.weight(.bold))
                .accessibilityIdentifier("undoButton")
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .foregroundStyle(.white)
        .background(Color.black.opacity(0.85), in: Capsule())
        .padding(.horizontal, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
