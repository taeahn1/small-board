import SwiftUI

/// 이사회 탭: 리뷰 요청함 · 다음 이사회 · 결정 기록 · 이사회 기록
struct BoardView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var box = 0

    var body: some View {
        NavigationStack {
            List {
                if let m = store.meetings.filter({ !$0.finalized }).sorted(by: { $0.date < $1.date }).first {
                    Section {
                        Button { router.sheet = .meeting(m.id) } label: { MeetingCard(meeting: m) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("nextMeeting")
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    Picker("", selection: $box) {
                        Text("받은 요청 \(store.inbox.filter(\.isOpen).count)").tag(0)
                        Text("보낸 요청").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    let list = box == 0 ? store.inbox : store.sent
                    if list.isEmpty { Text(box == 0 ? "받은 리뷰 요청이 없어요" : "약속이나 글을 길게 눌러 리뷰를 요청해요").foregroundStyle(.secondary) }
                    ForEach(list) { r in
                        Button { router.sheet = .answer(r.id) } label: { ReviewRow(review: r, incoming: box == 0) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("review-\(r.title)")
                    }
                }

                Section("결정 기록") {
                    let ds = store.decisions()
                    if ds.isEmpty { Text("누가 무엇을 왜 결정했는지 남겨요").foregroundStyle(.secondary) }
                    ForEach(ds.prefix(5)) { d in
                        NavigationLink { RecordDetailView(recordID: d.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(d.title).font(.body.weight(.medium))
                                HStack(spacing: 6) {
                                    if let t = store.track(d.trackID) { Text("\(t.emoji) \(t.title)") }
                                    Text(store.member(d.authorID)?.name ?? "")
                                    Text(d.createdAt.dueLabel)
                                }
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    ForEach(store.members) { m in
                        HStack(spacing: 12) {
                            Avatar(member: m, size: 30, showRing: false)
                            Text(m.name)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("이행 \(Int(store.keepRate(m.id) * 100))%").monospacedDigit()
                                Text(store.reviewHours(m.id).map { "리뷰 \(Int($0))시간" } ?? "리뷰 —").font(.caption).foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                } header: { Text("이사회 기록") } footer: { Text("점수가 아니라 기록이에요. 본인과 이사회에만 보여요.") }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("이사회")
            .tabChrome(.newRecord(.decision, nil))
        }
    }
}

struct MeetingCard: View {
    @Environment(Store.self) private var store
    let meeting: Meeting
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("다음 이사회", systemImage: "person.3.fill").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(meeting.date.dueLabel + " " + meeting.date.shortTime).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            }
            Text(meeting.title).font(.title2.bold()).foregroundStyle(.white)
            HStack(spacing: -8) {
                ForEach(meeting.attendeeIDs.compactMap { store.member($0) }) { Avatar(member: $0, size: 26, showRing: false) }
                Spacer()
                Text("안건 \(meeting.agenda.count + store.autoAgenda().count)개").font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(18)
        .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: DS.corner, style: .continuous))
    }
}

// MARK: - 회의: 안건 · 회의 모드(한 사람당 한 화면 + 타이머) · 비동기 모드

struct MeetingView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let meetingID: UUID
    @State private var meeting: Meeting?
    @State private var mode = 0           // 0 안건 · 1 회의 모드 · 2 비동기
    @State private var speaker = 0
    @State private var turnStart = Date.now
    @State private var decisions: [String] = [""]
    @State private var actions: [(String, UUID)] = []
    @State private var actionText = ""
    @State private var newAgenda = ""

    var body: some View {
        NavigationStack {
            Group {
                if let m = meeting {
                    switch mode {
                    case 1: liveMode(m)
                    default: agendaList(m)
                    }
                }
            }
            .navigationTitle(meeting?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Picker("", selection: $mode) { Text("안건").tag(0); Text("회의 모드").tag(1); Text("비동기").tag(2) }
                        .pickerStyle(.segmented).frame(width: 240)
                }
            }
        }
        .onAppear {
            guard meeting == nil, var m = store.meetings.first(where: { $0.id == meetingID }) else { return }
            let auto = store.autoAgenda().filter { a in !m.agenda.contains { $0.title == a.title } }
            m.agenda = auto + m.agenda
            meeting = m
        }
    }

    func agendaList(_ m: Meeting) -> some View {
        List {
            Section {
                LabeledContent("일시", value: m.date.formatted(.dateTime.month().day().weekday().hour().minute().locale(Locale(identifier: "ko_KR"))))
                LabeledContent("장소", value: m.place)
                if mode == 2 {
                    Text("각자 마감까지 코멘트를 달고, 마지막 사람이 달면 회의록이 확정돼요.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("안건 — 자동 생성 + 같이 채우기") {
                ForEach(m.agenda) { a in
                    HStack {
                        if a.carried { Image(systemName: "arrow.uturn.forward").foregroundStyle(.orange).font(.caption) }
                        Text(a.title).font(.subheadline)
                        Spacer()
                        if let o = store.member(a.ownerID) { Circle().fill(o.color.color).frame(width: 8, height: 8) }
                    }
                }
                HStack {
                    TextField("안건 추가", text: $newAgenda).onSubmit {
                        guard !newAgenda.isEmpty else { return }
                        meeting?.agenda.append(AgendaItem(title: newAgenda, ownerID: store.meID)); newAgenda = ""
                    }
                }
            }
            outcome(m)
        }
    }

    @ViewBuilder func outcome(_ m: Meeting) -> some View {
        Section("결정") {
            ForEach(decisions.indices, id: \.self) { i in
                TextField("무엇을 왜 결정했나", text: $decisions[i]).onSubmit { if !decisions[i].isEmpty { decisions.append("") } }
            }
        }
        Section {
            ForEach(actions.indices, id: \.self) { i in
                HStack { Text(actions[i].0); Spacer(); Text(store.member(actions[i].1)?.name ?? "").foregroundStyle(.secondary) }
            }
            HStack {
                TextField("액션 아이템 → 담당자의 약속이 돼요", text: $actionText)
                Menu {
                    ForEach(store.members) { mm in
                        Button(mm.name) { if !actionText.isEmpty { actions.append((actionText, mm.id)); actionText = "" } }
                    }
                } label: { Image(systemName: "person.crop.circle.badge.plus") }
            }
        } header: { Text("다음 약속") }
        Section {
            Button {
                var mm = m
                mm.notes = m.agenda.map { "- \($0.title)" }.joined(separator: "\n")
                mm.asyncMode = mode == 2
                store.finalize(mm, decisions: decisions, actions: actions)
                dismiss()
            } label: { Text("회의록 확정").font(.headline).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
    }

    func liveMode(_ m: Meeting) -> some View {
        let people = m.attendeeIDs.compactMap { store.member($0) }
        let p = people[min(speaker, people.count - 1)]
        let pledges = store.pledges.filter { $0.ownerID == p.id && !$0.isExample }
        return VStack(spacing: 0) {
            TabView(selection: $speaker) {
                ForEach(Array(people.enumerated()), id: \.offset) { i, person in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 14) {
                                Avatar(member: person, size: 56, showRing: false)
                                VStack(alignment: .leading) {
                                    Text(person.name).font(.title.bold())
                                    Text("이행 \(Int(store.keepRate(person.id) * 100))%").foregroundStyle(.secondary)
                                }
                            }
                            Text("완료 · 산출물").font(.headline)
                            ForEach(pledges.filter { $0.state == .done }.prefix(6)) { PledgeRow(pledge: $0, readOnly: true) }
                            Text("미완료").font(.headline)
                            ForEach(pledges.filter(\.isOpen).prefix(6)) { PledgeRow(pledge: $0, readOnly: true) }
                        }
                        .padding(20)
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .onChange(of: speaker) { _, _ in turnStart = .now; Haptic.soft() }
            HStack {
                Image(systemName: "timer")
                Text(turnStart, style: .timer).monospacedDigit()
                Text("· \(p.name) 차례").foregroundStyle(.secondary)
                Spacer()
                Button("결정 · 약속 기록") { mode = 0 }.buttonStyle(.bordered)
            }
            .font(.headline)
            .padding(16)
            .background(.bar)
        }
    }
}

// MARK: - 리뷰어 화면: 문장 길게 눌러 코멘트 · 좋음/고쳐보기 · 한 줄 총평

struct AnswerReviewView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let reviewID: UUID
    @State private var comments: [Comment] = []
    @State private var commenting: Int?
    @State private var commentText = ""
    @State private var verdict: Verdict?
    @State private var summary = ""

    var body: some View {
        let r = store.reviews.first { $0.id == reviewID }!
        let incoming = r.toID == store.meID && r.isOpen
        let record = store.records.first { $0.id == r.subjectRecordID }
        let sentences = (record?.body ?? "").split(whereSeparator: { ".?!。\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(r.title).font(.title3.bold())
                        HStack(spacing: 6) {
                            Text("\(store.member(r.fromID)?.name ?? "") → \(store.member(r.toID)?.name ?? "")")
                            Text("· 마감 \(r.due.dueLabel)")
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
                if !r.questions.isEmpty {
                    Section("보고 싶은 점") { ForEach(r.questions, id: \.self) { Label($0, systemImage: "questionmark.circle") } }
                }
                if !sentences.isEmpty {
                    Section {
                        ForEach(sentences.indices, id: \.self) { i in
                            let all = r.comments + comments
                            let cs = all.filter { $0.anchor == "\(i)" }
                            VStack(alignment: .leading, spacing: 6) {
                                Text(sentences[i] + ".")
                                    .padding(4)
                                    .background(cs.isEmpty ? Color.clear : (store.member(cs[0].authorID)?.color.color ?? .yellow).opacity(0.18),
                                                in: RoundedRectangle(cornerRadius: 6))
                                ForEach(cs) { c in
                                    Label(c.body, systemImage: "text.bubble").font(.caption)
                                        .foregroundStyle(store.member(c.authorID)?.color.color ?? .secondary)
                                }
                            }
                            .onLongPressGesture { if incoming { Haptic.tap(); commenting = i } }
                        }
                    } header: { Text("본문") } footer: { if incoming { Text("문장을 길게 눌러 코멘트를 달아요.") } }
                }
                if incoming {
                    Section("평가") {
                        HStack(spacing: 12) {
                            verdictButton(.good, "hand.thumbsup.fill", .green)
                            verdictButton(.revise, "pencil.and.outline", .orange)
                        }
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                        TextField("한 줄 총평", text: $summary).accessibilityIdentifier("reviewSummary")
                    }
                    Section {
                        Button {
                            store.answer(reviewID, verdict: verdict ?? .good, summary: summary, comments: comments)
                            dismiss()
                        } label: { Text("리뷰 보내기").font(.headline).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(verdict == nil)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("sendAnswer")
                    }
                } else if let v = r.verdict {
                    Section("받은 리뷰") {
                        Badge(text: v.label, color: v == .good ? .green : .orange)
                        if !r.summary.isEmpty { Text("“\(r.summary)”") }
                    }
                } else {
                    Section { Label("\(store.member(r.toID)?.name ?? "")님이 리뷰 중이에요", systemImage: "hourglass").foregroundStyle(.secondary) }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .alert("코멘트", isPresented: Binding(get: { commenting != nil }, set: { if !$0 { commenting = nil } })) {
                TextField("이 문장에 대해", text: $commentText)
                Button("달기") {
                    if let i = commenting, !commentText.isEmpty { comments.append(Comment(authorID: store.meID, body: commentText, anchor: "\(i)")) }
                    commentText = ""
                }
                Button("취소", role: .cancel) { commentText = "" }
            }
        }
    }

    func verdictButton(_ v: Verdict, _ icon: String, _ c: Color) -> some View {
        Button { Haptic.tap(); withAnimation(DS.bouncy) { verdict = v } } label: {
            Label(v.label, systemImage: icon).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                .foregroundStyle(verdict == v ? .white : c)
                .background(verdict == v ? c : c.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(Pressable())
        .accessibilityIdentifier("verdict-\(v.rawValue)")
    }
}
