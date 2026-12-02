import type { BoardState, Pledge, BoardRecord, ReviewRequest } from './types'
import { addDays, nextWeekday, startOfDay } from './dates'

export const uid = () => crypto.randomUUID()

export function emptyState(): BoardState {
  const me = { id: uid(), name: '나', color: 'blue' as const, presence: 'idle' as const }
  return { meId: me.id, boardName: '작은 이사회', members: [me], tracks: [], pledges: [], reviews: [], records: [], meetings: [], nudges: {} }
}

// iOS Seed.demo()와 같은 데모 이사회
export function demoState(): BoardState {
  const today = startOfDay()
  const day = (n: number) => addDays(today, n)
  const hours = (n: number) => Date.now() + n * 3600_000

  const me = { id: uid(), name: '태', color: 'blue' as const, presence: 'idle' as const }
  const bro = { id: uid(), name: '형', color: 'orange' as const, presence: 'working' as const, nowDoing: 'AI 서비스 결제 붙이기', presenceSince: hours(-0.7) }
  const ji = { id: uid(), name: '지윤', color: 'green' as const, presence: 'checkedIn' as const, presenceSince: hours(-3) }
  const min = { id: uid(), name: '민', color: 'purple' as const, presence: 'resting' as const }

  const g1 = { id: uid(), title: '베타 학생 20명', metric: '가입 20명', health: 'onTrack' as const, healthNote: '지인 학부모 8명 대기' }
  const g2 = { id: uid(), title: 'TestFlight 첫 빌드', metric: '실기기 설치', health: 'atRisk' as const, healthNote: '서명 문제로 하루 밀림' }
  const app = {
    id: uid(), title: '수학 과외 앱', emoji: '📐', kind: 'personal' as const, ownerIds: [me.id], deciderId: me.id, resting: false,
    cycle: { title: '스프린트 3', start: day(-9), end: day(5), ritual: '매주 금요일 시연' },
    goals: [g1, g2],
    milestones: [
      { id: uid(), goalId: g1.id, title: '랜딩페이지', doneWhen: '도메인 연결', due: day(-3), done: true },
      { id: uid(), goalId: g1.id, title: '대기자 폼', doneWhen: '응답 10개', due: day(2), done: false },
      { id: uid(), goalId: g2.id, title: '온보딩 완성', doneWhen: '60초 안에 첫 문제', due: day(-1), done: false },
      { id: uid(), goalId: g2.id, title: 'TestFlight 업로드', doneWhen: '', due: day(4), done: false },
    ],
  }
  const ai = {
    id: uid(), title: '형의 AI 서비스', emoji: '🤖', kind: 'personal' as const, ownerIds: [bro.id], deciderId: bro.id, resting: false,
    cycle: { title: '스프린트 2', start: day(-6), end: day(8), ritual: '매주 금요일 시연' },
    goals: [{ id: uid(), title: '유료 고객 3명', metric: '결제 3건', health: 'onTrack' as const, healthNote: '' }], milestones: [],
  }
  const exam = {
    id: uid(), title: '본2 순환기 시험', emoji: '🫀', kind: 'exam' as const, ownerIds: [ji.id], deciderId: ji.id, resting: false,
    cycle: { title: '시험 주간', start: day(-3), end: day(4), ritual: '매일 저녁 범위 체크' }, goals: [], milestones: [],
  }
  const book = {
    id: uid(), title: '같이 읽는 책 · 제로 투 원', emoji: '📗', kind: 'discussion' as const, ownerIds: [me.id, bro.id, ji.id], deciderId: bro.id, resting: false,
    cycle: { title: '12월', start: day(-10), end: day(20), ritual: '토론일에 메모 공개' }, goals: [], milestones: [], discussionDate: day(3),
  }
  const essay = {
    id: uid(), title: '에세이 연재', emoji: '✍️', kind: 'writing' as const, ownerIds: [min.id], deciderId: min.id, resting: true,
    cycle: { title: '격주', start: day(-4), end: day(10), ritual: '격주 합평' }, goals: [], milestones: [],
  }

  const P = (p: Partial<Pledge> & Pick<Pledge, 'trackId' | 'ownerId' | 'title'>): Pledge =>
    ({ id: uid(), state: 'todo', postponeCount: 0, createdAt: Date.now(), due: today, ...p })
  const pledges: Pledge[] = [
    P({ trackId: app.id, ownerId: me.id, title: '온보딩 3단계 화면 완성', due: day(-1), postponeCount: 1 }),
    P({ trackId: app.id, ownerId: me.id, title: '대기자 폼 배포' }),
    P({ trackId: app.id, ownerId: me.id, title: '학부모 인터뷰 2명', state: 'doing' }),
    P({ trackId: book.id, ownerId: me.id, title: '4~6장 읽고 메모', due: day(2) }),
    P({ trackId: app.id, ownerId: me.id, title: '랜딩페이지 배포', due: day(-3), state: 'done', artifact: { kind: 'link', value: 'mathtutor.app' }, doneAt: hours(-2) }),
    P({ trackId: app.id, ownerId: me.id, title: 'TestFlight 업로드', due: day(4) }),
    P({ trackId: app.id, ownerId: me.id, title: '문제 추천 로직 리뷰 반영', due: day(1), state: 'review' }),
    P({ trackId: ai.id, ownerId: bro.id, title: '결제 연동', state: 'doing' }),
    P({ trackId: ai.id, ownerId: bro.id, title: '가격 페이지 카피', state: 'done', artifact: { kind: 'link', value: 'notion.so/pricing' }, doneAt: hours(-1) }),
    P({ trackId: exam.id, ownerId: ji.id, title: '심부전 기출 40문제', state: 'done', artifact: { kind: 'note', value: '38/40' }, doneAt: hours(-2) }),
    P({ trackId: exam.id, ownerId: ji.id, title: '부정맥 정리본 1회독' }),
    P({ trackId: essay.id, ownerId: min.id, title: '한 문단 쓰기' }),
  ]

  const R = (r: Partial<BoardRecord> & Pick<BoardRecord, 'authorId' | 'kind' | 'title'>): BoardRecord =>
    ({ id: uid(), body: '', createdAt: Date.now(), comments: [], ...r })
  const draft = R({ trackId: app.id, authorId: me.id, kind: 'writing', title: '왜 수학 과외 앱인가',
    body: '학생은 틀린 문제를 다시 보지 않는다. 다시 보게 만드는 건 의지가 아니라 구조다. 그래서 오답을 다음 날 아침 한 문제로 돌려준다. 과외 선생님은 그 결과만 보면 된다.' })
  const records: BoardRecord[] = [
    draft,
    R({ authorId: bro.id, kind: 'link', title: 'The Mom Test 요약 — 고객 인터뷰에서 거짓말을 피하는 법', url: 'https://www.youtube.com/watch?v=Hla1jzhan78',
      why: '다음 주 학부모 인터뷰 전에 같이 보면 좋겠어서', timestamp: 754, createdAt: hours(-5),
      comments: [{ id: uid(), authorId: me.id, body: '12:34 부분 질문 리스트 그대로 쓸게요', anchor: '754', createdAt: hours(-4) }] }),
    R({ authorId: ji.id, kind: 'link', title: 'FSRS — 간격 반복 알고리즘 설명', url: 'https://github.com/open-spaced-repetition',
      why: '과외 앱 복습 주기에 바로 쓸 수 있을 듯', createdAt: hours(-26) }),
    R({ trackId: book.id, authorId: bro.id, kind: 'discussionNote', title: '독점은 작은 시장에서 시작', body: '우리 이사회도 작은 시장 아닐까', revealAt: day(3) }),
    R({ trackId: book.id, authorId: ji.id, kind: 'discussionNote', title: '비밀에 대하여', body: '…', revealAt: day(3) }),
    R({ trackId: app.id, authorId: me.id, kind: 'decision', title: '결제는 베타 끝난 뒤에 붙인다', body: '베타 20명 전에는 리텐션만 본다. 결정권자: 태', createdAt: day(-5) }),
    R({ trackId: ai.id, authorId: bro.id, kind: 'decision', title: '가격은 월 9,900원 단일 요금', body: '선택지가 많으면 결정을 미룬다', createdAt: day(-2) }),
  ]

  const RV = (r: Partial<ReviewRequest> & Pick<ReviewRequest, 'fromId' | 'toId' | 'title' | 'due'>): ReviewRequest =>
    ({ id: uid(), questions: [], summary: '', comments: [], createdAt: Date.now(), ...r })
  const reviews: ReviewRequest[] = [
    RV({ fromId: bro.id, toId: me.id, title: '가격 페이지 카피', questions: ['첫 문장이 바로 이해되는지', '가격이 싸 보이는지 비싸 보이는지'], due: hours(20), createdAt: hours(-10) }),
    RV({ fromId: ji.id, toId: me.id, title: '부정맥 정리본 구조', questions: ['표가 너무 많은지'], due: day(3), createdAt: hours(-3) }),
    RV({ fromId: me.id, toId: bro.id, title: '왜 수학 과외 앱인가', subjectRecordId: draft.id, questions: ['설득력', '첫 문장'], due: day(1), createdAt: hours(-8) }),
    RV({ fromId: me.id, toId: ji.id, title: '앱 온보딩 UX', questions: ['60초 안에 끝나는지'], due: day(-1), verdict: 'revise',
      summary: '2단계에서 뭘 눌러야 할지 멈칫했어요', answeredAt: hours(-30), createdAt: day(-3) }),
  ]

  const meetDate = new Date(nextWeekday(5, today, false)); meetDate.setHours(21, 0, 0, 0)
  return {
    meId: me.id, boardName: '우리 작은 이사회', members: [me, bro, ji, min],
    tracks: [app, ai, exam, book, essay], pledges, reviews, records,
    meetings: [{ id: uid(), title: '금요일 이사회', date: meetDate.getTime(), attendeeIds: [me.id, bro.id, ji.id, min.id], place: 'FaceTime',
      agenda: [{ id: uid(), title: '베타 모집 방식', ownerId: me.id, carried: true }, { id: uid(), title: '형 서비스 가격 실험 결과', ownerId: bro.id }],
      notes: '', finalized: false }],
    lastTrackId: app.id, nudges: {},
  }
}
