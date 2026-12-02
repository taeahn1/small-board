import SwiftUI

struct TracksView: View {
    @Environment(Store.self) private var store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "내 트랙")
                    ForEach(store.myTracks) { t in
                        NavigationLink(value: t.id) { TrackCard(track: t) }.buttonStyle(Pressable(scale: 0.98))
                            .accessibilityIdentifier("track-\(t.title)")
                    }
                    if store.myTracks.isEmpty { EmptyHint(symbol: "square.stack.3d.up", text: "+ 로 첫 트랙을 만들어 보세요") }
                    if !store.otherTracks.isEmpty {
                        SectionHeader(title: "멤버 트랙").padding(.top, 10)
                        ForEach(store.otherTracks) { t in
                            NavigationLink(value: t.id) { TrackCard(track: t) }.buttonStyle(Pressable(scale: 0.98))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("트랙")
            .navigationDestination(for: UUID.self) { TrackDetailView(trackID: $0) }
            .tabChrome(.newTrack)
        }
    }
}

struct TrackCard: View {
    @Environment(Store.self) private var store
    let track: Track
    var body: some View {
        let ps = store.pledges(in: track.id).filter { !$0.isExample }
        let next = ps.filter(\.isOpen).compactMap(\.due).min()
        HStack(spacing: 14) {
            ZStack {
                ProgressRing(value: track.cycle?.progress ?? 0, color: owners.first?.color.color ?? .accentColor, line: 5)
                Text(track.emoji).font(.title2)
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(track.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                    if track.resting { Badge(text: "쉼 모드", color: .secondary) }
                }
                if let g = track.goals.first {
                    HStack(spacing: 4) {
                        Circle().fill(g.health.color).frame(width: 7, height: 7)
                        Text(g.title).lineLimit(1)
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    if let c = track.cycle { Text("\(c.title) · D-\(c.daysLeft)") }
                    if let next { Text("다음 마감 \(next.dueLabel)").foregroundStyle(next.isOverdue ? .red : .secondary) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: -8) { ForEach(owners) { Avatar(member: $0, size: 22, showRing: false) } }
        }
        .card()
        .opacity(track.resting ? 0.7 : 1)
    }
    var owners: [Member] { track.ownerIDs.compactMap { store.member($0) } }
}

// MARK: - 트랙 상세: 운영 대시보드 · 목표 · 마일스톤 · 사이클 보드 · 기록

struct TrackDetailView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let trackID: UUID
    @State private var section = 0
    @State private var editingGoal: Goal?
    @State private var newMilestone = false

    var body: some View {
        if let t = store.track(trackID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TrackSummary(track: t)
                    Picker("", selection: $section) {
                        Text("약속").tag(0); Text("목표").tag(1); Text("기록").tag(3)
                    }
                    .pickerStyle(.segmented)
                    switch section {
                    case 0: TrackPledges(track: t)
                    case 1: goals(t)
                    default: records(t)
                    }
                }
                .padding(16)
                .animation(DS.spring, value: section)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("\(t.emoji) \(t.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { router.sheet = .add } label: { Label("약속 추가", systemImage: "plus") }
                        Button { router.sheet = .newRecord(.note, t.id) } label: { Label("기록 남기기", systemImage: "square.and.pencil") }
                        Button { router.sheet = .newRecord(.decision, t.id) } label: { Label("결정 기록", systemImage: "checkmark.seal") }
                        Divider()
                        Button { store.toggleRest(t.id) } label: {
                            Label(t.resting ? "쉼 모드 끄기" : "쉼 모드 켜기", systemImage: t.resting ? "sun.max" : "moon.zzz")
                        }
                        ShareLink(item: store.markdown(for: t.id), preview: SharePreview("\(t.title).md")) {
                            Label("마크다운 내보내기", systemImage: "square.and.arrow.up")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityIdentifier("trackMenu")
                }
            }
            .onAppear { store.lastTrackID = t.id }
            .sheet(item: $editingGoal) { g in GoalHealthSheet(trackID: t.id, goal: g) }
            .sheet(isPresented: $newMilestone) { NewMilestoneSheet(trackID: t.id) }
        }
    }

    @ViewBuilder func goals(_ t: Track) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(t.goals) { g in
                Button { editingGoal = g } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(g.title).font(.headline).foregroundStyle(.primary)
                            Spacer()
                            Badge(text: g.health.label, color: g.health.color)
                        }
                        ProgressView(value: t.progress(of: g)).tint(g.health.color)
                        HStack {
                            Text(g.metric); Spacer(); Text("\(Int(t.progress(of: g) * 100))%").monospacedDigit()
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        if !g.healthNote.isEmpty { Text("“\(g.healthNote)”").font(.subheadline).foregroundStyle(.secondary) }
                        ForEach(t.milestones.filter { $0.goalID == g.id }) { m in milestoneRow(t, m) }
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }
            if t.goals.isEmpty { EmptyHint(symbol: "target", text: "목표를 1~3개 정해 보세요") }
            HStack {
                Button { addGoal(t) } label: { Label("목표", systemImage: "plus") }
                Button { newMilestone = true } label: { Label("마일스톤", systemImage: "flag") }
            }
            .buttonStyle(.bordered)
        }
    }

    func milestoneRow(_ t: Track, _ m: Milestone) -> some View {
        Button {
            var tt = t
            if let i = tt.milestones.firstIndex(where: { $0.id == m.id }) { tt.milestones[i].done.toggle() }
            Haptic.success()
            store.updateTrack(tt)
        } label: {
            HStack {
                Image(systemName: m.done ? "flag.fill" : "flag").foregroundStyle(m.done ? .green : (m.due.isOverdue ? .red : .orange))
                Text(m.title).strikethrough(m.done).foregroundStyle(.primary)
                Spacer()
                Text(m.due.dueLabel).font(.caption).foregroundStyle(m.due.isOverdue && !m.done ? .red : .secondary)
            }
            .font(.subheadline)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder func records(_ t: Track) -> some View {
        let recs = store.records.filter { $0.trackID == t.id }.sorted { $0.createdAt > $1.createdAt }
        VStack(spacing: 10) {
            ForEach(recs) { r in NavigationLink { RecordDetailView(recordID: r.id) } label: { RecordCard(record: r) }.buttonStyle(.plain) }
            if recs.isEmpty { EmptyHint(symbol: "doc.text", text: "회의록 · 결정 · 메모가 여기 쌓여요") }
        }
    }

    func addGoal(_ t: Track) {
        var tt = t
        let g = Goal(title: "새 목표", metric: "완료 조건")
        tt.goals.append(g)
        store.updateTrack(tt)
        editingGoal = g
    }
}

/// 트랙 요약 한 줄: 완료/남은 약속 · 사이클 남은 날 · 다음 마감
struct TrackSummary: View {
    @Environment(Store.self) private var store
    let track: Track
    var body: some View {
        let ps = store.pledges(in: track.id).filter { !$0.isExample }
        let open = ps.filter(\.isOpen)
        let done = ps.filter { $0.state == .done }.count
        let next = open.compactMap(\.due).min()
        HStack(spacing: 14) {
            ProgressRing(value: ps.isEmpty ? 0 : Double(done) / Double(ps.count), color: .green, line: 5)
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("완료 \(done) · 남은 약속 \(open.count)").font(.headline)
                HStack(spacing: 8) {
                    if let c = track.cycle { Text("\(c.title) D-\(c.daysLeft)") }
                    if let next { Text("다음 마감 \(next.dueLabel)").foregroundStyle(next.isOverdue ? Color.red : Color.secondary) }
                    if track.resting { Text("쉼 모드") }
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .card()
    }
}

/// 트랙의 약속: 할 일은 위, 끝난 것은 접어서 아래
struct TrackPledges: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let track: Track
    @State private var showDone = false
    var body: some View {
        let ps = store.pledges(in: track.id)
        let open = ps.filter(\.isOpen).sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        let done = ps.filter { $0.state == .done }
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                ForEach(open) { p in
                    PledgeRow(pledge: p, showTrack: false)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .contextMenu { PledgeMenu(pledge: p) }
                    if p.id != open.last?.id { Divider().padding(.leading, 52) }
                }
                Button { store.lastTrackID = track.id; router.sheet = .add } label: {
                    Label("약속 추가", systemImage: "plus").font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
            if !done.isEmpty {
                Button { withAnimation(DS.spring) { showDone.toggle() } } label: {
                    Label("완료 \(done.count)개", systemImage: showDone ? "chevron.down" : "chevron.right")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                if showDone {
                    VStack(spacing: 0) {
                        ForEach(done) { p in PledgeRow(pledge: p, showTrack: false).padding(.horizontal, 14).padding(.vertical, 10) }
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
                }
            }
        }
    }
}

struct Dashboard: View {
    @Environment(Store.self) private var store
    let track: Track
    var body: some View {
        let cal = Calendar.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)!.start
        let ps = store.pledges(in: track.id).filter { !$0.isExample }
        let week = ps.filter { ($0.due ?? .distantPast) >= weekStart && ($0.due ?? .distantFuture) < .now.addingTimeInterval(86400) }
        let kept = week.isEmpty ? 0 : Double(week.filter { $0.state == .done }.count) / Double(week.count)
        let goalProgress = track.goals.isEmpty ? 0 : track.goals.map { track.progress(of: $0) }.reduce(0, +) / Double(track.goals.count)
        let horizon = Date.now.addingTimeInterval(7 * 86400)
        let upcoming: [(String, Date, String)] =
            ps.filter { $0.isOpen && ($0.due ?? .distantFuture) < horizon }.map { ($0.title, $0.due!, "checklist") } +
            track.milestones.filter { !$0.done && $0.due < horizon }.map { ($0.title, $0.due, "flag") } +
            store.meetings.filter { $0.date > .now && $0.date < horizon }.map { ($0.title, $0.date, "person.3") }

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                stat("목표", goalProgress, .blue)
                stat("이번 주 이행", kept, .green)
                stat("사이클", track.cycle?.progress ?? 0, .orange, caption: track.cycle.map { "D-\($0.daysLeft)" })
            }
            if track.resting {
                Label("쉼 모드 — 하루 약속 최소 1개, 기록은 끊기지 않아요", systemImage: "moon.zzz.fill")
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).card()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("앞으로 7일").font(.subheadline.weight(.semibold))
                if upcoming.isEmpty { Text("마감·회의 없음").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(upcoming.sorted { $0.1 < $1.1 }.prefix(5), id: \.0) { u in
                    HStack {
                        Image(systemName: u.2).foregroundStyle(.secondary).frame(width: 20)
                        Text(u.0).lineLimit(1)
                        Spacer()
                        Text(u.1.dueLabel).foregroundStyle(u.1.isOverdue ? .red : .secondary)
                    }
                    .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    func stat(_ title: String, _ v: Double, _ c: Color, caption: String? = nil) -> some View {
        VStack(spacing: 8) {
            ZStack {
                ProgressRing(value: v, color: c, line: 6)
                Text(caption ?? "\(Int(v * 100))%").font(.caption.weight(.bold)).monospacedDigit()
            }
            .frame(width: 52, height: 52)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 12)
    }
}

/// 사이클 보드: 할 일 · 진행 중 · 리뷰 대기 · 완료 (완료는 산출물 링크가 있어야 확정)
struct CycleBoard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let track: Track
    var body: some View {
        let states: [PledgeState] = [.todo, .doing, .review, .done]
        VStack(alignment: .leading, spacing: 16) {
            ForEach(states, id: \.self) { s in
                let ps = store.pledges(in: track.id).filter { $0.state == s }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(s.label).font(.subheadline.weight(.semibold))
                        Text("\(ps.count)").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    VStack(spacing: 0) {
                        ForEach(ps) { p in
                            PledgeRow(pledge: p, showTrack: false)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .contextMenu {
                                    ForEach(states.filter { $0 != s }, id: \.self) { to in
                                        Button("→ \(to.label)") { store.move(p.id, to: to) }
                                    }
                                    Divider()
                                    PledgeMenu(pledge: p)
                                }
                            if p.id != ps.last?.id { Divider().padding(.leading, 52) }
                        }
                        if ps.isEmpty {
                            Text(s == .todo ? "+ 로 약속을 추가해요" : "—").font(.subheadline).foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        }
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
                }
            }
            Text("길게 눌러 상태를 옮겨요").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
    }
}

/// 트랙별 타임라인: 마일스톤 · 마감 · 회의를 한 줄에
struct Timeline: View {
    @Environment(Store.self) private var store
    let track: Track
    var body: some View {
        let items: [(Date, String, String, Color)] =
            track.milestones.map { ($0.due, $0.title, $0.done ? "flag.fill" : "flag", $0.done ? .green : .orange) } +
            store.pledges(in: track.id).filter { $0.isOpen && !$0.isExample }.compactMap { p in p.due.map { ($0, p.title, "circle", Color.accentColor) } } +
            store.meetings.map { ($0.date, $0.title, "person.3.fill", Color.purple) }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.sorted { $0.0 < $1.0 }.enumerated()), id: \.offset) { i, it in
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        Image(systemName: it.2).font(.caption).foregroundStyle(it.3).frame(width: 24, height: 24)
                            .background(it.3.opacity(0.12), in: Circle())
                        if i < items.count - 1 { Rectangle().fill(Color(.separator)).frame(width: 1.5).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.0.dueLabel).font(.caption).foregroundStyle(Calendar.current.isDateInToday(it.0) ? Color.accentColor : Color.secondary)
                        Text(it.1).font(.subheadline)
                    }
                    .padding(.bottom, 16)
                    Spacer()
                }
            }
        }
        .card()
    }
}

struct GoalHealthSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trackID: UUID
    @State var goal: Goal
    var body: some View {
        NavigationStack {
            Form {
                Section("목표") {
                    TextField("목표", text: $goal.title)
                    TextField("측정 기준 (숫자 또는 완료 조건)", text: $goal.metric)
                }
                Section("이번 주 상태") {
                    Picker("상태", selection: $goal.health) {
                        ForEach(Health.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("한 줄 남기기", text: $goal.healthNote)
                }
            }
            .navigationTitle("목표").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        if var t = store.track(trackID), let i = t.goals.firstIndex(where: { $0.id == goal.id }) {
                            t.goals[i] = goal; store.updateTrack(t)
                        }
                        Haptic.success(); dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

struct NewMilestoneSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trackID: UUID
    @State private var title = ""
    @State private var doneWhen = ""
    @State private var due = Date.now.addingTimeInterval(7 * 86400)
    @State private var goalID: UUID?
    var body: some View {
        NavigationStack {
            Form {
                TextField("마일스톤", text: $title)
                TextField("완료 조건", text: $doneWhen)
                DatePicker("날짜", selection: $due, displayedComponents: .date)
                if let t = store.track(trackID), !t.goals.isEmpty {
                    Picker("목표", selection: $goalID) {
                        Text("없음").tag(UUID?.none)
                        ForEach(t.goals) { Text($0.title).tag(UUID?.some($0.id)) }
                    }
                }
            }
            .navigationTitle("마일스톤").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("추가") {
                        if var t = store.track(trackID) {
                            t.milestones.append(Milestone(goalID: goalID ?? t.goals.first?.id, title: title, doneWhen: doneWhen, due: due))
                            store.updateTrack(t)
                        }
                        dismiss()
                    }.disabled(title.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 새 트랙 (템플릿)

struct NewTrackSheet: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var kind: TrackKind?
    @State private var title = ""
    @State private var emoji = ""
    @State private var members: Set<UUID> = []
    @State private var decider: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if let kind { form(kind) } else { templates }
            }
            .navigationTitle(kind == nil ? "새 트랙" : kind!.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } } }
        }
    }

    var templates: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(TrackKind.allCases) { k in
                    Button {
                        Haptic.tap()
                        withAnimation(DS.spring) {
                            kind = k; emoji = k.defaultEmoji
                            members = [store.meID]; decider = store.meID
                            if k == .shared || k == .discussion { members = Set(store.members.map(\.id)) }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: k.symbol).font(.title2).foregroundStyle(.tint)
                            Text(k.title).font(.headline).foregroundStyle(.primary)
                            Text(k.blurb).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                        .card()
                    }
                    .buttonStyle(Pressable())
                    .accessibilityIdentifier("template-\(k.rawValue)")
                }
            }
            .padding(16)
            Text("템플릿은 블록 조합을 미리 채워둔 것일 뿐이라 언제든 바꿀 수 있어요.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
        }
        .background(Color(.systemGroupedBackground))
    }

    func form(_ k: TrackKind) -> some View {
        Form {
            Section {
                HStack {
                    TextField("📌", text: $emoji).frame(width: 44).font(.title)
                    TextField("트랙 이름", text: $title).font(.title3).accessibilityIdentifier("trackTitle")
                }
            }
            Section {
                LabeledContent("사이클", value: k == .blank ? "없음" : "\(k.cycleDays)일")
                if !k.ritual.isEmpty { LabeledContent("반복 행사", value: k.ritual) }
            } header: { Text("리듬") }
            if store.members.count > 1 {
                Section("멤버") {
                    ForEach(store.members) { m in
                        Button {
                            if members.contains(m.id) { members.remove(m.id) } else { members.insert(m.id) }
                        } label: {
                            HStack {
                                Avatar(member: m, size: 26, showRing: false)
                                Text(m.name).foregroundStyle(.primary)
                                Spacer()
                                if members.contains(m.id) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                if decider == m.id { Badge(text: "결정권자", color: .purple) }
                            }
                        }
                        .contextMenu { Button("최종 결정권자로") { decider = m.id } }
                    }
                }
            }
            Section {
                Button {
                    let t = store.addTrack(title: title.isEmpty ? k.title : title, emoji: emoji.isEmpty ? k.defaultEmoji : emoji,
                                           kind: k, members: Array(members), decider: decider)
                    dismiss()
                    router.tab = .today
                    _ = t
                } label: { Text("트랙 만들기").font(.headline).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                .accessibilityIdentifier("createTrack")
            }
        }
    }
}
