import SwiftUI

/// 단순 모드의 유일한 화면: 크루 줄 + 약속 목록(오늘·내일·이번 주·나중에) + 아래 입력창
struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var expanded: Set<Store.Bucket> = [.today]
    @State private var text = ""
    @State private var pickedDate: Date?
    @State private var showPicker = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            List {
                Section {
                    PresenceRow()
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if store.focusStart != nil {
                    Section { FocusBanner() }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                }

                ForEach(Store.Bucket.allCases) { b in
                    if b == .tomorrow { asksSection }
                    let items = store.myPledges(in: b)
                    if b == .today || !items.isEmpty {
                        Section {
                            if expanded.contains(b) {
                                ForEach(items) { p in SimplePledgeRow(pledge: p, bucket: b) }
                                if b == .today && items.isEmpty {
                                    Text("아래에 오늘 할 일을 적어 보세요").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        } header: {
                            Button {
                                Haptic.tap()
                                withAnimation(DS.spring) { if expanded.contains(b) { expanded.remove(b) } else { expanded.insert(b) } }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(b.title).font(b == .today ? .title3.weight(.bold) : .subheadline.weight(.semibold))
                                        .foregroundStyle(b == .today ? Color.primary : Color.secondary)
                                    let open = items.filter(\.isOpen).count
                                    if open > 0 { Text("\(open)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }
                                    Spacer()
                                    if b != .today {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                            .rotationEffect(.degrees(expanded.contains(b) ? 90 : 0))
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .textCase(nil)
                            .disabled(b == .today)
                            .accessibilityIdentifier("bucket-\(b.title)")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(12)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("오늘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { router.sheet = .settings } label: { Avatar(member: store.me, size: 28, showRing: false) }
                        .accessibilityLabel("설정").accessibilityIdentifier("profileButton")
                }
                ToolbarItem(placement: .principal) {
                    Text(Date.now.formatted(.dateTime.month(.wide).day().weekday(.wide).locale(Locale(identifier: "ko_KR"))))
                        .font(.headline)
                }
            }
            .safeAreaInset(edge: .bottom) { inputBar }
        }
    }

    /// 크루가 '봐 줘' 한 것 — 오늘 목록 바로 아래
    @ViewBuilder var asksSection: some View {
        let asks = store.inbox.filter(\.isOpen)
        if !asks.isEmpty {
            Section {
                ForEach(asks) { r in AskRow(review: r) }
            } header: {
                Text("크루가 봐 달래요 · \(asks.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).textCase(nil)
            }
        }
    }

    // MARK: - 입력창

    var inputBar: some View {
        let p = store.parse(text)
        return VStack(spacing: 6) {
            if let d = pickedDate {
                HStack(spacing: 6) {
                    Button { pickedDate = nil } label: { Chip(text: "\(d.dueLabel) ✕", symbol: "calendar", tint: .orange, selected: true) }
                        .buttonStyle(.plain)
                    if let t = p.tag { Chip(text: "#\(t)", tint: .blue, selected: true) }
                    Spacer()
                }
                .padding(.horizontal, 4)
            } else if !text.isEmpty && (p.due != nil || p.daily || p.tag != nil) {
                HStack(spacing: 6) {
                    if p.daily {
                        Chip(text: "매일 · \((p.until ?? Calendar.current.date(byAdding: .day, value: 6, to: .now)!).dueLabel)까지", symbol: "repeat", tint: .purple, selected: true)
                    } else if let d = p.due {
                        Chip(text: d.dueLabel, symbol: "calendar", tint: .orange, selected: true)
                    }
                    if let t = p.tag { Chip(text: "#\(t)", tint: .blue, selected: true) }
                    Spacer()
                }
                .padding(.horizontal, 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 10) {
                Button { showPicker = true } label: {
                    Image(systemName: "calendar").font(.headline)
                        .frame(width: 40, height: 44).foregroundStyle(pickedDate == nil ? Color.secondary : Color.orange)
                }
                .accessibilityLabel("날짜 고르기").accessibilityIdentifier("datePickerButton")
                TextField("할 일 적기 · ‘금요일까지’ ‘매일’ ‘#태그’", text: $text)
                    .focused($inputFocused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                    .accessibilityIdentifier("pledgeInput")
                Button(action: add) {
                    Image(systemName: "arrow.up").font(.headline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .background(text.trimmingCharacters(in: .whitespaces).isEmpty ? Color(.systemGray4) : Color.accentColor, in: Circle())
                        .foregroundStyle(.white)
                }
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("addButton")
            }
        }
        .animation(DS.spring, value: p.due)
        .animation(DS.spring, value: p.tag)
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
        .background(.bar)
        .sheet(isPresented: $showPicker) {
            DueDateSheet(initial: pickedDate ?? p.due ?? .now) { pickedDate = $0; inputFocused = true }
        }
    }

    func add() {
        let p = store.parse(text)
        guard store.addSmart(text, date: pickedDate) > 0 else { return }
        // 오늘이 아닌 날로 들어갔다면 그 묶음을 펼쳐서 보여 준다
        if let d = pickedDate ?? p.due ?? (p.daily ? Date.now : nil) {
            let b = store.bucket(of: Pledge(trackID: UUID(), ownerID: UUID(), title: "", due: d))
            withAnimation(DS.spring) { _ = expanded.insert(b) }
        } else if !p.daily && p.due == nil {
            // 날짜 없음 = 오늘
        }
        text = ""
        pickedDate = nil
        inputFocused = true
    }
}

// MARK: - 날짜 고르기 시트

struct DueDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var date: Date
    var allowLater = false
    let onPick: (Date?) -> Void
    init(initial: Date, allowLater: Bool = false, onPick: @escaping (Date?) -> Void) {
        _date = State(initialValue: initial); self.allowLater = allowLater; self.onPick = onPick
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    quick("오늘", 0); quick("내일", 1); quick("이번 주말", NaturalDate.next(weekday: 7, from: .now, cal: .current, allowToday: true))
                    quick("다음 주", NaturalDate.next(weekday: 2, from: Calendar.current.date(byAdding: .day, value: 1, to: .now)!, cal: .current, allowToday: true))
                }
                .padding(.horizontal, 16).padding(.top, 8)
                DatePicker("날짜", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                    .padding(.horizontal, 12)
                Spacer(minLength: 0)
            }
            .navigationTitle("날짜 정하기").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("정하기") { onPick(date); dismiss() }.accessibilityIdentifier("confirmDate") }
                if allowLater { ToolbarItem(placement: .bottomBar) { Button("날짜 없이 나중에") { onPick(nil); dismiss() } } }
            }
        }
        .presentationDetents([.medium, .large])
    }
    func quick(_ t: String, _ days: Int) -> some View {
        quick(t, Calendar.current.date(byAdding: .day, value: days, to: .now)!)
    }
    func quick(_ t: String, _ d: Date) -> some View {
        Button { date = d } label: { Chip(text: t, selected: Calendar.current.isDate(date, inSameDayAs: d)) }.buttonStyle(.plain)
    }
}

// MARK: - 약속 줄 (동그라미 = 완료, ▶︎ = 시작)

struct SimplePledgeRow: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pledge: Pledge
    let bucket: Store.Bucket
    @State private var picking = false

    var body: some View {
        let done = pledge.state == .done
        HStack(spacing: 12) {
            Button {
                if done { store.reopen(pledge.id) } else { store.quickComplete(pledge.id) }
            } label: {
                ZStack {
                    Circle().strokeBorder(done ? Color.green : Color.accentColor, lineWidth: 2)
                    if done {
                        Circle().fill(Color.green)
                        Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 26, height: 26)
                .animation(DS.bouncy, value: done)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "완료 취소" : "완료")
            .accessibilityIdentifier("check-\(pledge.title)")

            VStack(alignment: .leading, spacing: 3) {
                Text(pledge.title)
                    .foregroundStyle(done ? .secondary : .primary)
                    .strikethrough(done, color: .secondary)
                    .lineLimit(2)
                let meta = metaLine
                if !meta.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(meta.indices, id: \.self) { i in Text(meta[i].0).foregroundStyle(meta[i].1) }
                    }
                    .font(.caption)
                }
            }
            Spacer(minLength: 0)
            if !done && bucket == .today {
                Button { store.startFocus(pledgeID: pledge.id) } label: {
                    Image(systemName: store.focusPledgeID == pledge.id && store.focusStart != nil ? "waveform" : "play.fill")
                        .font(.footnote.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(Color.accentColor.opacity(0.12), in: Circle())
                        .foregroundStyle(.tint)
                        .symbolEffect(.variableColor.iterative, isActive: store.focusPledgeID == pledge.id && store.focusStart != nil)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("시작")
                .accessibilityIdentifier("start-\(pledge.title)")
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if !done {
                Button { store.quickComplete(pledge.id) } label: { Label("완료", systemImage: "checkmark") }.tint(.green)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !done {
                Button { store.move(pledge.id, to: bucket == .today ? .tomorrow : .today) } label: {
                    Label(bucket == .today ? "내일로" : "오늘로", systemImage: bucket == .today ? "arrow.turn.up.right" : "sun.max")
                }
                .tint(bucket == .today ? .orange : .blue)
            }
        }
        .sheet(isPresented: $picking) { dateSheet }
        .contextMenu {
            if !done {
                Button { picking = true } label: { Label("날짜 정하기…", systemImage: "calendar.badge.clock") }
                Menu {
                    ForEach(Store.Bucket.allCases.filter { $0 != bucket }) { b in
                        Button(b.title) { store.move(pledge.id, to: b) }
                    }
                } label: { Label("옮기기", systemImage: "calendar") }
                let crew = store.members.filter { $0.id != store.meID }
                if !crew.isEmpty {
                    Menu {
                        ForEach(crew) { m in Button(m.name) { store.askLook(pledge.id, to: m.id) } }
                    } label: { Label("봐 줘", systemImage: "eye") }
                }
            }
            Button { router.sheet = .complete(pledge.id) } label: { Label("링크·사진 붙이기", systemImage: "paperclip") }
            Divider()
            Button(role: .destructive) { store.delete(pledge.id) } label: { Label("삭제", systemImage: "trash") }
        }
    }

    var dateSheet: some View {
        DueDateSheet(initial: pledge.due ?? .now, allowLater: true) { store.setDue(pledge.id, $0) }
    }

    var metaLine: [(String, Color)] {
        var m: [(String, Color)] = []
        if bucket != .today, let d = pledge.due { m.append((d.dueLabel, .secondary)) }
        if bucket == .today, let d = pledge.due, d.isOverdue, pledge.isOpen { m.append((d.dueLabel, .red)) }
        if let t = store.tag(of: pledge) { m.append(("#\(t)", .blue)) }
        if let a = pledge.artifact { m.append(("📎 \(a.value)", .secondary)) }
        if pledge.state == .review, let r = store.reviews.last(where: { $0.subjectPledgeID == pledge.id }), let who = store.member(r.toID) {
            m.append(("\(who.name)에게 봐 줘", .purple))
        }
        if let r = store.reviews.last(where: { $0.subjectPledgeID == pledge.id && $0.verdict != nil }), let v = r.verdict {
            m.append((v == .good ? "👍 \(store.member(r.toID)?.name ?? "")" : "✍️ \(store.member(r.toID)?.name ?? "")", .secondary))
        }
        return m
    }
}

// MARK: - 집중 중 배너

struct FocusBanner: View {
    @Environment(Store.self) private var store
    var body: some View {
        let p = store.pledges.first { $0.id == store.focusPledgeID }
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Label("하는 중", systemImage: "circle.fill").font(.caption.weight(.bold)).foregroundStyle(.green)
                    .symbolEffect(.pulse)
                Text(p?.title ?? "집중").font(.headline).lineLimit(1)
            }
            Spacer()
            if let s = store.focusStart {
                Text(s, style: .timer).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(.primary)
            }
            Menu {
                if let p, p.isOpen { Button { store.quickComplete(p.id) } label: { Label("완료", systemImage: "checkmark") } }
                Button { store.endFocus() } label: { Label("그만하기", systemImage: "stop") }
            } label: {
                Image(systemName: "stop.fill").font(.footnote.weight(.bold))
                    .frame(width: 36, height: 36).background(Color(.tertiarySystemFill), in: Circle())
            }
            .accessibilityIdentifier("focusStop")
        }
        .card()
    }
}

// MARK: - '봐 줘' 받은 것: 👍 / ✍️ 한 번에

struct AskRow: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let review: ReviewRequest
    @State private var note = ""
    @State private var writing = false

    var body: some View {
        let from = store.member(review.fromID)
        HStack(spacing: 10) {
            if let from { Avatar(member: from, size: 30, showRing: false) }
            VStack(alignment: .leading, spacing: 2) {
                Text(review.title).font(.body.weight(.medium)).lineLimit(1)
                Text("\(from?.name ?? "")님이 봐 달래요").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.quickAnswer(review.id, good: true) } label: { Text("👍").font(.title3) }
                .buttonStyle(.bordered).accessibilityIdentifier("good-\(review.title)")
            Button { writing = true } label: { Text("✍️").font(.title3) }
                .buttonStyle(.bordered)
        }
        .alert("한 줄 의견", isPresented: $writing) {
            TextField("이렇게 해 보면 어때요?", text: $note)
            Button("보내기") { store.quickAnswer(review.id, good: false, note: note); note = "" }
            Button("취소", role: .cancel) {}
        }
    }
}
