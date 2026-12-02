// 단순 모드 (iOS Board/StoreSimple.swift와 같은 규칙)
//  · 개념은 '약속'과 '크루'. 트랙은 #태그로만 보인다 (태그 없으면 기본 트랙 '내 일')
//  · 목록은 오늘 / 내일 / 이번 주 / 나중에
//  · '매일 … 금요일까지' 는 날마다 하나씩
import { useSyncExternalStore } from 'react'
import { act, getState, sel } from './store'
import type { BoardState, Pledge } from './types'
import { addDays, nextWeekday, parseNatural, sameDay, startOfDay } from './dates'

// ───────── 고급 기능 스위치 ─────────
const ADV = 'crew/advanced'
const advLs = new Set<() => void>()
export const isAdvanced = () => localStorage.getItem(ADV) === '1'
export const setAdvanced = (v: boolean) => { localStorage.setItem(ADV, v ? '1' : '0'); advLs.forEach(f => f()) }
export const useAdvanced = () => useSyncExternalStore(f => { advLs.add(f); return () => { advLs.delete(f) } }, isAdvanced)

// ───────── 묶음 ─────────
export type Bucket = 'today' | 'tomorrow' | 'week' | 'later'
export const BUCKETS: { id: Bucket; title: string }[] = [
  { id: 'today', title: '오늘' }, { id: 'tomorrow', title: '내일' }, { id: 'week', title: '이번 주' }, { id: 'later', title: '나중에' },
]

export function bucketOf(p: Pledge): Bucket {
  if (p.due == null) return 'later'
  const d = Math.round((startOfDay(p.due) - startOfDay()) / 86400000)
  if (d <= 0) return 'today'
  if (d === 1) return 'tomorrow'
  if (d <= 7) return 'week'
  return 'later'
}

export function myPledges(s: BoardState, b: Bucket): Pledge[] {
  const mine = s.pledges.filter(p => p.ownerId === s.meId && !p.isExample)
  const open = mine.filter(p => sel.isOpen(p) && bucketOf(p) === b).sort((a, c) => (a.due ?? Infinity) - (c.due ?? Infinity) || a.createdAt - c.createdAt)
  if (b !== 'today') return open
  const doneToday = mine.filter(p => p.state === 'done' && p.doneAt && sameDay(p.doneAt, Date.now())).sort((a, c) => (a.doneAt ?? 0) - (c.doneAt ?? 0))
  return [...open, ...doneToday]
}

// ───────── 트랙 = 태그 ─────────
export function defaultTrackId(): string {
  const s = getState()
  const t = s.tracks.find(t => t.ownerIds.includes(s.meId) && t.title === '내 일') ?? s.tracks.find(t => t.ownerIds.includes(s.meId))
  return t ? t.id : act.addTrack('내 일', '✅', 'blank', [s.meId], s.meId).id
}
export function tagOf(s: BoardState, p: Pledge): string | null {
  const t = sel.track(s, p.trackId)
  if (!t || t.title === '내 일') return null
  return t.title
}
function trackForTag(tag: string): string {
  const s = getState()
  const t = s.tracks.find(t => t.ownerIds.includes(s.meId) && t.title.toLowerCase() === tag.toLowerCase())
  return t ? t.id : act.addTrack(tag, '#', 'blank', [s.meId], s.meId).id
}

// ───────── 한 줄 입력 ─────────
export interface Parsed { title: string; due?: number; tag?: string; daily: boolean; until?: number }

export function parseLine(raw: string): Parsed {
  let text = raw.trim()
  let tag: string | undefined
  const tm = text.match(/#([^\s#]+)/)
  if (tm) { tag = tm[1]; text = text.replace(tm[0], ' ') }
  let daily = false
  if (/(^|\s)매일(\s|$)/.test(text)) { daily = true; text = text.replace(/(^|\s)매일(\s|$)/, ' ') }
  text = text.replace(/\s+/g, ' ').trim()
  const p = parseNatural(text)
  let due: number | undefined
  if (p) { due = p.date; if (p.rest) text = p.rest }
  return { title: text, due: daily ? undefined : due, tag, daily, until: daily ? due : undefined }
}

/** 입력 한 줄 → 약속. 반환: 만든 개수 */
export function addLine(raw: string, date?: number): number {
  const p = parseLine(raw)
  if (date != null) { p.due = startOfDay(date); p.daily = false }
  if (!p.title) return 0
  const trackId = p.tag ? trackForTag(p.tag) : defaultTrackId()
  const today = startOfDay()
  if (p.daily) {
    const end = p.until ?? addDays(today, 6)
    let n = 0
    for (let d = today; d <= end && n < 31; d = addDays(d, 1), n++) act.addPledge(p.title, trackId, d)
    return n
  }
  act.addPledge(p.title, trackId, p.due ?? today)
  return 1
}

// ───────── 빠른 동작 ─────────
export function quickComplete(id: string) {
  act.complete(id)
  const s = getState()
  if (s.focusPledgeId === id && s.focusStart) act.endFocus()
}
export const reopen = (id: string) => act.update(id, { state: 'todo', doneAt: undefined })

export function moveTo(id: string, b: Bucket) {
  const today = startOfDay()
  const due = b === 'today' ? today : b === 'tomorrow' ? addDays(today, 1) : b === 'week' ? nextWeekday(5, addDays(today, 2)) : undefined
  act.update(id, { due })
}

export const setDue = (id: string, date?: number) => act.update(id, { due: date == null ? undefined : startOfDay(date) })

export function askLook(pledgeId: string, to: string) {
  const p = getState().pledges.find(x => x.id === pledgeId)
  if (p) act.requestReview(p.title, to, Date.now() + 86400000, [], pledgeId)
}
export const quickAnswer = (reviewId: string, good: boolean, note = '') => act.answer(reviewId, good ? 'good' : 'revise', note, [])
