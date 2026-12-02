import { useSyncExternalStore } from 'react'
import type { RecordKind } from './types'

// 화면 이동과 모달 상태 (주소창 해시와 동기화: 뒤로가기 지원)

export type Route =
  | { view: 'today' }
  | { view: 'track'; id: string }
  | { view: 'board'; reviewId?: string }
  | { view: 'lounge'; recordId?: string }

export type ModalRoute =
  | { kind: 'add' }
  | { kind: 'checkIn' }
  | { kind: 'closeDay' }
  | { kind: 'complete'; id: string }
  | { kind: 'postpone'; id: string }
  | { kind: 'review'; title: string; pledgeId?: string; recordId?: string }
  | { kind: 'newTrack' }
  | { kind: 'share' }
  | { kind: 'record'; recordKind: RecordKind; trackId?: string }
  | { kind: 'settings' }
  | { kind: 'member'; id: string }
  | { kind: 'meeting'; id: string }
  | { kind: 'palette' }

function parse(): Route {
  const [v, id] = location.hash.replace(/^#\/?/, '').split('/')
  if (v === 'track' && id) return { view: 'track', id }
  if (v === 'board') return { view: 'board', reviewId: id }
  if (v === 'lounge') return { view: 'lounge', recordId: id }
  return { view: 'today' }
}
const toHash = (r: Route) =>
  r.view === 'track' ? `#/track/${r.id}` : r.view === 'board' ? `#/board${r.reviewId ? '/' + r.reviewId : ''}` : r.view === 'lounge' ? `#/lounge${r.recordId ? '/' + r.recordId : ''}` : '#/'

let route = parse()
let modal: ModalRoute | null = null
const ls = new Set<() => void>()
const emit = () => ls.forEach(l => l())
const sub = (cb: () => void) => { ls.add(cb); return () => { ls.delete(cb) } }
window.addEventListener('hashchange', () => { route = parse(); emit() })

export const go = (r: Route) => { if (toHash(r) !== location.hash) location.hash = toHash(r); route = r; emit() }
export const open = (m: ModalRoute | null) => { modal = m; emit() }
export const useRoute = () => useSyncExternalStore(sub, () => route)
export const useModal = () => useSyncExternalStore(sub, () => modal)
