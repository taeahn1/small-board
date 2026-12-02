import { useSyncExternalStore } from 'react'
import type { Artifact, BoardRecord, BoardState, Meeting, Pledge, PledgeState, Track, TrackKind, Verdict, Comment, AgendaItem } from './types'
import { KIND } from './types'
import { addDays, isOverdue, sameDay, startOfDay } from './dates'
import { demoState, emptyState, uid } from './seed'
import { pushChanges } from './supabase'

// 로컬 우선 저장소: 모든 쓰기는 즉시 localStorage에 저장되고 Supabase로 push된다 (iOS Store.swift와 같은 동작).

const KEY = 'small-board/v1'
const demo = new URLSearchParams(location.search).has('demo')

function load(): BoardState {
  if (!demo) {
    try { const s = localStorage.getItem(KEY); if (s) return JSON.parse(s) } catch { /* ignore */ }
  }
  return demo ? demoState() : emptyState()
}

let state: BoardState = load()
const listeners = new Set<() => void>()
const undoStack: BoardState[] = []

export interface Toast { id: number; text: string; undo: boolean }
let toast: Toast | null = null
let toastTimer: number | undefined

function emit() { listeners.forEach(l => l()) }
function commit(next: BoardState, opts: { undo?: boolean } = {}) {
  if (opts.undo !== false) { undoStack.push(state); if (undoStack.length > 30) undoStack.shift() }
  state = next
  if (!demo) localStorage.setItem(KEY, JSON.stringify(state))
  pushChanges(state)
  emit()
}
export function showToast(text: string, undo = true) {
  toast = { id: Date.now(), text, undo }
  clearTimeout(toastTimer)
  toastTimer = window.setTimeout(() => { toast = null; emit() }, 5000)
  emit()
}

export const getState = () => state
const subscribe = (cb: () => void) => { listeners.add(cb); return () => { listeners.delete(cb) } }
/** 상태 전체(불변 객체)를 구독한다. 파생 값은 컴포넌트에서 sel.*로 계산 */
export function useBoard(): BoardState {
  return useSyncExternalStore(subscribe, () => state)
}
export function useToast() {
  return useSyncExternalStore(subscribe, () => toast)
}

const patchPledge = (id: string, f: (p: Pledge) => Pledge) => ({ ...state, pledges: state.pledges.map(p => (p.id === id ? f(p) : p)) })
const setMePresence = (s: BoardState, presence: BoardState['members'][0]['presence'], nowDoing?: string): BoardState => ({
  ...s,
  members: s.members.map(m => (m.id === s.meId ? (m.presence === 'resting' && presence !== 'working' ? m : { ...m, presence, nowDoing, presenceSince: Date.now() }) : m)),
})

// ───────── 조회 ─────────

export const sel = {
  me: (s: BoardState) => s.members.find(m => m.id === s.meId)!,
  member: (s: BoardState, id?: string) => s.members.find(m => m.id === id),
  track: (s: BoardState, id?: string) => s.tracks.find(t => t.id === id),
  isOpen: (p: Pledge) => p.state === 'todo' || p.state === 'doing' || p.state === 'review',
  today(s: BoardState, memberId = s.meId) {
    const end = addDays(startOfDay(), 1)
    return s.pledges
      .filter(p => p.ownerId === memberId && (sel.isOpen(p) ? (p.due ?? 0) < end : !!p.doneAt && sameDay(p.doneAt, Date.now())))
      .sort((a, b) => Number(sel.isOpen(b)) - Number(sel.isOpen(a)) || (a.due ?? 0) - (b.due ?? 0))
  },
  leftovers: (s: BoardState) => s.pledges.filter(p => p.ownerId === s.meId && sel.isOpen(p) && p.due != null && isOverdue(p.due)),
  progress(s: BoardState, memberId: string) {
    const ps = sel.today(s, memberId).filter(p => p.state !== 'dropped')
    return ps.length ? ps.filter(p => p.state === 'done').length / ps.length : 0
  },
  inbox: (s: BoardState) => s.reviews.filter(r => r.toId === s.meId).sort((a, b) => Number(!!a.answeredAt) - Number(!!b.answeredAt) || a.due - b.due),
  sent: (s: BoardState) => s.reviews.filter(r => r.fromId === s.meId).sort((a, b) => b.createdAt - a.createdAt),
  keepRate(s: BoardState, id: string) {
    const closed = s.pledges.filter(p => p.ownerId === id && !p.isExample && (p.state === 'done' || p.state === 'dropped' || (p.due != null && isOverdue(p.due))))
    return closed.length ? closed.filter(p => p.state === 'done').length / closed.length : 1
  },
  reviewHours(s: BoardState, id: string) {
    const a = s.reviews.filter(r => r.toId === id && r.answeredAt)
    return a.length ? a.reduce((n, r) => n + (r.answeredAt! - r.createdAt) / 3600_000, 0) / a.length : null
  },
  goalProgress(t: Track, goalId: string) {
    const ms = t.milestones.filter(m => m.goalId === goalId)
    return ms.length ? ms.filter(m => m.done).length / ms.length : 0
  },
  cycleProgress(t: Track) {
    if (!t.cycle) return 0
    return Math.min(1, Math.max(0, (Date.now() - t.cycle.start) / (t.cycle.end - t.cycle.start)))
  },
  checkedIn: (s: BoardState) => !!s.checkInAt && sameDay(s.checkInAt, Date.now()),
  closed: (s: BoardState) => !!s.closedAt && sameDay(s.closedAt, Date.now()),
}

// ───────── 동작 ─────────

export const act = {
  undo() {
    const prev = undoStack.pop()
    if (!prev) return
    state = prev
    if (!demo) localStorage.setItem(KEY, JSON.stringify(state))
    toast = null
    emit()
  },

  addPledge(title: string, trackId: string, due?: number, ownerId?: string) {
    const p: Pledge = { id: uid(), trackId, ownerId: ownerId ?? state.meId, title, due: due ?? startOfDay(), state: 'todo', postponeCount: 0, createdAt: Date.now() }
    commit({ ...state, pledges: [...state.pledges.filter(x => !(x.trackId === trackId && x.isExample)), p], lastTrackId: trackId })
    return p
  },
  complete(id: string, artifact?: Artifact) {
    commit(patchPledge(id, p => ({ ...p, state: 'done', doneAt: p.doneAt ?? Date.now(), artifact: artifact ?? p.artifact })))
    showToast(artifact ? '완료했어요' : '완료 · 증빙 대기')
  },
  postpone(id: string, reason?: string) {
    commit(patchPledge(id, p => ({ ...p, due: addDays(startOfDay(), 1), postponeCount: p.postponeCount + 1, postponeReason: reason ?? p.postponeReason })))
    showToast('내일로 미뤘어요')
  },
  needsReason: (id: string) => (state.pledges.find(p => p.id === id)?.postponeCount ?? 0) >= 2,
  move(id: string, to: PledgeState) {
    const p = state.pledges.find(x => x.id === id)
    if (!p || p.state === to) return
    if (to === 'done') return act.complete(id)
    commit(patchPledge(id, x => ({ ...x, state: to, doneAt: undefined })))
  },
  update(id: string, patch: Partial<Pledge>) { commit(patchPledge(id, p => ({ ...p, ...patch }))) },
  remove(id: string) {
    commit({ ...state, pledges: state.pledges.filter(p => p.id !== id) })
    showToast('삭제했어요')
  },

  checkIn(keep: string[], news: { title: string; trackId: string; due?: number }[]) {
    const today = startOfDay()
    let s: BoardState = { ...state, pledges: state.pledges.map(p => (keep.includes(p.id) ? { ...p, due: today } : p)) }
    s.pledges = [...s.pledges, ...news.map(n => ({ id: uid(), trackId: n.trackId, ownerId: s.meId, title: n.title, due: n.due ?? today, state: 'todo' as const, postponeCount: 0, createdAt: Date.now() }))]
    s = setMePresence({ ...s, checkInAt: Date.now() }, 'checkedIn')
    commit(s)
  },
  startFocus(pledgeId?: string) {
    const target = pledgeId ?? sel.today(state).find(sel.isOpen)?.id
    const title = state.pledges.find(p => p.id === target)?.title
    let s: BoardState = { ...state, focusStart: Date.now(), focusPledgeId: target, checkInAt: state.checkInAt && sameDay(state.checkInAt, Date.now()) ? state.checkInAt : Date.now() }
    s.pledges = s.pledges.map(p => (p.id === target && p.state === 'todo' ? { ...p, state: 'doing' } : p))
    commit(setMePresence(s, 'working', title), { undo: false })
  },
  endFocus() { commit(setMePresence({ ...state, focusStart: undefined }, 'checkedIn'), { undo: false }) },
  closeDay(drops: Record<string, string>) {
    const tomorrow = addDays(startOfDay(), 1)
    let pledges = state.pledges.map(p => (drops[p.id] ? { ...p, state: 'dropped' as const, dropReason: drops[p.id], doneAt: Date.now() } : p))
    pledges = pledges.map(p => (p.ownerId === state.meId && sel.isOpen(p) && (p.due ?? 0) < tomorrow ? { ...p, due: tomorrow, postponeCount: p.postponeCount + 1 } : p))
    const done = pledges.filter(p => p.ownerId === state.meId && p.state === 'done' && p.doneAt && sameDay(p.doneAt, Date.now()))
    const rec: BoardRecord = { id: uid(), authorId: state.meId, kind: 'daily', title: '오늘 마감', createdAt: Date.now(), comments: [],
      body: done.map(p => `✓ ${p.title}${p.artifact ? ` — ${p.artifact.value}` : ''}`).join('\n') }
    commit(setMePresence({ ...state, pledges, records: [...state.records, rec], closedAt: Date.now(), focusStart: undefined }, 'idle'))
  },

  addTrack(title: string, emoji: string, kind: TrackKind, ownerIds: string[], deciderId?: string) {
    const k = KIND[kind]
    const start = startOfDay()
    const t: Track = { id: uid(), title, emoji, kind, ownerIds: ownerIds.length ? ownerIds : [state.meId], deciderId, resting: false, goals: [], milestones: [],
      cycle: kind === 'blank' ? undefined : { title: '사이클 1', start, end: addDays(start, k.days), ritual: k.ritual },
      discussionDate: kind === 'discussion' ? addDays(start, k.days) : undefined }
    const ex: Pledge = { id: uid(), trackId: t.id, ownerId: state.meId, title: k.example, due: addDays(start, 2), state: 'todo', postponeCount: 0, createdAt: Date.now(), isExample: true }
    commit({ ...state, tracks: [...state.tracks, t], pledges: [...state.pledges, ex], lastTrackId: t.id })
    return t
  },
  updateTrack(t: Track) { commit({ ...state, tracks: state.tracks.map(x => (x.id === t.id ? t : x)) }) },
  toggleRest(id: string) {
    const tracks = state.tracks.map(t => (t.id === id ? { ...t, resting: !t.resting } : t))
    const anyRest = tracks.some(t => t.ownerIds.includes(state.meId) && t.resting)
    commit({ ...state, tracks, members: state.members.map(m => (m.id === state.meId ? { ...m, presence: anyRest ? 'resting' : sel.checkedIn(state) ? 'checkedIn' : 'idle' } : m)) })
  },

  requestReview(title: string, toId: string, due: number, questions: string[], pledgeId?: string, recordId?: string) {
    const r = { id: uid(), fromId: state.meId, toId, title, due, questions: questions.filter(Boolean), summary: '', comments: [], createdAt: Date.now(), subjectPledgeId: pledgeId, subjectRecordId: recordId }
    const s = { ...state, reviews: [...state.reviews, r] }
    if (pledgeId) s.pledges = s.pledges.map(p => (p.id === pledgeId && p.state !== 'done' ? { ...p, state: 'review' } : p))
    commit(s)
    showToast(`${sel.member(state, toId)?.name}님에게 리뷰를 요청했어요`)
  },
  answer(id: string, verdict: Verdict, summary: string, comments: Comment[]) {
    commit({ ...state, reviews: state.reviews.map(r => (r.id === id ? { ...r, verdict, summary, comments: [...r.comments, ...comments], answeredAt: Date.now() } : r)) })
    showToast('리뷰를 보냈어요', false)
  },

  addRecord(r: Omit<BoardRecord, 'id' | 'createdAt' | 'comments' | 'authorId'>) {
    commit({ ...state, records: [...state.records, { ...r, id: uid(), createdAt: Date.now(), comments: [], authorId: state.meId }] })
  },
  comment(recordId: string, body: string, anchor?: string) {
    commit({ ...state, records: state.records.map(r => (r.id === recordId ? { ...r, comments: [...r.comments, { id: uid(), authorId: state.meId, body, anchor, createdAt: Date.now() }] } : r)) }, { undo: false })
  },

  canNudge: (id: string) => !(state.nudges[id] && sameDay(state.nudges[id], Date.now())),
  nudge(id: string, cheer: boolean) {
    if (!act.canNudge(id)) return
    commit({ ...state, nudges: { ...state.nudges, [id]: Date.now() } }, { undo: false })
    showToast(`${sel.member(state, id)?.name}님을 ${cheer ? '응원했어요 👏' : '콕 찔렀어요 👉'}`, false)
  },

  autoAgenda(): AgendaItem[] {
    const items: AgendaItem[] = []
    for (const t of state.tracks) {
      const ps = state.pledges.filter(p => p.trackId === t.id && !p.isExample)
      items.push({ id: uid(), title: `${t.emoji} ${t.title} — 완료 ${ps.filter(p => p.state === 'done').length} · 남음 ${ps.filter(sel.isOpen).length}`, ownerId: t.ownerIds[0] })
      for (const m of t.milestones) if (!m.done && isOverdue(m.due)) items.push({ id: uid(), title: `마일스톤 지남: ${m.title}`, ownerId: t.ownerIds[0] })
    }
    return items
  },
  finalize(m: Meeting, decisions: string[], actions: { title: string; ownerId: string }[]) {
    const recs: BoardRecord[] = [
      { id: uid(), authorId: state.meId, kind: 'meeting', title: m.title, body: m.agenda.map(a => `- ${a.title}`).join('\n'), createdAt: Date.now(), comments: [] },
      ...decisions.filter(Boolean).map(d => ({ id: uid(), authorId: state.meId, kind: 'decision' as const, title: d, body: `${m.title}에서 결정`, createdAt: Date.now(), comments: [] })),
    ]
    const pledges: Pledge[] = actions.filter(a => a.title).map(a => ({
      id: uid(), trackId: state.tracks.find(t => t.ownerIds.includes(a.ownerId))?.id ?? state.tracks[0].id, ownerId: a.ownerId, title: a.title,
      due: addDays(startOfDay(), 7), state: 'todo', postponeCount: 0, createdAt: Date.now() }))
    commit({ ...state, meetings: state.meetings.map(x => (x.id === m.id ? { ...m, finalized: true } : x)), records: [...state.records, ...recs], pledges: [...state.pledges, ...pledges] })
    showToast('회의록을 확정했어요', false)
  },

  setProfile(name: string, color: BoardState['members'][0]['color']) {
    commit({ ...state, members: state.members.map(m => (m.id === state.meId ? { ...m, name, color } : m)) }, { undo: false })
  },
  setBoardName(boardName: string) { commit({ ...state, boardName }, { undo: false }) },
  setLastTrack(id: string) { state = { ...state, lastTrackId: id } },

  markdown(trackId: string) {
    const t = sel.track(state, trackId)
    if (!t) return ''
    let s = `# ${t.emoji} ${t.title}\n\n`
    if (t.goals.length) s += '## 목표\n' + t.goals.map(g => `- ${g.title} (${g.metric}) — ${Math.round(sel.goalProgress(t, g.id) * 100)}%`).join('\n') + '\n\n'
    s += '## 약속\n' + state.pledges.filter(p => p.trackId === t.id && !p.isExample).map(p => `- [${p.state === 'done' ? 'x' : ' '}] ${p.title}${p.artifact ? ` → ${p.artifact.value}` : ''}`).join('\n')
    const recs = state.records.filter(r => r.trackId === t.id)
    if (recs.length) s += '\n\n## 기록\n' + recs.map(r => `### ${r.title}\n${r.body}`).join('\n\n')
    return s
  },
}

// ⌘Z = 되돌리기
window.addEventListener('keydown', e => {
  const typing = (e.target as HTMLElement)?.closest('input, textarea, [contenteditable]')
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z' && !e.shiftKey && !typing) { e.preventDefault(); act.undo() }
})
