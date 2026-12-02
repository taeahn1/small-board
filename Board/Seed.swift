import Foundation

/// 데모 데이터: -demo 실행 인자로 iCloud/서버 없이 실행 (시뮬레이터 · UI 테스트 · 스토어 스크린샷)
enum Seed {
    struct SeedData {
        var meID: UUID; var boardName: String; var members: [Member]; var tracks: [Track]; var pledges: [Pledge]
        var reviews: [ReviewRequest]; var records: [Record]; var meetings: [Meeting]
    }

    static func empty() -> SeedData {
        let me = Member(name: "나", color: .blue)
        return SeedData(meID: me.id, boardName: "작은 이사회", members: [me], tracks: [], pledges: [], reviews: [], records: [], meetings: [])
    }

    static func demo() -> SeedData {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }
        func hours(_ n: Double) -> Date { Date().addingTimeInterval(n * 3600) }

        var me = Member(name: "태", color: .blue, presence: .working, nowDoing: "온보딩 화면 다듬기", presenceSince: hours(-1.2))
        me.presence = .idle
        let bro = Member(name: "형", color: .orange, presence: .working, nowDoing: "AI 서비스 결제 붙이기", presenceSince: hours(-0.7))
        let ji = Member(name: "지윤", color: .green, presence: .checkedIn, nowDoing: nil, presenceSince: hours(-3))
        let min = Member(name: "민", color: .purple, presence: .resting)

        var app = Track(title: "수학 과외 앱", emoji: "📐", kind: .personal, ownerIDs: [me.id], deciderID: me.id,
                        cycle: Cycle(title: "스프린트 3", start: day(-9), end: day(5), ritual: "매주 금요일 시연"))
        let g1 = Goal(title: "베타 학생 20명", metric: "가입 20명", health: .onTrack, healthNote: "지인 학부모 8명 대기")
        let g2 = Goal(title: "TestFlight 첫 빌드", metric: "실기기 설치", health: .atRisk, healthNote: "서명 문제로 하루 밀림")
        app.goals = [g1, g2]
        app.milestones = [
            Milestone(goalID: g1.id, title: "랜딩페이지", doneWhen: "도메인 연결", due: day(-3), done: true),
            Milestone(goalID: g1.id, title: "대기자 폼", doneWhen: "응답 10개", due: day(2)),
            Milestone(goalID: g2.id, title: "온보딩 완성", doneWhen: "60초 안에 첫 문제", due: day(-1)),
            Milestone(goalID: g2.id, title: "TestFlight 업로드", due: day(4)),
        ]

        let ai = Track(title: "형의 AI 서비스", emoji: "🤖", kind: .personal, ownerIDs: [bro.id], deciderID: bro.id,
                       cycle: Cycle(title: "스프린트 2", start: day(-6), end: day(8), ritual: "매주 금요일 시연"),
                       goals: [Goal(title: "유료 고객 3명", metric: "결제 3건", health: .onTrack)])
        let exam = Track(title: "본2 순환기 시험", emoji: "🫀", kind: .exam, ownerIDs: [ji.id], deciderID: ji.id,
                         cycle: Cycle(title: "시험 주간", start: day(-3), end: day(4), ritual: "매일 저녁 범위 체크"))
        var book = Track(title: "같이 읽는 책 · 제로 투 원", emoji: "📗", kind: .discussion, ownerIDs: [me.id, bro.id, ji.id], deciderID: bro.id,
                         cycle: Cycle(title: "12월", start: day(-10), end: day(20), ritual: "토론일에 메모 공개"))
        book.discussionDate = day(3)
        let rest = Track(title: "에세이 연재", emoji: "✍️", kind: .writing, ownerIDs: [min.id], deciderID: min.id, resting: true,
                         cycle: Cycle(title: "격주", start: day(-4), end: day(10), ritual: "격주 합평"))

        let pledges: [Pledge] = [
            Pledge(trackID: app.id, ownerID: me.id, title: "온보딩 3단계 화면 완성", due: day(-1), postponeCount: 1),
            Pledge(trackID: app.id, ownerID: me.id, title: "대기자 폼 배포", due: today),
            Pledge(trackID: app.id, ownerID: me.id, title: "학부모 인터뷰 2명", due: today, state: .doing),
            Pledge(trackID: book.id, ownerID: me.id, title: "4~6장 읽고 메모", due: day(2)),
            Pledge(trackID: app.id, ownerID: me.id, title: "랜딩페이지 배포", due: day(-3), state: .done,
                   artifact: Artifact(kind: .link, value: "mathtutor.app"), doneAt: hours(-2)),
            Pledge(trackID: app.id, ownerID: me.id, title: "TestFlight 업로드", due: day(4)),
            Pledge(trackID: app.id, ownerID: me.id, title: "문제 추천 로직 리뷰 반영", due: day(1), state: .review),
            Pledge(trackID: ai.id, ownerID: bro.id, title: "결제 연동", due: today, state: .doing),
            Pledge(trackID: ai.id, ownerID: bro.id, title: "가격 페이지 카피", due: today, state: .done,
                   artifact: Artifact(kind: .link, value: "notion.so/pricing"), doneAt: hours(-1)),
            Pledge(trackID: exam.id, ownerID: ji.id, title: "심부전 기출 40문제", due: today, state: .done,
                   artifact: Artifact(kind: .note, value: "38/40"), doneAt: hours(-2)),
            Pledge(trackID: exam.id, ownerID: ji.id, title: "부정맥 정리본 1회독", due: today),
            Pledge(trackID: rest.id, ownerID: min.id, title: "한 문단 쓰기", due: today),
        ]

        let draft = Record(trackID: app.id, authorID: me.id, kind: .writing, title: "왜 수학 과외 앱인가",
                           body: "학생은 틀린 문제를 다시 보지 않는다. 다시 보게 만드는 건 의지가 아니라 구조다. 그래서 오답을 다음 날 아침 한 문제로 돌려준다. 과외 선생님은 그 결과만 보면 된다.")
        let records: [Record] = [
            draft,
            Record(trackID: nil, authorID: bro.id, kind: .link, title: "The Mom Test 요약 — 고객 인터뷰에서 거짓말을 피하는 법",
                   url: "https://www.youtube.com/watch?v=Hla1jzhan78", why: "다음 주 학부모 인터뷰 전에 같이 보면 좋겠어서", timestamp: 754,
                   createdAt: hours(-5), comments: [Comment(authorID: me.id, body: "12:34 부분 질문 리스트 그대로 쓸게요", anchor: "754")]),
            Record(trackID: nil, authorID: ji.id, kind: .link, title: "Anki 간격 반복 알고리즘 FSRS 설명", url: "https://github.com/open-spaced-repetition",
                   why: "과외 앱 복습 주기에 바로 쓸 수 있을 듯", createdAt: hours(-26)),
            Record(trackID: book.id, authorID: bro.id, kind: .discussionNote, title: "독점은 작은 시장에서 시작", body: "우리 이사회도 작은 시장 아닐까", revealAt: day(3)),
            Record(trackID: book.id, authorID: ji.id, kind: .discussionNote, title: "비밀에 대하여", body: "…", revealAt: day(3)),
            Record(trackID: app.id, authorID: me.id, kind: .decision, title: "결제는 베타 끝난 뒤에 붙인다", body: "베타 20명 전에는 리텐션만 본다. 결정권자: 태", createdAt: day(-5)),
            Record(trackID: ai.id, authorID: bro.id, kind: .decision, title: "가격은 월 9,900원 단일 요금", body: "선택지가 많으면 결정을 미룬다", createdAt: day(-2)),
        ]

        let reviews: [ReviewRequest] = [
            ReviewRequest(fromID: bro.id, toID: me.id, title: "가격 페이지 카피", subjectRecordID: nil, subjectPledgeID: nil,
                          questions: ["첫 문장이 바로 이해되는지", "가격이 싸 보이는지 비싸 보이는지"], due: hours(20), createdAt: hours(-10)),
            ReviewRequest(fromID: ji.id, toID: me.id, title: "부정맥 정리본 구조", subjectRecordID: nil, subjectPledgeID: nil,
                          questions: ["표가 너무 많은지"], due: day(3), createdAt: hours(-3)),
            ReviewRequest(fromID: me.id, toID: bro.id, title: "왜 수학 과외 앱인가", subjectRecordID: draft.id, subjectPledgeID: nil,
                          questions: ["설득력", "첫 문장"], due: day(1), createdAt: hours(-8)),
            ReviewRequest(fromID: me.id, toID: ji.id, title: "앱 온보딩 UX", subjectRecordID: nil, subjectPledgeID: nil,
                          questions: ["60초 안에 끝나는지"], due: day(-1), verdict: .revise, summary: "2단계에서 뭘 눌러야 할지 멈칫했어요",
                          answeredAt: hours(-30), createdAt: day(-3)),
        ]

        let meeting = Meeting(title: "금요일 이사회", date: cal.date(bySettingHour: 21, minute: 0, second: 0, of: NaturalDate.next(weekday: 6, from: today, cal: cal, allowToday: false))!,
                              attendeeIDs: [me.id, bro.id, ji.id, min.id],
                              agenda: [AgendaItem(title: "베타 모집 방식", ownerID: me.id, carried: true),
                                       AgendaItem(title: "형 서비스 가격 실험 결과", ownerID: bro.id)])

        return SeedData(meID: me.id, boardName: "우리 작은 이사회", members: [me, bro, ji, min],
                    tracks: [app, ai, exam, book, rest], pledges: pledges, reviews: reviews, records: records, meetings: [meeting])
    }
}
