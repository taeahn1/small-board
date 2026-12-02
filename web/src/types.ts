// iOS 앱(Board/Shared/Models.swift)과 같은 다섯 블록 모델

export type MemberColor = 'blue' | 'green' | 'orange' | 'pink' | 'purple' | 'teal' | 'indigo' | 'red'
export type Presence = 'idle' | 'working' | 'checkedIn' | 'resting'

export interface Member {
  id: string
  name: string
  color: MemberColor
  presence: Presence
  nowDoing?: string
  presenceSince?: number
}

export type TrackKind = 'personal' | 'exam' | 'shared' | 'discussion' | 'writing' | 'blank'
export type Health = 'onTrack' | 'atRisk' | 'offTrack'

export interface Cycle { title: string; start: number; end: number; ritual: string }
export interface Goal { id: string; title: string; metric: string; health: Health; healthNote: string }
export interface Milestone { id: string; goalId?: string; title: string; doneWhen: string; due: number; done: boolean }

export interface Track {
  id: string
  title: string
  emoji: string
  kind: TrackKind
  ownerIds: string[]
  deciderId?: string
  resting: boolean
  cycle?: Cycle
  goals: Goal[]
  milestones: Milestone[]
  discussionDate?: number
}

export type PledgeState = 'todo' | 'doing' | 'review' | 'done' | 'dropped'
export type ArtifactKind = 'link' | 'photo' | 'file' | 'note'
export interface Artifact { kind: ArtifactKind; value: string }

export interface Pledge {
  id: string
  trackId: string
  ownerId: string
  title: string
  due?: number
  state: PledgeState
  artifact?: Artifact
  postponeCount: number
  postponeReason?: string
  dropReason?: string
  createdAt: number
  doneAt?: number
  isExample?: boolean
}

export type Verdict = 'good' | 'revise'
export interface Comment { id: string; authorId: string; body: string; anchor?: string; createdAt: number }

export interface ReviewRequest {
  id: string
  fromId: string
  toId: string
  title: string
  subjectRecordId?: string
  subjectPledgeId?: string
  questions: string[]
  due: number
  verdict?: Verdict
  summary: string
  answeredAt?: number
  comments: Comment[]
  createdAt: number
}

export type RecordKind = 'note' | 'link' | 'writing' | 'meeting' | 'decision' | 'daily' | 'weekly' | 'discussionNote'

export interface BoardRecord {
  id: string
  trackId?: string
  authorId: string
  kind: RecordKind
  title: string
  body: string
  url?: string
  why?: string
  revealAt?: number
  timestamp?: number
  createdAt: number
  comments: Comment[]
}

export interface AgendaItem { id: string; title: string; ownerId?: string; carried?: boolean; done?: boolean }
export interface Meeting {
  id: string
  title: string
  date: number
  attendeeIds: string[]
  place: string
  agenda: AgendaItem[]
  notes: string
  finalized: boolean
}

export interface BoardState {
  meId: string
  boardName: string
  members: Member[]
  tracks: Track[]
  pledges: Pledge[]
  reviews: ReviewRequest[]
  records: BoardRecord[]
  meetings: Meeting[]
  checkInAt?: number
  closedAt?: number
  focusStart?: number
  focusPledgeId?: string
  lastTrackId?: string
  nudges: Record<string, number>
}

export const KIND: Record<TrackKind, { title: string; blurb: string; emoji: string; days: number; ritual: string; example: string }> = {
  personal: { title: '개인 프로젝트', blurb: '2주 스프린트 · 금요일 시연', emoji: '🛠️', days: 14, ritual: '매주 금요일 시연', example: '랜딩페이지 배포' },
  exam: { title: '시험 공부', blurb: '시험일까지 · 매일 범위 약속', emoji: '📚', days: 7, ritual: '매일 저녁 범위 체크', example: '3단원 기출 30문제' },
  shared: { title: '공동 트랙', blurb: '담당자와 최종 결정권자', emoji: '🤝', days: 14, ritual: '매주 금요일 시연', example: '역할 나누기 문서' },
  discussion: { title: '독서·영상 토론', blurb: '범위·토론일 · 토론일에 공개', emoji: '🎬', days: 30, ritual: '토론일에 메모 공개', example: '1~3장 읽고 메모' },
  writing: { title: '글쓰기', blurb: '초안 → 리뷰 → 고쳐쓰기', emoji: '✍️', days: 14, ritual: '격주 합평', example: '초안 1,000자' },
  blank: { title: '빈 트랙', blurb: '블록을 직접 조합', emoji: '📌', days: 0, ritual: '', example: '첫 약속 하나' },
}

export const STATE_LABEL: Record<PledgeState, string> = { todo: '할 일', doing: '진행 중', review: '리뷰 대기', done: '완료', dropped: '버림' }
export const HEALTH: Record<Health, { label: string; color: string }> = {
  onTrack: { label: '순항', color: 'var(--green)' },
  atRisk: { label: '주의', color: 'var(--orange)' },
  offTrack: { label: '위험', color: 'var(--red)' },
}
export const RECORD_LABEL: Record<RecordKind, string> = {
  note: '메모', link: '소식', writing: '글', meeting: '회의록', decision: '결정', daily: '데일리 로그', weekly: '주간 보고', discussionNote: '토론 메모',
}
export const PRESENCE_LABEL: Record<Presence, string> = { idle: '아직', working: '출근 중', checkedIn: '체크인', resting: '쉼 모드' }
