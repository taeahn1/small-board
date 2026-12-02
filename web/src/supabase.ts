import { createClient, type RealtimeChannel, type Session } from '@supabase/supabase-js'
import type { BoardState, Member, MemberColor, Presence } from './types'

// iOS 앱과 같은 Supabase 프로젝트. publishable 키는 브라우저에 들어가도 되는 공개용 키다.
export const supabase = createClient(
  'https://lfimpwetbsbtbqaezpyw.supabase.co',
  'sb_publishable_His4PILb1TYAE3wgi5Nr2A_o67ejriA',
  { auth: { persistSession: true, autoRefreshToken: true } },
)

// ───────── 로그인 (이메일 6자리 코드: 앱과 웹이 같은 계정) ─────────

export let session: Session | null = null
const authListeners = new Set<() => void>()
export const onAuth = (f: () => void) => { authListeners.add(f); return () => { authListeners.delete(f) } }
export const authReady = supabase.auth.getSession().then(r => { session = r.data.session; authListeners.forEach(f => f()) })
supabase.auth.onAuthStateChange((_e, s) => { session = s; authListeners.forEach(f => f()) })

/** 로그인 메일 보내기. 기본 메일에는 로그인 링크가 들어 있고, 누르면 이 웹으로 돌아와 자동 로그인된다.
 *  (메일 템플릿에 {{ .Token }}이 있으면 6자리 코드로도 로그인 가능 — 커스텀 SMTP 설정 후) */
export const sendCode = (email: string) => supabase.auth.signInWithOtp({
  email: email.trim(),
  options: { shouldCreateUser: true, emailRedirectTo: location.origin + location.pathname },
})
/** Apple 로그인 (웹): Apple → Supabase 콜백 → 이 페이지로 돌아와 자동 로그인 */
export const signInWithApple = () => supabase.auth.signInWithOAuth({ provider: 'apple', options: { redirectTo: location.origin + location.pathname } })
export const verifyCode =(email: string, token: string) => supabase.auth.verifyOtp({ email: email.trim(), token: token.trim(), type: 'email' })
export const signOut = () => supabase.auth.signOut()

// ───────── 이사회 ─────────

export interface BoardRow { id: string; name: string; invite_code: string }
export async function myBoards(): Promise<BoardRow[]> {
  const { data } = await supabase.from('boards').select('id,name,invite_code').order('created_at')
  return data ?? []
}
export async function createBoard(name: string): Promise<BoardRow> {
  const { data, error } = await supabase.rpc('create_board', { board_name: name })
  if (error) throw error
  return data as BoardRow
}
export async function joinBoard(code: string): Promise<BoardRow> {
  const { data, error } = await supabase.rpc('join_board', { code })
  if (error) throw error
  return data as BoardRow
}
export async function renameBoard(id: string, name: string) { await supabase.from('boards').update({ name }).eq('id', id) }
export async function deleteAccount() { await supabase.rpc('delete_account'); await signOut() }

export const inviteLink = (code: string) => `https://taeahn1.github.io/small-board/join.html?c=${code}`

// ───────── 동기화 엔진 ─────────
// 로컬 우선: 화면은 항상 로컬 상태를 그린다. 바뀐 문서는 outbox(localStorage)에 쌓였다가 서버로 간다.
// 서버 → 로컬: 처음 한 번 전체 + 이후 '마지막 동기화 이후 바뀐 것'만, 그리고 실시간 구독.

export type DocKind = 'track' | 'pledge' | 'review' | 'record' | 'meeting'
const COLL: Record<DocKind, keyof BoardState> = { track: 'tracks', pledge: 'pledges', review: 'reviews', record: 'records', meeting: 'meetings' }
export const KINDS = Object.keys(COLL) as DocKind[]
export const collOf = (k: DocKind) => COLL[k] as 'tracks' | 'pledges' | 'reviews' | 'records' | 'meetings'

interface Outgoing { id: string; kind: DocKind; data: unknown | null }
type Applier = (docs: { id: string; kind: DocKind; data: any; deleted: boolean }[], members?: Member[]) => void

const OUTBOX = 'crew/outbox'
const CURSOR = 'crew/cursor'
export type SyncStatus = 'off' | 'syncing' | 'ok' | 'offline'
let status: SyncStatus = 'off'
const statusListeners = new Set<() => void>()
export const getStatus = () => status
export const onStatus = (f: () => void) => { statusListeners.add(f); return () => { statusListeners.delete(f) } }
const setStatus = (s: SyncStatus) => { status = s; statusListeners.forEach(f => f()) }

let boardId: string | null = null
let apply: Applier | null = null
let channel: RealtimeChannel | null = null
let flushTimer: number | undefined

const readOutbox = (): Outgoing[] => { try { return JSON.parse(localStorage.getItem(OUTBOX) || '[]') } catch { return [] } }
const writeOutbox = (o: Outgoing[]) => localStorage.setItem(OUTBOX, JSON.stringify(o))

/** 바뀐 문서를 outbox에 넣는다. 같은 id는 마지막 것만 남긴다 */
export function enqueue(items: Outgoing[]) {
  if (!items.length) return
  const map = new Map(readOutbox().map(o => [o.id, o]))
  for (const it of items) map.set(it.id, it)
  writeOutbox([...map.values()])
  clearTimeout(flushTimer)
  flushTimer = window.setTimeout(flush, 400)
}

let flushing = false
export async function flush() {
  if (!boardId || !session || flushing) return
  const box = readOutbox()
  if (!box.length) return
  flushing = true
  setStatus('syncing')
  try {
    const now = new Date().toISOString()
    const rows = box.map(o => ({ id: o.id, board_id: boardId, kind: o.kind, data: o.data ?? {}, deleted_at: o.data == null ? now : null }))
    const { error } = await supabase.from('docs').upsert(rows)
    if (error) throw error
    // 보내는 동안 새로 쌓인 것은 남긴다
    const sent = new Set(box.map(o => o.id + JSON.stringify(o.data)))
    writeOutbox(readOutbox().filter(o => !sent.has(o.id + JSON.stringify(o.data))))
    setStatus('ok')
  } catch {
    setStatus('offline')
    window.setTimeout(flush, 5000)
  } finally { flushing = false }
  if (readOutbox().length) window.setTimeout(flush, 300)
}

async function pull() {
  if (!boardId || !apply) return
  const cursorKey = `${CURSOR}/${boardId}`
  const since = localStorage.getItem(cursorKey) ?? '1970-01-01T00:00:00Z'
  let latest = since
  for (let from = 0; ; from += 1000) {
    const { data, error } = await supabase.from('docs').select('id,kind,data,updated_at,deleted_at')
      .eq('board_id', boardId).gt('updated_at', since).order('updated_at').range(from, from + 999)
    if (error) throw error
    if (!data?.length) break
    apply(data.map(d => ({ id: d.id, kind: d.kind as DocKind, data: d.data, deleted: !!d.deleted_at })))
    latest = data[data.length - 1].updated_at
    if (data.length < 1000) break
  }
  localStorage.setItem(cursorKey, latest)
  await pullMembers()
}

async function pullMembers() {
  if (!boardId || !apply) return
  const { data } = await supabase.from('board_members').select('user_id, profiles(id,name,color,status,status_note,status_since)').eq('board_id', boardId)
  const members: Member[] = (data ?? []).map((r: any) => r.profiles).filter(Boolean).map((p: any) => ({
    id: p.id, name: p.name || '멤버', color: (p.color || 'blue') as MemberColor,
    presence: (p.status || 'idle') as Presence, nowDoing: p.status_note ?? undefined,
    presenceSince: p.status_since ? Date.parse(p.status_since) : undefined,
  }))
  if (members.length) apply([], members)
}

export async function pushProfile(m: Member) {
  if (!session) return
  await supabase.from('profiles').update({
    name: m.name, color: m.color, status: m.presence, status_note: m.nowDoing ?? null,
    status_since: m.presenceSince ? new Date(m.presenceSince).toISOString() : null,
  }).eq('id', session.user.id)
}

export async function startSync(id: string, applier: Applier) {
  boardId = id
  apply = applier
  setStatus('syncing')
  channel?.unsubscribe()
  channel = supabase.channel(`board-${id}`)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'docs', filter: `board_id=eq.${id}` }, p => {
      const d: any = p.new
      if (!d?.id) return
      apply?.([{ id: d.id, kind: d.kind, data: d.data, deleted: !!d.deleted_at }])
      localStorage.setItem(`${CURSOR}/${id}`, d.updated_at)
    })
    .on('postgres_changes', { event: '*', schema: 'public', table: 'profiles' }, () => { pullMembers() })
    .on('postgres_changes', { event: '*', schema: 'public', table: 'board_members', filter: `board_id=eq.${id}` }, () => { pullMembers() })
    .subscribe(s => { if (s === 'SUBSCRIBED') pull().then(() => setStatus('ok')).catch(() => setStatus('offline')) })
  await flush()
  await pull().catch(() => setStatus('offline'))
  setStatus(readOutbox().length ? 'syncing' : 'ok')
}

export function stopSync() {
  channel?.unsubscribe(); channel = null; boardId = null; apply = null; setStatus('off')
}

// 다시 온라인이 되거나 탭으로 돌아오면 밀린 것 보내고 새것 받기
window.addEventListener('online', () => { flush(); pull().catch(() => {}) })
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') { flush(); pull().catch(() => {}) } })
