import { useState } from 'react'
import { Flag, Moon, Download, Plus, Users as UsersIcon, MessageSquare, CheckCircle2 } from 'lucide-react'
import { act, sel, useBoard } from '../store'
import { open, go } from '../nav'
import { Avatar, Badge, PledgeMeta, Ring, showMenu } from '../ui'
import { QuickAdd, PledgeItem } from './Today'
import { addDays, dueLabel, isOverdue, relative, sameDay, startOfDay } from '../dates'
import { HEALTH, KIND, RECORD_LABEL, STATE_LABEL, type Goal, type PledgeState, type Track } from '../types'
import { uid } from '../seed'

export default function TrackView({ track: t }: { track: Track }) {
  const s = useBoard()
  const [tab, setTab] = useState<'board' | 'list' | 'goals' | 'timeline' | 'records'>('board')
  const owners = t.ownerIds.map(id => sel.member(s, id)!).filter(Boolean)
  const decider = sel.member(s, t.deciderId)

  return (
    <div className={`page ${tab === 'board' ? 'wide' : ''}`}>
      <div className="track-head">
        <span className="emoji">{t.emoji}</span>
        <div className="grow">
          <h1 className="h1" style={{ marginTop: 0 }}>{t.title}</h1>
          <div className="row sub" style={{ gap: 14, flexWrap: 'wrap' }}>
            <span>{KIND[t.kind].title}</span>
            {t.cycle && <span>{t.cycle.title} · D-{Math.max(0, Math.round((t.cycle.end - startOfDay()) / 86400000))} · {t.cycle.ritual}</span>}
            <span className="row" style={{ gap: 4 }}>{owners.map(m => <Avatar key={m.id} m={m} size={18} ring={false} />)}</span>
            {decider && owners.length > 1 && <span>결정권자 {decider.name}</span>}
            {t.resting && <Badge color="var(--text-2)"><Moon size={11} style={{ verticalAlign: -1 }} /> 쉼 모드</Badge>}
          </div>
        </div>
        <div className="row">
          <button className="btn ghost" onClick={() => act.toggleRest(t.id)}><Moon size={15} />{t.resting ? '쉼 끄기' : '쉼 모드'}</button>
          <button className="btn ghost" onClick={() => {
            const blob = new Blob([act.markdown(t.id)], { type: 'text/markdown' })
            const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = `${t.title}.md`; a.click()
          }}><Download size={15} />내보내기</button>
        </div>
      </div>

      <Dashboard t={t} />

      <div className="tabs">
        {([['board', '보드'], ['list', '목록'], ['goals', '목표'], ['timeline', '타임라인'], ['records', '기록']] as const).map(([k, l]) => (
          <button key={k} className={`tab ${tab === k ? 'on' : ''}`} onClick={() => setTab(k)}>{l}</button>
        ))}
      </div>

      {tab === 'board' && <Kanban t={t} />}
      {tab === 'list' && <>
        <div className="list">{s.pledges.filter(p => p.trackId === t.id && p.state !== 'dropped').map(p => <PledgeItem key={p.id} p={p} showTrack={false} />)}</div>
        <QuickAdd trackId={t.id} />
      </>}
      {tab === 'goals' && <Goals t={t} />}
      {tab === 'timeline' && <TimelineView t={t} />}
      {tab === 'records' && <Records t={t} />}
    </div>
  )
}

function Dashboard({ t }: { t: Track }) {
  const s = useBoard()
  const weekStart = addDays(startOfDay(), -new Date().getDay())
  const ps = s.pledges.filter(p => p.trackId === t.id && !p.isExample)
  const week = ps.filter(p => p.due != null && p.due >= weekStart && p.due < addDays(startOfDay(), 1))
  const kept = week.length ? week.filter(p => p.state === 'done').length / week.length : 0
  const goal = t.goals.length ? t.goals.reduce((n, g) => n + sel.goalProgress(t, g.id), 0) / t.goals.length : 0
  const horizon = addDays(startOfDay(), 8)
  const upcoming = [
    ...ps.filter(p => sel.isOpen(p) && p.due != null && p.due < horizon).map(p => ({ t: p.title, d: p.due!, k: '마감' })),
    ...t.milestones.filter(m => !m.done && m.due < horizon).map(m => ({ t: m.title, d: m.due, k: '마일스톤' })),
    ...s.meetings.filter(m => m.date > Date.now() && m.date < horizon).map(m => ({ t: m.title, d: m.date, k: '회의' })),
  ].sort((a, b) => a.d - b.d).slice(0, 4)

  return (
    <div className="grid2" style={{ gridTemplateColumns: '1fr 1fr 1fr 1.6fr', marginTop: 24 }}>
      <div className="card stat"><Ring value={goal} color="var(--blue)" size={40} /><div><div className="v">{Math.round(goal * 100)}%</div><div className="l">목표 진행</div></div></div>
      <div className="card stat"><Ring value={kept} color="var(--green)" size={40} /><div><div className="v">{week.filter(p => p.state === 'done').length}/{week.length}</div><div className="l">이번 주 이행</div></div></div>
      <div className="card stat"><Ring value={sel.cycleProgress(t)} color="var(--orange)" size={40} /><div><div className="v">{t.cycle ? `D-${Math.max(0, Math.round((t.cycle.end - startOfDay()) / 86400000))}` : '—'}</div><div className="l">사이클</div></div></div>
      <div className="card" style={{ padding: '10px 14px' }}>
        <div className="l faint" style={{ fontSize: 12, fontWeight: 600, marginBottom: 4 }}>앞으로 7일</div>
        {upcoming.length === 0 && <div className="faint" style={{ fontSize: 13 }}>마감 · 회의 없음</div>}
        {upcoming.map((u, i) => (
          <div key={i} className="row" style={{ fontSize: 13, height: 22 }}>
            <span className="grow" style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{u.t}</span>
            <span className="faint" style={{ fontSize: 12 }}>{u.k}</span>
            <span style={{ width: 56, textAlign: 'right', color: isOverdue(u.d) ? 'var(--red)' : 'var(--text-2)' }}>{dueLabel(u.d)}</span>
          </div>
        ))}
      </div>
    </div>
  )
}

/** 사이클 보드: 드래그로 상태 이동. 완료 칸에 놓으면 산출물 시트가 열린다 */
function Kanban({ t }: { t: Track }) {
  const s = useBoard()
  const [drag, setDrag] = useState<string | null>(null)
  const [over, setOver] = useState<PledgeState | null>(null)
  const cols: PledgeState[] = ['todo', 'doing', 'review', 'done']
  const drop = (to: PledgeState) => {
    if (drag) { to === 'done' ? open({ kind: 'complete', id: drag }) : act.move(drag, to) }
    setDrag(null); setOver(null)
  }
  return (
    <>
      <div className="kanban">
        {cols.map(c => {
          const ps = s.pledges.filter(p => p.trackId === t.id && p.state === c)
          return (
            <div key={c} className={`col ${over === c ? 'over' : ''}`}
              onDragOver={e => { e.preventDefault(); setOver(c) }} onDragLeave={() => setOver(o => (o === c ? null : o))} onDrop={() => drop(c)}>
              <div className="col-h">{STATE_LABEL[c]} <span className="n">{ps.length}</span></div>
              {ps.map(p => {
                const owner = sel.member(s, p.ownerId)
                return (
                  <div key={p.id} className={`kcard ${drag === p.id ? 'dragging' : ''}`} draggable
                    onDragStart={e => { setDrag(p.id); e.dataTransfer.effectAllowed = 'move' }} onDragEnd={() => { setDrag(null); setOver(null) }}
                    onDoubleClick={() => sel.isOpen(p) && open({ kind: 'complete', id: p.id })}
                    onContextMenu={e => showMenu(e, [
                      ...cols.filter(x => x !== c).map(x => ({ label: `→ ${STATE_LABEL[x]}`, onClick: () => (x === 'done' ? open({ kind: 'complete', id: p.id }) : act.move(p.id, x)) })),
                      { sep: true, label: '' },
                      { label: '리뷰 요청', onClick: () => open({ kind: 'review', title: p.title, pledgeId: p.id }) },
                      { label: '삭제', danger: true, onClick: () => act.remove(p.id) },
                    ])}>
                    <div className="kt" style={{ color: p.isExample ? 'var(--text-3)' : undefined }}>{p.title}</div>
                    <div className="km">
                      {owner && t.ownerIds.length > 1 && <Avatar m={owner} size={16} ring={false} />}
                      <PledgeMeta p={p} showTrack={false} />
                    </div>
                  </div>
                )
              })}
              {c === 'todo' && <div style={{ padding: '0 4px' }}><QuickAdd trackId={t.id} compact /></div>}
            </div>
          )
        })}
      </div>
      <div className="hint">카드를 끌어서 옮겨요. 완료 칸에 놓으면 산출물을 붙여 확정해요.</div>
    </>
  )
}

function Goals({ t }: { t: Track }) {
  const s = useBoard()
  const [editing, setEditing] = useState<string | null>(null)
  const upd = (g: Goal) => act.updateTrack({ ...t, goals: t.goals.map(x => (x.id === g.id ? g : x)) })
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {t.goals.map(g => {
        const pr = sel.goalProgress(t, g.id)
        return (
          <div key={g.id} className="card goal">
            <div className="row">
              {editing === g.id
                ? <input className="big-input" autoFocus defaultValue={g.title} onBlur={e => { upd({ ...g, title: e.target.value }); setEditing(null) }} onKeyDown={e => e.key === 'Enter' && (e.target as HTMLInputElement).blur()} />
                : <h3 className="grow" style={{ margin: 0, fontSize: 16, fontWeight: 600 }} onDoubleClick={() => setEditing(g.id)}>{g.title}</h3>}
              <div className="seg">
                {(Object.keys(HEALTH) as (keyof typeof HEALTH)[]).map(h => (
                  <button key={h} className={g.health === h ? 'on' : ''} style={g.health === h ? { color: HEALTH[h].color } : undefined} onClick={() => upd({ ...g, health: h })}>{HEALTH[h].label}</button>
                ))}
              </div>
            </div>
            <div className="bar"><i style={{ width: `${pr * 100}%`, background: HEALTH[g.health].color }} /></div>
            <div className="row" style={{ fontSize: 12.5, color: 'var(--text-2)' }}><span className="grow">{g.metric}</span><span className="num">{Math.round(pr * 100)}%</span></div>
            <input className="field" style={{ marginTop: 10, height: 34, background: 'transparent', paddingLeft: 0 }} placeholder="이번 주 한 줄 남기기" defaultValue={g.healthNote}
              onBlur={e => e.target.value !== g.healthNote && upd({ ...g, healthNote: e.target.value })} />
            <div style={{ marginTop: 6 }}>
              {t.milestones.filter(m => m.goalId === g.id).map(m => (
                <button key={m.id} className="ms" onClick={() => act.updateTrack({ ...t, milestones: t.milestones.map(x => (x.id === m.id ? { ...x, done: !x.done } : x)) })}>
                  {m.done ? <CheckCircle2 size={16} color="var(--green)" /> : <Flag size={15} color={isOverdue(m.due) ? 'var(--red)' : 'var(--orange)'} />}
                  <span className="grow" style={{ textDecoration: m.done ? 'line-through' : undefined, color: m.done ? 'var(--text-3)' : undefined }}>{m.title}{m.doneWhen && <span className="faint"> · {m.doneWhen}</span>}</span>
                  <span style={{ fontSize: 12.5, color: isOverdue(m.due) && !m.done ? 'var(--red)' : 'var(--text-3)' }}>{dueLabel(m.due)}</span>
                </button>
              ))}
              <AddMilestone onAdd={(title, due) => act.updateTrack({ ...t, milestones: [...t.milestones, { id: uid(), goalId: g.id, title, doneWhen: '', due, done: false }] })} />
            </div>
          </div>
        )
      })}
      <button className="btn secondary" style={{ alignSelf: 'flex-start' }}
        onClick={() => { const g = { id: uid(), title: '새 목표', metric: '측정 기준', health: 'onTrack' as const, healthNote: '' }; act.updateTrack({ ...t, goals: [...t.goals, g] }); setEditing(g.id) }}>
        <Plus size={15} />목표 추가
      </button>
      {s.tracks.length === 0 && null}
    </div>
  )
}

function AddMilestone({ onAdd }: { onAdd: (title: string, due: number) => void }) {
  const [v, setV] = useState('')
  const [d, setD] = useState(() => new Date(addDays(startOfDay(), 7)).toISOString().slice(0, 10))
  return (
    <div className="add-row" style={{ height: 34, margin: '2px -8px 0', padding: '0 8px', gap: 10 }}>
      <Flag size={14} />
      <input value={v} onChange={e => setV(e.target.value)} placeholder="마일스톤 추가"
        onKeyDown={e => { if (e.key === 'Enter' && v.trim() && !e.nativeEvent.isComposing) { onAdd(v.trim(), new Date(d + 'T00:00').getTime()); setV('') } }} />
      {v && <input type="date" value={d} onChange={e => setD(e.target.value)} style={{ flex: 'none', width: 130, background: 'none', border: 0, color: 'var(--text-2)' }} />}
    </div>
  )
}

function TimelineView({ t }: { t: Track }) {
  const s = useBoard()
  const items = [
    ...t.milestones.map(m => ({ d: m.due, title: m.title, k: '마일스톤', c: m.done ? 'var(--green)' : 'var(--orange)' })),
    ...s.pledges.filter(p => p.trackId === t.id && sel.isOpen(p) && p.due != null && !p.isExample).map(p => ({ d: p.due!, title: p.title, k: '마감', c: 'var(--accent)' })),
    ...s.meetings.map(m => ({ d: m.date, title: m.title, k: '회의', c: 'var(--purple)' })),
  ].sort((a, b) => a.d - b.d)
  const todayIdx = items.findIndex(i => i.d >= startOfDay())
  return (
    <div className="tl">
      {items.map((it, i) => (
        <div key={i}>
          {i === todayIdx && <div className="tl-item today-line"><span className="dot" />오늘</div>}
          <div className="tl-item" style={{ color: it.c }}>
            <span className="dot" />
            <div style={{ color: 'var(--text-3)', fontSize: 12.5 }}>{dueLabel(it.d)} · {it.k}</div>
            <div style={{ color: 'var(--text)', textDecoration: sameDay(it.d, 0) ? undefined : undefined }}>{it.title}</div>
          </div>
        </div>
      ))}
    </div>
  )
}

function Records({ t }: { t: Track }) {
  const s = useBoard()
  const recs = s.records.filter(r => r.trackId === t.id).sort((a, b) => b.createdAt - a.createdAt)
  return (
    <>
      <div className="row" style={{ marginBottom: 12 }}>
        <button className="btn secondary" onClick={() => open({ kind: 'record', recordKind: 'note', trackId: t.id })}><Plus size={15} />기록</button>
        <button className="btn secondary" onClick={() => open({ kind: 'record', recordKind: 'decision', trackId: t.id })}><CheckCircle2 size={15} />결정</button>
        <button className="btn secondary" onClick={() => open({ kind: 'record', recordKind: 'writing', trackId: t.id })}><UsersIcon size={15} />글</button>
      </div>
      <div className="feed">
        {recs.map(r => {
          const a = sel.member(s, r.authorId)
          return (
            <button key={r.id} className="card post" onClick={() => go({ view: 'lounge', recordId: r.id })}>
              <div className="row" style={{ fontSize: 12.5, color: 'var(--text-3)' }}>
                {a && <Avatar m={a} size={18} ring={false} />}<span>{a?.name}</span><span>· {RECORD_LABEL[r.kind]}</span><span className="grow" /><span>{relative(r.createdAt)}</span>
              </div>
              <div style={{ fontWeight: 600, marginTop: 6 }}>{r.title}</div>
              {r.body && <div className="muted" style={{ marginTop: 2, whiteSpace: 'pre-wrap', display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{r.body}</div>}
              {r.comments.length > 0 && <div className="row faint" style={{ marginTop: 8, fontSize: 12.5, gap: 4 }}><MessageSquare size={13} />{r.comments.length}</div>}
            </button>
          )
        })}
        {recs.length === 0 && <div className="empty">회의록 · 결정 · 메모가 여기 쌓여요.</div>}
      </div>
    </>
  )
}
