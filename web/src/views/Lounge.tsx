import { useState } from 'react'
import { Lock, Play, Link2, MessageSquare, PenSquare, ArrowLeft, UserCheck } from 'lucide-react'
import { act, sel, useBoard } from '../store'
import { go, open } from '../nav'
import { Avatar, colorVar } from '../ui'
import { dueLabel, relative } from '../dates'
import { RECORD_LABEL, type BoardRecord } from '../types'

const ts = (t: number) => `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`
const jump = (url: string, t?: number) => (t == null ? url : url + (url.includes('?') ? '&' : '?') + `t=${t}`)

export default function Lounge({ recordId, simple = false }: { recordId?: string; simple?: boolean }) {
  const [tab, setTab] = useState<'feed' | 'disc' | 'writing'>('feed')
  if (recordId) return <RecordDetail id={recordId} />
  return (
    <div className="page">
      <h1 className="h1">{simple ? '공유' : '라운지'}</h1>
      <div className="sub">{simple ? '좋은 글과 영상을 왜 공유하는지 한 줄과 함께 나눠요.' : '실행과 별개로, 같이 생각을 키우는 곳이에요.'}</div>
      {simple ? <div style={{ height: 24 }} /> : <div className="tabs">
        <button className={`tab ${tab === 'feed' ? 'on' : ''}`} onClick={() => setTab('feed')}>소식</button>
        <button className={`tab ${tab === 'disc' ? 'on' : ''}`} onClick={() => setTab('disc')}>독서·영상 토론</button>
        <button className={`tab ${tab === 'writing' ? 'on' : ''}`} onClick={() => setTab('writing')}>글</button>
      </div>}
      {tab === 'feed' && <Feed />}
      {tab === 'disc' && <Discussions />}
      {tab === 'writing' && <Writings />}
    </div>
  )
}

function Feed() {
  const s = useBoard()
  const links = s.records.filter(r => r.kind === 'link').sort((a, b) => b.createdAt - a.createdAt)
  return (
    <div className="feed">
      <button className="add-row" style={{ margin: 0, height: 44, boxShadow: 'inset 0 0 0 1px var(--line)', borderRadius: 10, paddingLeft: 14 }} onClick={() => open({ kind: 'share' })}>
        <Link2 size={15} /> 링크를 붙이고 왜 공유하는지 한 줄 남겨요
      </button>
      {links.map(r => <Post key={r.id} r={r} />)}
    </div>
  )
}

function Post({ r }: { r: BoardRecord }) {
  const s = useBoard()
  const a = sel.member(s, r.authorId)
  return (
    <button className="card post" onClick={() => go({ view: 'lounge', recordId: r.id })}>
      <div className="row" style={{ fontSize: 13 }}>
        {a && <Avatar m={a} size={22} ring={false} />}<b style={{ fontWeight: 600 }}>{a?.name}</b><span className="faint">{relative(r.createdAt)}</span>
      </div>
      {r.why && <div style={{ marginTop: 8, fontSize: 15 }}>{r.why}</div>}
      {r.url && <LinkPreview r={r} />}
      {r.comments.length > 0 && <div className="row faint" style={{ marginTop: 10, fontSize: 12.5, gap: 4 }}><MessageSquare size={13} />{r.comments.length}</div>}
    </button>
  )
}

function LinkPreview({ r }: { r: BoardRecord }) {
  const yt = r.url?.includes('youtu')
  let host = r.url ?? ''
  try { host = new URL(r.url!).host.replace('www.', '') } catch { /* keep */ }
  return (
    <div className="link-prev">
      <span className="thumb" style={{ background: yt ? '#e5484d' : 'var(--accent)' }}>{yt ? <Play size={18} fill="#fff" /> : <Link2 size={18} />}</span>
      <div className="grow">
        <div style={{ fontWeight: 600, fontSize: 13.5 }}>{r.title}</div>
        <div className="row faint" style={{ fontSize: 12.5 }}>{host}{r.timestamp != null && <span style={{ color: 'var(--red)' }}>▶ {ts(r.timestamp)}</span>}</div>
      </div>
    </div>
  )
}

function Discussions() {
  const s = useBoard()
  const tracks = s.tracks.filter(t => t.kind === 'discussion')
  return (
    <div className="feed">
      {tracks.map(t => {
        const notes = s.records.filter(r => r.trackId === t.id && r.kind === 'discussionNote')
        const locked = (t.discussionDate ?? 0) > Date.now()
        const mine = notes.some(n => n.authorId === s.meId)
        return (
          <div key={t.id} className="card pad">
            <div className="row">
              <span style={{ fontSize: 32 }}>{t.emoji}</span>
              <div className="grow"><div style={{ fontWeight: 600, fontSize: 16 }}>{t.title}</div>
                {t.discussionDate && <div className="faint" style={{ fontSize: 13 }}>토론일 {dueLabel(t.discussionDate)}</div>}</div>
              <button className="btn secondary" onClick={() => open({ kind: 'record', recordKind: 'discussionNote', trackId: t.id })}><PenSquare size={14} />{mine ? '메모 더하기' : '내 메모 쓰기'}</button>
            </div>
            <div className="row" style={{ margin: '14px 0', gap: 14 }}>
              {t.ownerIds.map(id => sel.member(s, id)).filter(Boolean).map(m => {
                const wrote = notes.some(n => n.authorId === m!.id)
                return <span key={m!.id} className="row" style={{ gap: 6, opacity: wrote ? 1 : .45, fontSize: 13 }}><Avatar m={m!} size={22} ring={false} />{wrote ? <UserCheck size={14} color="var(--green)" /> : '아직'}</span>
              })}
            </div>
            {locked
              ? <div className="lock"><Lock size={14} />토론일까지 서로의 메모는 잠겨 있어요. 먼저 보면 생각이 오염되니까요.</div>
              : notes.map(n => { const a = sel.member(s, n.authorId); return (
                <div key={n.id} style={{ borderLeft: `2px solid ${a ? colorVar(a.color) : 'var(--line)'}`, padding: '4px 12px', margin: '8px 0' }}>
                  <div style={{ fontWeight: 600 }}>{n.title}</div><div className="muted">{n.body}</div>
                </div>) })}
          </div>
        )
      })}
      {tracks.length === 0 && <div className="empty">사이드바의 + 로 ‘독서·영상 토론’ 트랙을 열어요.</div>}
    </div>
  )
}

function Writings() {
  const s = useBoard()
  const ws = s.records.filter(r => r.kind === 'writing').sort((a, b) => b.createdAt - a.createdAt)
  return (
    <div className="feed">
      <button className="btn primary" style={{ alignSelf: 'flex-start' }} onClick={() => open({ kind: 'record', recordKind: 'writing' })}><PenSquare size={15} />새 글 쓰기</button>
      {ws.map(r => {
        const a = sel.member(s, r.authorId)
        return (
          <button key={r.id} className="card post" onClick={() => go({ view: 'lounge', recordId: r.id })}>
            <div style={{ fontSize: 18, fontWeight: 700, letterSpacing: '-.01em' }}>{r.title}</div>
            <div className="muted" style={{ marginTop: 6, display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{r.body}</div>
            <div className="row faint" style={{ fontSize: 12.5, marginTop: 10 }}>{a && <Avatar m={a} size={18} ring={false} />}{a?.name} · {relative(r.createdAt)}</div>
          </button>
        )
      })}
    </div>
  )
}

/** 기록 상세: 본문 + 스레드 + 영상 타임스탬프 메모 */
function RecordDetail({ id }: { id: string }) {
  const s = useBoard()
  const r = s.records.find(x => x.id === id)
  const [reply, setReply] = useState('')
  const [stamp, setStamp] = useState('')
  if (!r) return <div className="page"><div className="empty">기록을 찾을 수 없어요.</div></div>
  const a = sel.member(s, r.authorId)
  const yt = r.url?.includes('youtu')
  const send = () => {
    if (!reply.trim()) return
    const p = stamp.split(':').map(Number).filter(n => !isNaN(n))
    const sec = p.length === 2 ? p[0] * 60 + p[1] : p.length === 1 && stamp ? p[0] * 60 : undefined
    act.comment(r.id, reply.trim(), sec != null ? String(sec) : undefined)
    setReply(''); setStamp('')
  }
  return (
    <div className="page" style={{ maxWidth: 720 }}>
      <button className="btn ghost" style={{ marginLeft: -10 }} onClick={() => history.back()}><ArrowLeft size={15} />뒤로</button>
      <div className="row sub" style={{ marginTop: 16, gap: 6 }}>{a && <Avatar m={a} size={18} ring={false} />}{a?.name} · {RECORD_LABEL[r.kind]} · {relative(r.createdAt)}</div>
      <h1 className="h1">{r.title}</h1>
      {r.why && <p style={{ fontSize: 16 }}>{r.why}</p>}
      {r.url && <a href={jump(r.url, r.timestamp)} target="_blank" rel="noreferrer" style={{ color: 'inherit', textDecoration: 'none' }}><LinkPreview r={r} /></a>}
      {r.body && <div className="prose" style={{ whiteSpace: 'pre-wrap', marginTop: 16 }}>{r.body}</div>}
      <div className="row" style={{ marginTop: 16 }}>
        <button className="btn secondary" onClick={() => open({ kind: 'review', title: r.title, recordId: r.id })}>리뷰 요청</button>
      </div>

      <div className="h2">스레드 <span className="muted faint">{r.comments.length}</span></div>
      {r.comments.map(c => {
        const m = sel.member(s, c.authorId)
        return (
          <div key={c.id} className="row" style={{ alignItems: 'flex-start', gap: 10, padding: '10px 0', borderBottom: '1px solid var(--line)' }}>
            {m && <Avatar m={m} size={26} ring={false} />}
            <div className="grow">
              <div className="row" style={{ fontSize: 13 }}><b style={{ fontWeight: 600 }}>{m?.name}</b><span className="faint">{relative(c.createdAt)}</span>
                {c.anchor && r.url && <a href={jump(r.url, +c.anchor)} target="_blank" rel="noreferrer" className="chip" style={{ color: 'var(--red)', textDecoration: 'none' }}>▶ {ts(+c.anchor)}</a>}
              </div>
              <div style={{ marginTop: 2 }}>{c.body}</div>
            </div>
          </div>
        )
      })}
      <div className="row" style={{ marginTop: 14 }}>
        {yt && <input className="field" style={{ width: 72 }} placeholder="분:초" value={stamp} onChange={e => setStamp(e.target.value)} />}
        <input className="field grow" placeholder="코멘트 — Enter" value={reply} onChange={e => setReply(e.target.value)}
          onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && send()} />
        <button className="btn primary" disabled={!reply.trim()} onClick={send}>보내기</button>
      </div>
    </div>
  )
}
