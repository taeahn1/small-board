import { createClient, type Session } from '@supabase/supabase-js'
import type { BoardState } from './types'

// iOS 앱과 같은 Supabase 프로젝트. publishable 키는 공개용(브라우저에 들어가도 되는) 키다.
export const supabase = createClient(
  'https://lfimpwetbsbtbqaezpyw.supabase.co',
  'sb_publishable_His4PILb1TYAE3wgi5Nr2A_o67ejriA',
)

let session: Session | null = null
supabase.auth.getSession().then(r => { session = r.data.session })
supabase.auth.onAuthStateChange((_e, s) => { session = s })

export const isSignedIn = () => !!session
export const boardId = () => localStorage.getItem('small-board/boardId')

export async function sendMagicLink(email: string) {
  return supabase.auth.signInWithOtp({ email, options: { emailRedirectTo: location.href.split('?')[0] } })
}

let timer: number | undefined
/** 디바운스 upsert (같은 id라 여러 번 와도 한 번 반영) */
export function pushChanges(s: BoardState) {
  if (!session || !boardId()) return
  clearTimeout(timer)
  timer = window.setTimeout(async () => {
    await supabase.from('tracks').upsert(s.tracks.map(t => ({ id: t.id, board_id: boardId(), title: t.title, emoji: t.emoji, kind: t.kind, owner_ids: t.ownerIds, resting: t.resting })))
    await supabase.from('pledges').upsert(s.pledges.filter(p => !p.isExample).map(p => ({
      id: p.id, track_id: p.trackId, owner_id: p.ownerId, title: p.title, due_on: p.due ? new Date(p.due).toISOString().slice(0, 10) : null,
      state: p.state, artifact_kind: p.artifact?.kind ?? null, artifact: p.artifact?.value ?? null, postpone_count: p.postponeCount, drop_reason: p.dropReason ?? null,
    })))
  }, 1500)
}
