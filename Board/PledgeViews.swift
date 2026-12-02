import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 약속 행

struct PledgeRow: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pledge: Pledge
    var readOnly = false
    var showTrack = true

    var body: some View {
        HStack(spacing: 12) {
            Button {
                guard !readOnly, pledge.isOpen else { return }
                Haptic.tap(); router.sheet = .complete(pledge.id)
            } label: {
                ZStack {
                    Circle().strokeBorder(circleColor, lineWidth: 2)
                    if pledge.state == .done {
                        Circle().fill(Color.green)
                        Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                    } else if pledge.state == .dropped {
                        Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    } else if pledge.state == .doing {
                        Circle().fill(Color.accentColor.opacity(0.25)).padding(5)
                    }
                }
                .frame(width: 26, height: 26)
                .animation(DS.bouncy, value: pledge.state)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(pledge.state == .done ? "완료됨" : "완료하기")
            .accessibilityIdentifier("check-\(pledge.title)")

            VStack(alignment: .leading, spacing: 4) {
                Text(pledge.title)
                    .font(.body)
                    .strikethrough(pledge.state == .dropped)
                    .foregroundStyle(pledge.isExample || pledge.state == .dropped ? .secondary : .primary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if showTrack, store.tracks.count > 1, let t = store.track(pledge.trackID) {
                        Text("\(t.emoji) \(t.title)").lineLimit(1)
                    }
                    if let d = pledge.due, pledge.isOpen {
                        Text(d.dueLabel).foregroundStyle(d.isOverdue ? .red : .secondary)
                    }
                    if pledge.state == .review { Badge(text: "리뷰 대기", color: .purple) }
                    if pledge.awaitingProof && Store.advanced { Badge(text: "증빙 대기", color: .orange) }
                    if let a = pledge.artifact {
                        Label(a.value, systemImage: a.kind.symbol).labelStyle(.titleAndIcon).lineLimit(1).foregroundStyle(.tint)
                    }
                    if pledge.postponeCount > 0, pledge.isOpen { Text("미룸 \(pledge.postponeCount)").foregroundStyle(.orange) }
                    if pledge.isExample { Text("예시").foregroundStyle(.tertiary) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let owner = store.member(pledge.ownerID), owner.id != store.meID {
                Circle().fill(owner.color.color).frame(width: 8, height: 8).accessibilityLabel(owner.name)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    var circleColor: Color {
        switch pledge.state {
        case .done: .green
        case .review: .purple
        case .dropped: Color(.tertiaryLabel)
        default: pledge.isExample ? Color(.tertiaryLabel) : (store.member(pledge.ownerID)?.color.color ?? .accentColor)
        }
    }
}

struct Badge: View {
    let text: String; let color: Color
    var body: some View {
        Text(text).font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct PledgeMenu: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let pledge: Pledge
    var body: some View {
        if pledge.isOpen {
            Button { router.sheet = .complete(pledge.id) } label: { Label("완료", systemImage: "checkmark.circle") }
            Button { store.startFocus(pledgeID: pledge.id) } label: { Label("지금 이거 하기", systemImage: "play.circle") }
            Button { store.postpone(pledge.id) } label: { Label("내일로", systemImage: "arrow.turn.up.right") }
        } else if pledge.awaitingProof {
            Button { router.sheet = .complete(pledge.id) } label: { Label("산출물 붙이기", systemImage: "paperclip") }
        }
        Button { router.sheet = .review(pledge: pledge.id, record: nil, title: pledge.title) } label: { Label("리뷰 요청", systemImage: "person.badge.clock") }
        Button { UIPasteboard.general.string = pledge.title } label: { Label("복사", systemImage: "doc.on.doc") }
        Divider()
        Button(role: .destructive) { store.delete(pledge.id) } label: { Label("삭제", systemImage: "trash") }
    }
}

struct PledgePreview: View {
    @Environment(Store.self) private var store
    let pledge: Pledge
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let t = store.track(pledge.trackID) { Text("\(t.emoji) \(t.title)").font(.subheadline).foregroundStyle(.secondary) }
            Text(pledge.title).font(.title3.bold())
            HStack {
                Badge(text: pledge.state.label, color: .accentColor)
                if let d = pledge.due { Text("마감 \(d.dueLabel)").font(.subheadline) }
            }
            if let a = pledge.artifact { Label(a.value, systemImage: a.kind.symbol) }
            if let r = pledge.postponeReason { Text("미룬 이유: \(r)").font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(20)
        .frame(width: 320, alignment: .leading)
    }
}

struct ReviewRow: View {
    @Environment(Store.self) private var store
    let review: ReviewRequest
    let incoming: Bool
    var body: some View {
        let other = store.member(incoming ? review.fromID : review.toID)
        HStack(spacing: 12) {
            if let other { Avatar(member: other, size: 34, showRing: false) }
            VStack(alignment: .leading, spacing: 3) {
                Text(review.title).font(.body.weight(.medium)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(incoming ? "\(other?.name ?? "")님 요청" : "\(other?.name ?? "")님에게")
                    if review.isOpen {
                        let hours = review.due.timeIntervalSinceNow / 3600
                        Text(hours < 0 ? "마감 지남" : hours < 24 ? "\(Int(hours))시간 남음" : "마감 \(review.due.dueLabel)")
                            .foregroundStyle(hours < 24 ? .red : .secondary)
                    } else if let v = review.verdict {
                        Badge(text: v.label, color: v == .good ? .green : .orange)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if review.isOpen && incoming { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - 빠른 입력 (자연어 마감 · 키보드 위 칩 막대)

struct QuickAddSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var trackID: UUID?
    @State private var ownerID: UUID?
    @State private var due: Date? = Calendar.current.startOfDay(for: .now)
    @State private var dueIsAuto = false
    @State private var added: [String] = []
    @FocusState private var focused: Bool

    var parsed: (date: Date, phrase: String, rest: String)? {
        NaturalDate.parse(text, cycleEnd: store.track(trackID)?.cycle?.end)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("약속 한 줄 · 예) 금요일까지 랜딩페이지 배포", text: $text, axis: .vertical)
                    .font(.title3)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .accessibilityIdentifier("pledgeField")
                if let p = parsed {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock")
                        Text("‘\(p.phrase)’ → \(p.date.dueLabel)")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                ForEach(added, id: \.self) { a in
                    Label(a, systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.subheadline)
                }
                Spacer()
            }
            .animation(DS.spring, value: parsed?.phrase)
            .padding(20)
            .navigationTitle("새 약속")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(added.isEmpty ? "취소" : "완료") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("추가", action: add).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("addPledge")
                }
                ToolbarItemGroup(placement: .keyboard) { chipBar }
            }
            .safeAreaInset(edge: .bottom) { if !focused { chipBar.padding(.horizontal).padding(.bottom, 8) } }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            trackID = store.lastTrackID ?? store.myTracks.first?.id ?? store.tracks.first?.id
            ownerID = store.meID
            focused = true
        }
    }

    var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if store.tracks.count > 1 {
                    Menu {
                        ForEach(store.tracks) { t in Button("\(t.emoji) \(t.title)") { trackID = t.id } }
                    } label: {
                        let t = store.track(trackID)
                        Chip(text: t.map { "\($0.emoji) \($0.title)" } ?? "트랙", symbol: nil, selected: true)
                    }
                }
                Menu {
                    Button("오늘") { due = Calendar.current.startOfDay(for: .now) }
                    Button("내일") { due = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) }
                    Button("금요일") { due = NaturalDate.next(weekday: 6, from: Calendar.current.startOfDay(for: .now), cal: .current, allowToday: true) }
                    if let end = store.track(trackID)?.cycle?.end { Button("이번 사이클") { due = end } }
                    Button("마감 없음") { due = nil }
                } label: {
                    Chip(text: (parsed?.date ?? due)?.dueLabel ?? "마감 없음", symbol: "calendar", tint: .orange, selected: parsed != nil)
                }
                if let t = store.track(trackID), t.ownerIDs.count > 1 {
                    Menu {
                        ForEach(t.ownerIDs, id: \.self) { id in Button(store.member(id)?.name ?? "") { ownerID = id } }
                    } label: {
                        let m = store.member(ownerID)
                        Chip(text: m?.name ?? "담당자", symbol: "person", tint: m?.color.color ?? .accentColor)
                    }
                }
            }
        }
    }

    func add() {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let trackID else { return }
        let p = parsed
        let title = (p?.rest.isEmpty == false ? p!.rest : raw)
        store.addPledge(title, trackID: trackID, due: p?.date ?? due, owner: ownerID)
        Haptic.success()
        withAnimation(DS.spring) { added.append(title) }
        text = ""
    }
}

// MARK: - 완료: 산출물 첨부 시트

struct CompleteSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let pledgeID: UUID
    @State private var note = ""
    @State private var link = ""
    @State private var photo: PhotosPickerItem?
    @State private var showFile = false
    @State private var pastedURL: String?

    var pledge: Pledge? { store.pledges.first { $0.id == pledgeID } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pledge?.title ?? "").font(.title3.bold())
                        Text("산출물 하나를 붙이면 완료가 확정돼요").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
                if let pastedURL {
                    Section("방금 복사한 링크") {
                        Button { finish(.init(kind: .link, value: pastedURL)) } label: {
                            Label(pastedURL, systemImage: "link").lineLimit(1)
                        }
                        .accessibilityIdentifier("suggestedLink")
                    }
                }
                Section("붙이기") {
                    HStack {
                        Image(systemName: "link").foregroundStyle(.secondary)
                        TextField("링크", text: $link).keyboardType(.URL).textInputAutocapitalization(.never)
                            .onSubmit { if !link.isEmpty { finish(.init(kind: .link, value: link)) } }
                    }
                    HStack {
                        Image(systemName: "text.alignleft").foregroundStyle(.secondary)
                        TextField("한 줄 메모 · 예) 38/40 맞음", text: $note)
                            .onSubmit { if !note.isEmpty { finish(.init(kind: .note, value: note)) } }
                            .accessibilityIdentifier("artifactNote")
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label("사진 · 스크린샷", systemImage: "photo")
                    }
                    Button { showFile = true } label: { Label("파일", systemImage: "doc") }
                }
                Section {
                    Button {
                        if !link.isEmpty { finish(.init(kind: .link, value: link)) }
                        else if !note.isEmpty { finish(.init(kind: .note, value: note)) }
                    } label: {
                        Text("완료").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(link.isEmpty && note.isEmpty)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("confirmComplete")
                    if pledge?.state != .done {
                        Button("산출물은 나중에 붙이기") { store.complete(pledgeID, artifact: nil); dismiss() }
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } } }
            .onChange(of: photo) { _, item in
                guard item != nil else { return }
                finish(.init(kind: .photo, value: "사진 1장"))
            }
            .fileImporter(isPresented: $showFile, allowedContentTypes: [.item]) { r in
                if case .success(let url) = r { finish(.init(kind: .file, value: url.lastPathComponent)) }
            }
            .onAppear {
                if UIPasteboard.general.hasURLs, let u = UIPasteboard.general.url { pastedURL = u.absoluteString }
            }
        }
        .presentationDetents([.medium, .large])
    }

    func finish(_ a: Artifact) {
        if pledge?.state == .done { store.attach(pledgeID, artifact: a) } else { store.complete(pledgeID, artifact: a) }
        dismiss()
    }
}

// MARK: - 출근 시트

struct CheckInSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var keep: Set<UUID> = []
    @State private var newLine = ""
    @State private var news: [(String, UUID, Date?)] = []
    @State private var trackID: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    let left = store.leftoverFromYesterday + store.todayPledges.filter { $0.isOpen && !($0.due?.isOverdue ?? false) }
                    if !left.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("이어서 할 것").font(.headline)
                            FlowLayout(spacing: 8) {
                                ForEach(left) { p in
                                    Button {
                                        Haptic.tap()
                                        if keep.contains(p.id) { keep.remove(p.id) } else { keep.insert(p.id) }
                                    } label: {
                                        Chip(text: p.title, symbol: keep.contains(p.id) ? "checkmark" : "plus",
                                             tint: store.member(p.ownerID)?.color.color ?? .accentColor, selected: keep.contains(p.id))
                                    }
                                    .buttonStyle(Pressable())
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("새 약속").font(.headline)
                        ForEach(news.indices, id: \.self) { i in
                            Label(news[i].0, systemImage: "plus.circle.fill").foregroundStyle(.tint)
                        }
                        HStack {
                            TextField("한 줄 입력 후 리턴", text: $newLine)
                                .onSubmit(addLine)
                                .submitLabel(.next)
                                .accessibilityIdentifier("checkInField")
                            Menu {
                                ForEach(store.tracks) { t in Button("\(t.emoji) \(t.title)") { trackID = t.id } }
                            } label: { Text(store.track(trackID)?.emoji ?? "📌").font(.title3) }
                        }
                        .padding(14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        if let p = NaturalDate.parse(newLine, cycleEnd: store.track(trackID)?.cycle?.end) {
                            Label("\(p.phrase) → \(p.date.dueLabel)", systemImage: "calendar").font(.caption).foregroundStyle(.tint)
                        }
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("좋은 아침이에요")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button {
                        addLine()
                        store.checkIn(keep: Array(keep), newTitles: news)
                        store.startFocus(pledgeID: nil)
                        dismiss()
                    } label: {
                        Label("출근하고 집중 시작", systemImage: "sunrise.fill").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .accessibilityIdentifier("confirmCheckIn")
                    Button("체크인만 하기") { addLine(); store.checkIn(keep: Array(keep), newTitles: news); dismiss() }
                        .font(.subheadline)
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.bar)
            }
        }
        .onAppear {
            keep = Set(store.leftoverFromYesterday.map(\.id))   // 어제 못 끝낸 것은 미리 선택
            trackID = store.lastTrackID ?? store.myTracks.first?.id
        }
    }

    func addLine() {
        let t = newLine.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, let trackID else { return }
        let p = NaturalDate.parse(t, cycleEnd: store.track(trackID)?.cycle?.end)
        news.append((p?.rest.isEmpty == false ? p!.rest : t, trackID, p?.date))
        newLine = ""
        Haptic.tap()
    }
}

// MARK: - 퇴근 (저녁 마감)

struct CloseDaySheet: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var drops: [UUID: String] = [:]
    @State private var dropping: UUID?
    @State private var reason = ""
    @State private var done = false

    var body: some View {
        NavigationStack {
            List {
                let today = store.todayPledges
                let doneList = today.filter { $0.state == .done }
                let open = today.filter(\.isOpen)
                Section {
                    HStack(spacing: 16) {
                        ProgressRing(value: today.isEmpty ? 0 : Double(doneList.count) / Double(max(1, today.filter { $0.state != .dropped }.count)), color: .green, line: 8)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading) {
                            Text("오늘 \(doneList.count)개 완료").font(.title3.bold())
                            Text(open.isEmpty ? "남은 약속이 없어요" : "남은 \(open.count)개는 내일로 넘어가요").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                if !doneList.isEmpty {
                    Section("완료") { ForEach(doneList) { PledgeRow(pledge: $0, readOnly: true) } }
                }
                if !open.isEmpty {
                    Section {
                        ForEach(open) { p in
                            HStack {
                                PledgeRow(pledge: p, readOnly: true)
                                if let r = drops[p.id] {
                                    Text("버림 · \(r)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                } else {
                                    Menu {
                                        Button { router.sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { router.sheet = .complete(p.id) } } label: { Label("완료", systemImage: "checkmark") }
                                        Button { dropping = p.id } label: { Label("버리기", systemImage: "xmark") }
                                    } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                                }
                            }
                        }
                    } header: { Text("미룸 · 버림") } footer: { Text("버리는 약속에는 한 줄 이유를 남겨요.") }
                }
            }
            .navigationTitle("오늘 마감")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    store.closeDay(dropReasons: drops)
                    withAnimation(DS.bouncy) { done = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { dismiss() }
                } label: {
                    Label(done ? "이사회에 공유했어요" : "마감하고 이사회에 공유", systemImage: done ? "checkmark.seal.fill" : "moon.fill")
                        .font(.headline).frame(maxWidth: .infinity)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(done ? .green : .indigo)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.bar)
                .accessibilityIdentifier("confirmClose")
            }
            .alert("왜 버리나요?", isPresented: Binding(get: { dropping != nil }, set: { if !$0 { dropping = nil } })) {
                TextField("한 줄 이유", text: $reason)
                Button("버리기", role: .destructive) { if let id = dropping { drops[id] = reason.isEmpty ? "이유 없음" : reason }; reason = "" }
                Button("취소", role: .cancel) { reason = "" }
            }
        }
    }
}

// MARK: - 리뷰 요청 시트

struct ReviewRequestSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let pledgeID: UUID?
    let recordID: UUID?
    let title: String
    @State private var to: UUID?
    @State private var due = Calendar.current.date(byAdding: .day, value: 2, to: .now)!
    @State private var questions = ["", "", ""]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(title).font(.headline)
                }
                Section("누구에게") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(store.members.filter { $0.id != store.meID }) { m in
                                Button { Haptic.tap(); to = m.id } label: {
                                    VStack(spacing: 4) {
                                        Avatar(member: m, size: 42, showRing: false)
                                            .overlay(Circle().stroke(to == m.id ? Color.accentColor : .clear, lineWidth: 3).padding(-2))
                                        Text(m.name).font(.caption)
                                    }
                                }
                                .buttonStyle(Pressable())
                                .accessibilityIdentifier("reviewer-\(m.name)")
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section("마감") {
                    HStack {
                        dueChip("오늘", 0); dueChip("내일", 1)
                        Button { due = NaturalDate.next(weekday: 6, from: .now, cal: .current, allowToday: false) } label: { Chip(text: "금요일") }.buttonStyle(.plain)
                        Spacer()
                    }
                    DatePicker("마감", selection: $due, in: Date.now..., displayedComponents: [.date])
                }
                Section {
                    ForEach(0..<3, id: \.self) { i in
                        TextField(["예) 첫 문장이 바로 이해되는지", "보고 싶은 점 2 (선택)", "보고 싶은 점 3 (선택)"][i], text: $questions[i])
                    }
                } header: { Text("보고 싶은 점 (최대 3개)") } footer: { Text("마감 하루 전에 한 번만 알림이 가요.") }
            }
            .navigationTitle("리뷰 요청")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("보내기") {
                        guard let to else { return }
                        store.requestReview(title: title, to: to, due: due, questions: questions, pledgeID: pledgeID, recordID: recordID)
                        dismiss()
                    }
                    .disabled(to == nil)
                    .accessibilityIdentifier("sendReview")
                }
            }
        }
        .presentationDetents([.large])
    }

    func dueChip(_ t: String, _ days: Int) -> some View {
        let d = Calendar.current.date(byAdding: .day, value: days, to: .now)!
        return Button { due = d } label: { Chip(text: t, selected: Calendar.current.isDate(due, inSameDayAs: d)) }.buttonStyle(.plain)
    }
}

// MARK: - FlowLayout (칩 줄바꿈)

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x)
        }
        return CGSize(width: min(maxX, width), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
