import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var postponeTarget: Pledge?
    @State private var postponeReason = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    WeekStrip()
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
                    PresenceRow()
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                Section { TrackStrip() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))

                Section { CheckInCard() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))

                Section {
                    if store.todayPledges.isEmpty {
                        Text("오늘 약속이 없어요. + 로 하나 정해 보세요.")
                            .foregroundStyle(.secondary).font(.subheadline)
                    }
                    ForEach(store.todayPledges) { p in
                        PledgeRow(pledge: p)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                if p.isOpen {
                                    Button { router.sheet = .complete(p.id) } label: { Label("완료", systemImage: "checkmark") }
                                        .tint(.green)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                if p.isOpen {
                                    Button {
                                        if store.needsReasonToPostpone(p.id) { postponeTarget = p } else { store.postpone(p.id) }
                                    } label: { Label("내일로", systemImage: "arrow.turn.up.right") }
                                        .tint(.orange)
                                }
                            }
                            .contextMenu { PledgeMenu(pledge: p) } preview: { PledgePreview(pledge: p) }
                    }
                } header: {
                    HStack {
                        Text("오늘 약속")
                        Spacer()
                        let ps = store.todayPledges.filter { $0.state != .dropped }
                        Text("\(ps.filter { $0.state == .done }.count)/\(ps.count)")
                            .monospacedDigit()
                    }
                    .font(.subheadline.weight(.semibold))
                    .textCase(nil)
                } footer: {
                    if !store.todayPledges.isEmpty {
                        Text("오른쪽으로 밀면 완료 · 왼쪽으로 밀면 내일로").font(.caption)
                    }
                }

                if !store.inbox.filter(\.isOpen).isEmpty {
                    Section("리뷰해 줄 것") {
                        ForEach(store.inbox.filter(\.isOpen).prefix(2)) { r in
                            Button { router.sheet = .answer(r.id) } label: { ReviewRow(review: r, incoming: true) }
                                .buttonStyle(.plain)
                        }
                    }
                }

                Section { EveningCard() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Date.now.formatted(.dateTime.month(.wide).day().weekday(.wide).locale(Locale(identifier: "ko_KR"))))
            .navigationBarTitleDisplayMode(.large)
            .tabChrome(.add)
            .navigationDestination(for: UUID.self) { TrackDetailView(trackID: $0) }
            .alert("세 번째 미루기예요", isPresented: Binding(get: { postponeTarget != nil }, set: { if !$0 { postponeTarget = nil } })) {
                TextField("한 줄 이유", text: $postponeReason)
                Button("미루기") { if let p = postponeTarget { store.postpone(p.id, reason: postponeReason) }; postponeReason = "" }
                Button("취소", role: .cancel) { postponeReason = "" }
            } message: { Text("이유를 남기면 이사회가 도와줄 수 있어요.") }
        }
    }
}

// MARK: - 내 트랙 줄 (트랙 탭 대신: 눌러서 트랙 열기, + 로 새 트랙)

struct TrackStrip: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.myTracks + store.otherTracks) { t in
                    NavigationLink(value: t.id) {
                        HStack(spacing: 6) {
                            Text(t.emoji)
                            Text(t.title).lineLimit(1)
                            if !t.ownerIDs.contains(store.meID), let o = store.member(t.ownerIDs.first) {
                                Circle().fill(o.color.color).frame(width: 7, height: 7)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                        .foregroundStyle(.primary)
                    }
                    .buttonStyle(Pressable())
                    .accessibilityIdentifier("track-\(t.title)")
                }
                Button { router.sheet = .newTrack } label: {
                    Label("트랙", systemImage: "plus").font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .overlay(Capsule().strokeBorder(Color(.separator), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                .accessibilityIdentifier("newTrackChip")
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - 주간 스트립

struct WeekStrip: View {
    @Environment(Store.self) private var store
    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let d = cal.date(byAdding: .day, value: i, to: start)!
                let isToday = cal.isDateInToday(d)
                let marks = marks(on: d)
                VStack(spacing: 6) {
                    Text(d.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "ko_KR"))))
                        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    Text("\(cal.component(.day, from: d))")
                        .font(.callout.weight(isToday ? .bold : .regular)).monospacedDigit()
                        .frame(width: 32, height: 32)
                        .background(isToday ? Color.accentColor : .clear, in: Circle())
                        .foregroundStyle(isToday ? .white : .primary)
                    HStack(spacing: 2) {
                        ForEach(marks.prefix(3), id: \.self) { c in Circle().fill(c).frame(width: 4, height: 4) }
                    }
                    .frame(height: 4)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }
    func marks(on d: Date) -> [Color] {
        let cal = Calendar.current
        var c: [Color] = []
        if store.pledges.contains(where: { $0.ownerID == store.meID && $0.isOpen && $0.due.map { cal.isDate($0, inSameDayAs: d) } == true }) { c.append(.accentColor) }
        if store.tracks.flatMap(\.milestones).contains(where: { !$0.done && cal.isDate($0.due, inSameDayAs: d) }) { c.append(.orange) }
        if store.meetings.contains(where: { cal.isDate($0.date, inSameDayAs: d) }) { c.append(.purple) }
        return c
    }
}

// MARK: - 멤버 현황 줄

struct PresenceRow: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(store.members) { m in
                    Button { router.sheet = .member(m.id) } label: {
                        VStack(spacing: 5) {
                            Avatar(member: m, size: 46)
                            Text(m.id == store.meID ? "나" : m.name).font(.caption).lineLimit(1)
                            Text(m.presence.label).font(.caption2).foregroundStyle(m.presence == .working ? .green : .secondary)
                        }
                        .frame(width: 62)
                    }
                    .buttonStyle(Pressable())
                    .accessibilityIdentifier("member-\(m.name)")
                    .contextMenu {
                        if m.id != store.meID {
                            Button { store.nudge(m.id, cheer: true) } label: { Label("응원하기 👏", systemImage: "hands.clap") }
                                .disabled(!store.canNudge(m.id))
                            Button { store.nudge(m.id, cheer: false) } label: { Label("콕 찌르기 👉", systemImage: "hand.point.right") }
                                .disabled(!store.canNudge(m.id))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - 출근 카드

struct CheckInCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if let start = store.focusStart {
            focusing(start)
        } else if !store.hasCheckedInToday {
            Button { Haptic.tap(); router.sheet = .checkIn } label: {
                HStack(spacing: 14) {
                    Image(systemName: "sunrise.fill").font(.title2)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.2), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("출근하기").font(.headline)
                        let n = store.leftoverFromYesterday.count
                        Text(n > 0 ? "어제 남은 약속 \(n)개를 이어서" : "오늘 할 일을 10초 안에 정해요")
                            .font(.subheadline).opacity(0.85)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).opacity(0.7)
                }
                .foregroundStyle(.white)
                .padding(16)
                .background(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
            }
            .buttonStyle(Pressable(scale: 0.98))
            .accessibilityIdentifier("checkInButton")
        } else {
            Button { store.startFocus(pledgeID: nil) } label: {
                HStack {
                    Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.green)
                    VStack(alignment: .leading) {
                        Text("집중 세션 시작").font(.headline)
                        Text(store.todayPledges.first(where: \.isOpen)?.title ?? "지금 할 약속").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
                .card()
            }
            .buttonStyle(Pressable(scale: 0.98))
            .accessibilityIdentifier("focusButton")
        }
    }

    func focusing(_ start: Date) -> some View {
        let working = store.members.filter { $0.id != store.meID && $0.presence == .working }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("출근 중", systemImage: "circle.fill").font(.caption.weight(.bold)).foregroundStyle(.green)
                    .symbolEffect(.pulse)
                Spacer()
                if !working.isEmpty {
                    HStack(spacing: -8) {
                        ForEach(working) { Avatar(member: $0, size: 22, showRing: false) }
                    }
                    Text("같이 출근 중").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(start, style: .timer)
                .font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(store.pledges.first { $0.id == store.focusPledgeID }?.title ?? "집중")
                .font(.headline).lineLimit(2)
            HStack {
                if let id = store.focusPledgeID, store.pledges.first(where: { $0.id == id })?.isOpen == true {
                    Button { router.sheet = .complete(id) } label: { Label("완료", systemImage: "checkmark").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(.green)
                }
                Button { store.endFocus(); router.sheet = Calendar.current.component(.hour, from: .now) >= 17 ? .closeDay : nil } label: {
                    Text("세션 종료").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
        .card()
    }
}

// MARK: - 저녁 마감 카드

struct EveningCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        if store.hasClosedToday {
            HStack {
                Image(systemName: "moon.stars.fill").foregroundStyle(.indigo)
                Text("오늘 마감 완료 · 이사회에 공유했어요").font(.subheadline)
                Spacer()
            }
            .card()
        } else if store.hasCheckedInToday {
            Button { router.sheet = .closeDay } label: {
                HStack(spacing: 12) {
                    Image(systemName: "moon.fill").font(.title3).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("오늘 마감하기").font(.headline)
                        Text("완료 · 미룸 · 버림으로 정리하고 이사회에 공유").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .card()
            }
            .buttonStyle(Pressable(scale: 0.98))
            .accessibilityIdentifier("closeDayButton")
        }
    }
}

// MARK: - 멤버 시트

struct MemberSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let memberID: UUID
    var body: some View {
        let m = store.member(memberID)!
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Avatar(member: m, size: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.name).font(.title3.bold())
                            Text(m.presence == .working ? "출근 중 · \(m.nowDoing ?? "")" : m.presence.label)
                                .font(.subheadline).foregroundStyle(.secondary)
                            if let tz = TimeZone(identifier: m.timeZoneID), tz.identifier != TimeZone.current.identifier {
                                Text("현지 \(Date.now.formatted(.dateTime.hour().minute().locale(Locale(identifier: "ko_KR"))))").font(.caption)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                Section("오늘 약속") {
                    let ps = store.pledges(of: m.id)
                    if ps.isEmpty { Text("아직 정한 약속이 없어요").foregroundStyle(.secondary) }
                    ForEach(ps) { PledgeRow(pledge: $0, readOnly: m.id != store.meID) }
                }
                Section("이사회 기록") {
                    LabeledContent("약속 이행률", value: "\(Int(store.keepRate(m.id) * 100))%")
                    LabeledContent("리뷰 응답", value: store.reviewHours(m.id).map { "평균 \(Int($0))시간" } ?? "기록 없음")
                }
                if m.id != store.meID {
                    Section {
                        Button { store.nudge(m.id, cheer: true); dismiss() } label: { Label("응원하기 👏", systemImage: "hands.clap") }
                        Button { store.nudge(m.id, cheer: false); dismiss() } label: { Label("콕 찌르기 👉", systemImage: "hand.point.right") }
                    } footer: { Text(store.canNudge(m.id) ? "하루에 한 번만 보낼 수 있어요." : "오늘은 이미 보냈어요.") }
                    .disabled(!store.canNudge(m.id))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
