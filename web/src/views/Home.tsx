import { useRef, useState, type CSSProperties } from 'react'
import { Play, Square, ArrowUp, Calendar, Repeat, ChevronRight, Eye, Paperclip, Trash2, ArrowRight, Check as CheckIcon } from 'lucide-react'
import { act, sel, useBoard } from '../store'
import { open } from '../nav'
import { Avatar, colorVar, fmtElapsed, showMenu, useTick } from '../ui'
import { dueLabel, isOverdue, longDate } from '../dates'
import { PRESENCE_LABEL, type Pledge } from '../types'
import { BUCKETS, addLine, askLook, bucketOf, moveTo, myPledges, parseLine, quickAnswer, quickComplete, reopen, setDue, tagOf, type Bucket } from '../simple'

/** 단순 모드의 메인 화면: 크루 줄 + 약속 묶음(오늘·내일·이번 주·나중에) + 아래 입력창 */
export default function Home() {
  const s = useBoard()
  useTick(1000)
  const [openB, setOpenB] = useState<Set<Bucket>>(new Set(['today']))
  const toggle = (b: Bucket) => setOpenB(x => { const n = new Set(x); n.has(b) ? n.delete(b) : n.add(b); return n })
  const asks = sel.inbox(s).filter(r => !r.answeredAt)

  return (
    <div style={{ display: 'flex', flexDirection: 'column', minHeight: '100%' }}>
      <div className="page" style={{ flex: 1, paddingBottom: 40, width: '100%' }}>
        <div className="sub">{longDate()}</div>
        <h1 className="h1">오늘</h1>

        {/* 크루 줄 */}
        <div className="presence" style={{ marginTop: 14 }}>
          {s.members.map(m => (
            <button key={m.id} className="pres" onClick={() => open({ kind: 'member', id: m.id })}
              onContextMenu={e => m.id !== s.meId && showMenu(e, [
                { label: '응원하기 👏', onClick: () => act.nudge(m.id, true), disabled: !act.canNudge(m.id) },
                { label: '콕 찌르기 👉', onClick: () => act.nudge(m.id, false), disabled: !act.canNudge(m.id) },
              ])}>
              <Avatar m={m} size={32} />
              <div style={{ textAlign: 'left' }}>
                <div className="nm">{m.id === s.meId ? '나' : m.name}</div>
                <div className={`st ${m.presence}`}>{m.presence === 'working' && m.nowDoing ? m.nowDoing : `${PRESENCE_LABEL[m.presence]} · ${Math.round(sel.progress(s, m.id) * 100)}%`}</div>
              </div>
            </button>
          ))}
        </div>

        {s.focusStart && <FocusBar />}

        {BUCKETS.map(({ id, title }) => {
          const items = myPledges(s, id)
          if (id !== 'today' && items.length === 0) return null
          const isOpen = openB.has(id)
          const openCount = items.filter(sel.isOpen).length
          return (
            <div key={id}>
              <button className="h2" style={{ width: '100%', cursor: id === 'today' ? 'default' : 'pointer', fontSize: id === 'today' ? 18 : 15 }}
                onClick={() => id !== 'today' && toggle(id)}>
                {id !== 'today' && <ChevronRight size={15} style={{ transition: 'transform .2s', transform: isOpen ? 'rotate(90deg)' : 'none', color: 'var(--text-3)' }} />}
                <span style={{ color: id === 'today' ? 'var(--text)' : 'var(--text-2)' }}>{title}</span>
                {openCount > 0 && <span className="muted faint">{openCount}</span>}
              </button>
              {(id === 'today' || isOpen) && (
                <div className="list">
                  {items.map(p => <Row key={p.id} p={p} bucket={id} />)}
                  {id === 'today' && items.length === 0 && <div className="empty" style={{ paddingLeft: 10 }}>아래에 오늘 할 일을 적어 보세요.</div>}
                </div>
              )}
              {id === 'today' && asks.length > 0 && <>
                <div className="h2" style={{ fontSize: 14 }}><span className="muted">크루가 봐 달래요</span><span className="faint">{asks.length}</span></div>
                <div className="list">
                  {asks.map(r => { const from = sel.member(s, r.fromId)!; return (
                    <div key={r.id} className="item">
                      <Avatar m={from} size={22} ring={false} />
                      <div className="title"><div className="t">{r.title}</div><div className="meta"><span>{from.name}님이 봐 달래요</span></div></div>
                      <button className="btn secondary" title="좋아요" onClick={() => quickAnswer(r.id, true)}>👍</button>
                      <button className="btn secondary" title="한 줄 의견" onClick={() => { const n = prompt('한 줄 의견'); if (n != null) quickAnswer(r.id, false, n) }}>✍️</button>
                    </div>) })}
                </div>
              </>}
            </div>
          )
        })}
      </div>
      <InputBar onAdded={b => setOpenB(x => new Set([...x, b]))} />
    </div>
  )
}

function Row({ p, bucket }: { p: Pledge; bucket: Bucket }) {
  const s = useBoard()
  const done = p.state === 'done'
  const focusing = s.focusPledgeId === p.id && !!s.focusStart
  const tag = tagOf(s, p)
  const review = [...s.reviews].reverse().find(r => r.subjectPledgeId === p.id)
  const dateRef = useRef<HTMLInputElement>(null)
  const pickDate = () => { const el = dateRef.current; if (el) { el.value = p.due ? toISO(p.due) : toISO(Date.now()); try { el.showPicker() } catch { el.focus() } } }
  const menu = (e: React.MouseEvent) => showMenu(e, [
    ...(!done ? [{ label: '날짜 정하기…', icon: <Calendar size={14} />, onClick: pickDate }] : []),
    ...(!done ? BUCKETS.filter(b => b.id !== bucket).map(b => ({ label: `${b.title}로 옮기기`, icon: <ArrowRight size={14} />, onClick: () => moveTo(p.id, b.id) })) : []),
    ...(!done ? [{ sep: true, label: '' }, ...s.members.filter(m => m.id !== s.meId).map(m => ({ label: `${m.name}에게 봐 줘`, icon: <Eye size={14} />, onClick: () => askLook(p.id, m.id) }))] : []),
    { sep: true, label: '' },
    { label: '링크·사진 붙이기', icon: <Paperclip size={14} />, onClick: () => open({ kind: 'complete', id: p.id }) },
    { label: '삭제', icon: <Trash2 size={14} />, danger: true, onClick: () => act.remove(p.id) },
  ])
  return (
    <div className={`item ${done ? 'done' : ''}`} onContextMenu={menu}>
      <button className={`check ${done ? 'done' : ''}`} onClick={() => (done ? reopen(p.id) : quickComplete(p.id))} aria-label={done ? '완료 취소' : '완료'}
        style={{ '--c': 'var(--accent)' } as CSSProperties}>
        {done && <svg width="11" height="11" viewBox="0 0 12 12"><path d="M2.5 6.2 5 8.6l4.6-5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>}
      </button>
      <div className="title">
        <div className="t" style={{ textDecoration: done ? 'line-through' : undefined }}>{p.title}</div>
        <div className="meta">
          {bucket !== 'today' && p.due != null && <span>{dueLabel(p.due)}</span>}
          {bucket === 'today' && p.due != null && isOverdue(p.due) && !done && <span className="over">{dueLabel(p.due)}</span>}
          {tag && <span style={{ color: 'var(--accent)' }}>#{tag}</span>}
          {p.artifact && <span>📎 {p.artifact.value}</span>}
          {review && !review.answeredAt && <span style={{ color: 'var(--purple)' }}>{sel.member(s, review.toId)?.name}에게 봐 줘</span>}
          {review?.verdict && <span>{review.verdict === 'good' ? '👍' : '✍️'} {sel.member(s, review.toId)?.name}{review.summary ? ` · ${review.summary}` : ''}</span>}
        </div>
      </div>
      <input ref={dateRef} type="date" tabIndex={-1} style={{ position: 'absolute', opacity: 0, width: 1, height: 1, pointerEvents: 'none', left: 40 }}
        onChange={e => e.target.value && setDue(p.id, new Date(e.target.value + 'T00:00').getTime())} />
      <div className="acts" style={{ opacity: focusing ? 1 : undefined }}>
        {!done && <button className="icon-btn" title="날짜 정하기" onClick={pickDate}><Calendar size={14} /></button>}
        {!done && bucket !== 'today' && <button className="icon-btn" title="오늘로" onClick={() => moveTo(p.id, 'today')}><ArrowUp size={15} /></button>}
        {!done && bucket === 'today' && <button className="icon-btn" title="내일로" onClick={() => moveTo(p.id, 'tomorrow')}><ArrowRight size={15} /></button>}
        {!done && bucket === 'today' && (focusing
          ? <button className="icon-btn" title="그만하기" style={{ color: 'var(--green)' }} onClick={() => act.endFocus()}><Square size={13} fill="currentColor" /></button>
          : <button className="icon-btn" title="시작" style={{ color: 'var(--accent)' }} onClick={() => act.startFocus(p.id)}><Play size={14} fill="currentColor" /></button>)}
      </div>
    </div>
  )
}

function FocusBar() {
  const s = useBoard()
  const p = s.pledges.find(x => x.id === s.focusPledgeId)
  return (
    <div className="hero" style={{ background: 'color-mix(in srgb, var(--green) 7%, var(--bg-sunken))', marginTop: 20 }}>
      <span className="live-dot" />
      <div className="grow"><div style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--green)' }}>하는 중</div><div style={{ fontWeight: 500 }}>{p?.title ?? '집중'}</div></div>
      <div className="timer" style={{ fontSize: 26 }}>{fmtElapsed(s.focusStart!)}</div>
      {p && sel.isOpen(p) && <button className="btn primary" style={{ background: 'var(--green)' }} onClick={() => quickComplete(p.id)}><CheckIcon size={15} />완료</button>}
      <button className="btn secondary" onClick={() => act.endFocus()}>그만하기</button>
    </div>
  )
}

function InputBar({ onAdded }: { onAdded: (b: Bucket) => void }) {
  const [text, setText] = useState('')
  const [picked, setPicked] = useState<number | undefined>()
  const ref = useRef<HTMLInputElement>(null)
  const dateRef = useRef<HTMLInputElement>(null)
  const p = parseLine(text)
  const submit = () => {
    if (!text.trim()) return
    const parsed = parseLine(text)
    if (addLine(text, picked) > 0) {
      const b = picked != null ? bucketOf({ due: picked } as Pledge) : parsed.daily ? 'today' : bucketOf({ due: parsed.due ?? Date.now() } as Pledge)
      onAdded(b); setText(''); setPicked(undefined)
    }
  }
  return (
    <div style={{ position: 'sticky', bottom: 0, background: 'linear-gradient(transparent, var(--bg) 30%)', paddingTop: 18 }}>
      <div style={{ maxWidth: 860, margin: '0 auto', padding: '0 48px 22px' }}>
        {picked != null && (
          <div className="row" style={{ gap: 6, marginBottom: 8 }}>
            <button className="chip on" style={{ color: 'var(--orange)', background: 'color-mix(in srgb, var(--orange) 12%, transparent)' }} onClick={() => setPicked(undefined)} title="날짜 지우기">
              <Calendar size={12} />{dueLabel(picked)} ✕</button>
            {p.tag && <span className="chip on">#{p.tag}</span>}
          </div>
        )}
        {picked == null && text && (p.due != null || p.daily || p.tag) && (
          <div className="row" style={{ gap: 6, marginBottom: 8, animation: 'fadeIn .15s' }}>
            {p.daily && <span className="chip on" style={{ color: 'var(--purple)', background: 'color-mix(in srgb, var(--purple) 12%, transparent)' }}><Repeat size={12} />매일 · {p.until ? dueLabel(p.until) : '7일'}까지</span>}
            {!p.daily && p.due != null && <span className="chip on" style={{ color: 'var(--orange)', background: 'color-mix(in srgb, var(--orange) 12%, transparent)' }}><Calendar size={12} />{dueLabel(p.due)}</span>}
            {p.tag && <span className="chip on">#{p.tag}</span>}
          </div>
        )}
        <div className="row" style={{ background: 'var(--bg-elev)', boxShadow: 'var(--shadow-pop)', borderRadius: 14, padding: '6px 6px 6px 8px', position: 'relative' }}>
          <button className="icon-btn" title="날짜 고르기" style={{ width: 36, height: 36, color: picked != null ? 'var(--orange)' : undefined }}
            onClick={() => { const el = dateRef.current; if (el) { el.value = toISO(picked ?? p.due ?? Date.now()); try { el.showPicker() } catch { el.focus() } } }}>
            <Calendar size={17} />
          </button>
          <input ref={dateRef} type="date" tabIndex={-1} style={{ position: 'absolute', opacity: 0, width: 1, height: 1, pointerEvents: 'none', left: 20, bottom: 0 }}
            onChange={e => { if (e.target.value) { setPicked(new Date(e.target.value + 'T00:00').getTime()); ref.current?.focus() } }} />
          <input ref={ref} autoFocus value={text} onChange={e => setText(e.target.value)} placeholder="할 일 적기 · ‘금요일까지’ ‘매일’ ‘#태그’"
            style={{ flex: 1, border: 0, background: 'none', height: 40, fontSize: 15 }}
            onKeyDown={e => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) submit(); if (e.key === 'Escape') { setText(''); ref.current?.blur() } }} />
          <button className="btn primary" style={{ width: 40, height: 40, padding: 0, borderRadius: 10 }} disabled={!text.trim()} onClick={submit} aria-label="추가"><ArrowUp size={18} /></button>
        </div>
      </div>
    </div>
  )
}

const toISO = (t: number) => { const d = new Date(t); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}` }

export { colorVar }
