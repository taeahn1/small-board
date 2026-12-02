import { useState, useRef } from 'react'
import { Sunrise, Play, Moon, Check as CheckIcon, ArrowRight, MoreHorizontal, Calendar, ChevronRight } from 'lucide-react'
import { act, sel, useBoard } from '../store'
import { open, go } from '../nav'
import { Avatar, Check, PledgeMeta, Ring, showMenu, useTick, fmtElapsed, colorVar } from '../ui'
import { addDays, dueLabel, longDate, parseNatural, sameDay, startOfDay } from '../dates'
import { PRESENCE_LABEL, type Pledge } from '../types'

export default function Today() {
  const s = useBoard()
  useTick(1000)
  const today = sel.today(s)
  const live = today.filter(p => p.state !== 'dropped')
  const done = live.filter(p => p.state === 'done').length
  const inbox = sel.inbox(s).filter(r => !r.answeredAt)

  return (
    <div className="page">
      <div className="row" style={{ alignItems: 'flex-end' }}>
        <div className="grow">
          <div className="sub">{greeting()}, {sel.me(s).name}님</div>
          <h1 className="h1">{longDate()}</h1>
        </div>
        <Ring value={live.length ? done / live.length : 0} size={48} stroke={5} color="var(--green)">{done}/{live.length}</Ring>
      </div>

      <WeekStrip />
      <Presence />
      <HeroCard />

      <div className="h2">오늘 약속 <span className="muted faint">{live.length - done}개 남음</span></div>
      <div className="list">
        {today.map(p => <PledgeItem key={p.id} p={p} />)}
      </div>
      <QuickAdd />
      <div className="hint">마우스를 올리면 완료 · 내일로 · 더보기. 오른쪽 클릭으로 리뷰 요청. 단축키 N 새 약속, C 출근/마감.</div>

      {inbox.length > 0 && <>
        <div className="h2">리뷰해 줄 것 <span className="muted faint">{inbox.length}</span></div>
        <div className="list">
          {inbox.slice(0, 3).map(r => {
            const from = sel.member(s, r.fromId)!
            const hrs = (r.due - Date.now()) / 3600_000
            return (
              <button key={r.id} className="item" style={{ width: 'calc(100% + 0px)', textAlign: 'left' }} onClick={() => go({ view: 'board', reviewId: r.id })}>
                <Avatar m={from} size={22} ring={false} />
                <div className="title"><div className="t">{r.title}</div>
                  <div className="meta"><span>{from.name}님 요청</span><span style={{ color: hrs < 24 ? 'var(--red)' : undefined }}>{hrs < 0 ? '마감 지남' : hrs < 24 ? `${Math.floor(hrs)}시간 남음` : `마감 ${dueLabel(r.due)}`}</span></div>
                </div>
                <ChevronRight size={15} className="faint" />
              </button>
            )
          })}
        </div>
      </>}

      <EveningCard />
    </div>
  )
}

const greeting = () => { const h = new Date().getHours(); return h < 6 ? '늦은 밤이에요' : h < 12 ? '좋은 아침이에요' : h < 18 ? '좋은 오후예요' : '수고한 저녁이에요' }

function WeekStrip() {
  const s = useBoard()
  const start = addDays(startOfDay(), -new Date().getDay())
  return (
    <div className="week">
      {Array.from({ length: 7 }, (_, i) => {
        const d = addDays(start, i)
        const dots: string[] = []
        if (s.pledges.some(p => p.ownerId === s.meId && sel.isOpen(p) && p.due != null && sameDay(p.due, d))) dots.push('var(--accent)')
        if (s.tracks.some(t => t.milestones.some(m => !m.done && sameDay(m.due, d)))) dots.push('var(--orange)')
        if (s.meetings.some(m => sameDay(m.date, d))) dots.push('var(--purple)')
        return (
          <div key={i} className={`wd ${sameDay(d, Date.now()) ? 'today' : ''}`}>
            <small>{'일월화수목금토'[i]}</small>
            <span className="d">{new Date(d).getDate()}</span>
            <span className="dots">{dots.map((c, j) => <i key={j} style={{ background: c }} />)}</span>
          </div>
        )
      })}
    </div>
  )
}

function Presence() {
  const s = useBoard()
  return (
    <div className="presence">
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
  )
}

function HeroCard() {
  const s = useBoard()
  if (s.focusStart) {
    const p = s.pledges.find(x => x.id === s.focusPledgeId)
    const together = s.members.filter(m => m.id !== s.meId && m.presence === 'working')
    return (
      <div className="hero" style={{ background: 'color-mix(in srgb, var(--green) 7%, var(--bg-sunken))' }}>
        <div className="grow">
          <div className="row" style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--green)', marginBottom: 8 }}>
            <span className="live-dot" /> 출근 중
            {together.length > 0 && <span className="row faint" style={{ fontWeight: 500, marginLeft: 8, gap: 4 }}>
              {together.map(m => <Avatar key={m.id} m={m} size={18} ring={false} />)} 같이 출근 중
            </span>}
          </div>
          <div className="timer">{fmtElapsed(s.focusStart)}</div>
          <div style={{ marginTop: 8, fontWeight: 500 }}>{p?.title ?? '집중'}</div>
        </div>
        <div className="row">
          {p && sel.isOpen(p) && <button className="btn primary" style={{ background: 'var(--green)' }} onClick={() => open({ kind: 'complete', id: p.id })}><CheckIcon size={15} />완료</button>}
          <button className="btn secondary" onClick={() => { act.endFocus(); if (new Date().getHours() >= 17) open({ kind: 'closeDay' }) }}>세션 종료</button>
        </div>
      </div>
    )
  }
  if (!sel.checkedIn(s)) {
    const n = sel.leftovers(s).length
    return (
      <button className="hero" onClick={() => open({ kind: 'checkIn' })}>
        <span className="ic" style={{ background: 'var(--accent)', color: '#fff' }}><Sunrise size={20} /></span>
        <div className="grow"><h3>출근하기</h3><p>{n ? `어제 남은 약속 ${n}개를 이어서 시작해요` : '오늘 할 일을 10초 안에 정해요'}</p></div>
        <span className="kbd" style={{ marginLeft: 0 }}>C</span>
      </button>
    )
  }
  const next = sel.today(s).find(sel.isOpen)
  return (
    <button className="hero" onClick={() => act.startFocus()}>
      <span className="ic" style={{ background: 'color-mix(in srgb, var(--green) 15%, transparent)', color: 'var(--green)' }}><Play size={18} fill="currentColor" /></span>
      <div className="grow"><h3>집중 세션 시작</h3><p>{next?.title ?? '지금 할 약속'}</p></div>
    </button>
  )
}

function EveningCard() {
  const s = useBoard()
  if (sel.closed(s)) return <div className="hero" style={{ marginTop: 32 }}><span className="ic" style={{ color: 'var(--indigo)' }}><Moon size={20} /></span><div className="grow"><h3>오늘 마감 완료</h3><p>이사회에 공유했어요. 내일 봐요.</p></div></div>
  if (!sel.checkedIn(s)) return null
  return (
    <button className="hero" style={{ marginTop: 32 }} onClick={() => open({ kind: 'closeDay' })}>
      <span className="ic" style={{ background: 'color-mix(in srgb, var(--indigo) 14%, transparent)', color: 'var(--indigo)' }}><Moon size={19} /></span>
      <div className="grow"><h3>오늘 마감하기</h3><p>완료 · 미룸 · 버림으로 정리하고 이사회에 공유해요</p></div>
      <ChevronRight size={16} className="faint" />
    </button>
  )
}

export function PledgeItem({ p, showTrack = true, readOnly = false }: { p: Pledge; showTrack?: boolean; readOnly?: boolean }) {
  const postpone = () => (act.needsReason(p.id) ? open({ kind: 'postpone', id: p.id }) : act.postpone(p.id))
  const menu = (e: React.MouseEvent) => showMenu(e, [
    ...(sel.isOpen(p) ? [
      { label: '완료', icon: <CheckIcon size={14} />, onClick: () => open({ kind: 'complete', id: p.id }) },
      { label: '지금 이거 하기', icon: <Play size={14} />, onClick: () => act.startFocus(p.id) },
      { label: '내일로', icon: <ArrowRight size={14} />, onClick: postpone },
    ] : p.state === 'done' && !p.artifact ? [{ label: '산출물 붙이기', onClick: () => open({ kind: 'complete', id: p.id }) }] : []),
    { label: '리뷰 요청', onClick: () => open({ kind: 'review', title: p.title, pledgeId: p.id }) },
    { label: '복사', onClick: () => navigator.clipboard.writeText(p.title) },
    { sep: true, label: '' },
    { label: '삭제', danger: true, onClick: () => act.remove(p.id) },
  ])
  return (
    <div className={`item ${p.state} ${p.isExample ? 'example' : ''}`} onContextMenu={readOnly ? undefined : menu}>
      <Check p={p} onClick={() => !readOnly && (sel.isOpen(p) || (p.state === 'done' && !p.artifact)) && open({ kind: 'complete', id: p.id })} />
      <div className="title"><div className="t">{p.title}</div><PledgeMeta p={p} showTrack={showTrack} /></div>
      {!readOnly && <div className="acts">
        {sel.isOpen(p) && <button className="icon-btn" title="내일로" onClick={postpone}><ArrowRight size={15} /></button>}
        <button className="icon-btn" title="더보기" onClick={menu}><MoreHorizontal size={15} /></button>
      </div>}
    </div>
  )
}

/** 목록 아래 인라인 입력: 자연어 마감이 바로 칩으로 */
export function QuickAdd({ trackId, compact }: { trackId?: string; compact?: boolean }) {
  const s = useBoard()
  const [text, setText] = useState('')
  const ref = useRef<HTMLInputElement>(null)
  const tid = trackId ?? s.lastTrackId ?? s.tracks.find(t => t.ownerIds.includes(s.meId))?.id
  const track = sel.track(s, tid)
  const parsed = parseNatural(text, track?.cycle?.end)
  const submit = () => {
    const t = text.trim(); if (!t || !tid) return
    act.addPledge(parsed?.rest || t, tid, parsed?.date)
    setText('')
  }
  return (
    <div className="add-row" onClick={() => ref.current?.focus()}>
      <span style={{ width: 20, display: 'grid', placeItems: 'center' }}>+</span>
      <input ref={ref} value={text} onChange={e => setText(e.target.value)} placeholder={compact ? "약속 추가" : "약속 추가 — 예) 금요일까지 랜딩페이지 배포"}
        onKeyDown={e => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) submit(); if (e.key === 'Escape') { setText(''); ref.current?.blur() } }} />
      {parsed && <span className="parsed"><Calendar size={13} />{dueLabel(parsed.date)}</span>}
      {!trackId && track && text && <span className="chip" style={{ '--c': colorVar(sel.me(s).color) } as React.CSSProperties}>{track.emoji} {track.title}</span>}
    </div>
  )
}
