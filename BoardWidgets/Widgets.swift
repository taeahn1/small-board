import WidgetKit
import SwiftUI
import ActivityKit

struct Entry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snap: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snap: context.isPreview ? .placeholder : WidgetSnapshot.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now, snap: WidgetSnapshot.load())], policy: .after(.now.addingTimeInterval(1800))))
    }
}

// 소: 오늘 진행 링 + 다음 약속 (탭하면 산출물 첨부 시트)
struct TodayWidgetView: View {
    let e: Entry
    var progress: Double { e.snap.totalToday == 0 ? 0 : Double(e.snap.doneToday) / Double(e.snap.totalToday) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    Circle().stroke(Color.green.opacity(0.2), lineWidth: 6)
                    Circle().trim(from: 0, to: progress).stroke(Color.green, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(e.snap.doneToday)/\(e.snap.totalToday)").font(.caption2.weight(.bold)).monospacedDigit()
                }
                .frame(width: 44, height: 44)
                Spacer()
            }
            Spacer(minLength: 0)
            Text("다음 약속").font(.caption2).foregroundStyle(.secondary)
            Text(e.snap.nextPledge ?? "오늘 약속 끝 🎉").font(.subheadline.weight(.semibold)).lineLimit(2)
        }
        .widgetURL(URL(string: e.snap.nextPledgeID.map { "smallboard://complete?id=\($0.uuidString)" } ?? "smallboard://add"))
    }
}

// 중: 멤버 현황 줄과 각자의 오늘 진행률
struct MembersWidgetView: View {
    let e: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("작은 이사회").font(.caption.weight(.bold))
                Spacer()
                Text("나 \(e.snap.doneToday)/\(e.snap.totalToday)").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                ForEach(e.snap.members.prefix(5), id: \.self) { m in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(m.color.color.opacity(0.2), lineWidth: 4)
                            Circle().trim(from: 0, to: m.progress).stroke(m.color.color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                            Circle().fill(m.color.color.gradient).padding(6)
                            Text(String(m.name.prefix(1))).font(.caption.weight(.bold)).foregroundStyle(.white)
                        }
                        .frame(width: 44, height: 44)
                        .overlay(alignment: .topTrailing) {
                            if m.presence == .working { Circle().fill(.green).frame(width: 10, height: 10).overlay(Circle().stroke(.background, lineWidth: 2)) }
                        }
                        Text(m.presence == .resting ? "쉼" : "\(Int(m.progress * 100))%").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .widgetURL(URL(string: "smallboard://checkin"))
    }
}

// 잠금 화면: 남은 약속 수, 가장 가까운 리뷰 마감
struct LockWidgetView: View {
    @Environment(\.widgetFamily) var family
    let e: Entry
    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(e.snap.doneToday), in: 0...Double(max(1, e.snap.totalToday))) {
                Image(systemName: "checklist")
            } currentValueLabel: { Text("\(e.snap.totalToday - e.snap.doneToday)") }
            .gaugeStyle(.accessoryCircularCapacity)
        default:
            VStack(alignment: .leading) {
                Text("남은 약속 \(e.snap.totalToday - e.snap.doneToday)개").font(.headline)
                if let r = e.snap.nearestReview, let d = e.snap.nearestReviewDue {
                    Text("리뷰 · \(r)").lineLimit(1)
                    Text(d, style: .relative)
                }
            }
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: Provider()) { e in
            TodayWidgetView(e: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("오늘")
        .description("오늘 진행률과 다음 약속")
        .supportedFamilies([.systemSmall])
    }
}
struct MembersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "members", provider: Provider()) { e in
            MembersWidgetView(e: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("이사회 현황")
        .description("멤버 현황과 각자의 오늘 진행률")
        .supportedFamilies([.systemMedium])
    }
}
struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lock", provider: Provider()) { e in
            LockWidgetView(e: e).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("남은 약속")
        .description("남은 약속 수와 가장 가까운 리뷰 마감")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - Live Activity · Dynamic Island: 출근 세션

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { ctx in
            HStack(spacing: 14) {
                Text(ctx.attributes.trackEmoji).font(.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text("출근 중").font(.caption.weight(.bold)).foregroundStyle(.green)
                    Text(ctx.state.pledge).font(.headline).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(ctx.state.startedAt, style: .timer).font(.title2.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing)
                    companions(ctx.state, size: 20)
                }
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.75))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label { Text("출근") } icon: { Text(ctx.attributes.trackEmoji) }.font(.caption.weight(.bold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(ctx.state.startedAt, style: .timer).monospacedDigit().font(.headline).frame(width: 70)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(ctx.state.pledge).font(.subheadline).lineLimit(1)
                        Spacer()
                        companions(ctx.state, size: 18)
                    }
                }
            } compactLeading: {
                Text(ctx.attributes.trackEmoji)
            } compactTrailing: {
                Text(ctx.state.startedAt, style: .timer).monospacedDigit().frame(width: 44).font(.caption)
            } minimal: {
                Image(systemName: "sun.max.fill").foregroundStyle(.green)
            }
            .widgetURL(URL(string: "smallboard://checkout"))
        }
    }

    @ViewBuilder func companions(_ s: FocusActivityAttributes.ContentState, size: CGFloat) -> some View {
        if !s.companions.isEmpty {
            HStack(spacing: -6) {
                ForEach(Array(zip(s.companions, s.companionColors).enumerated()), id: \.offset) { _, p in
                    Circle().fill(p.1.color).frame(width: size, height: size)
                        .overlay(Text(p.0).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white))
                }
            }
        }
    }
}

@main
struct BoardWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        MembersWidget()
        LockWidget()
        FocusLiveActivity()
    }
}
