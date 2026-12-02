import { useEffect, useMemo, useRef, useState } from 'react'
import { Calendar, Link2, AlignLeft, Sunrise, Moon, Check as CheckIcon, X, Search, Sun, Users, Coffee, Plus, Play, Lock, Timer } from 'lucide-react'
import { act, demo, getState, sel, useBoard } from './store'
import { deleteAccount, inviteLink, myBoards, session, signOut, type BoardRow } from './supabase'
import { setAdvanced, useAdvanced } from './simple'
import { go, open, useModal, type ModalRoute } from './nav'
import { Avatar, Modal, Ring, colorVar, fmtElapsed, useTick } from './ui'
import { PledgeItem } from './views/Today'
import { addDays, dueLabel, nextWeekday, parseNatural, startOfDay, timeLabel } from './dates'
import { KIND, PRESENCE_LABEL, RECORD_LABEL, type MemberColor, type RecordKind, type TrackKind, type AgendaItem } from './types'
import { uid } from './seed'

export default function Modals() {
  const m = useModal()
  if (!m) return null
  const close = () => open(null)
  switch (m.kind) {
    case 'palette': return <Palette close={close} />
    case 'add': return <AddModal close={close} />
    case 'checkIn': return <CheckInModal close={close} />
    case 'closeDay': return <CloseDayModal close={close} />
    case 'complete': return <CompleteModal id={m.id} close={close} />
    case 'postpone': return <PostponeModal id={m.id} close={close} />
    case 'review': return <ReviewModal m={m} close={close} />
    case 'newTrack': return <NewTrackModal close={close} />
    case 'share': return <ShareModal close={close} />
    case 'record': return <RecordModal kind={m.recordKind} trackId={m.trackId} close={close} />
    case 'settings': return <SettingsModal close={close} />
    case 'member': return <MemberModal id={m.id} close={close} />
    case 'meeting': return <MeetingModal id={m.id} close={close} />
  }
}

type P = { close: () => void }

// ───────── ⌘K 명령 팔레트 ─────────
function Palette({ close }: P) {
  const s = useBoard()
  const [q, setQ] = useState('')
  const [i, setI] = useState(0)
  const items = useMemo(() => {
    const cmds: { g: string; label: string; icon: React.ReactNode; run: () => void; hint?: string }[] = [
      { g: '동작', label: '새 약속', icon: <Plus size={15} />, run: () => open({ kind: 'add' }), hint: 'N' },
      { g: '동작', label: sel.checkedIn(s) ? '오늘 마감하기' : '출근하기', icon: sel.checkedIn(s) ? <Moon size={15} /> : <Sunrise size={15} />, run: () => open(sel.checkedIn(s) ? { kind: 'closeDay' } : { kind: 'checkIn' }), hint: 'C' },
      { g: '동작', label: '집중 세션 시작', icon: <Play size={15} />, run: () => { close(); act.startFocus() } },
      { g: '동작', label: '소식 공유', icon: <Link2 size={15} />, run: () => open({ kind: 'share' }) },
      { g: '동작', label: '새 트랙', icon: <Plus size={15} />, run: () => open({ kind: 'newTrack' }) },
      { g: '동작', label: '결정 기록', icon: <CheckIcon size={15} />, run: () => open({ kind: 'record', recordKind: 'decision' }) },
      { g: '이동', label: '오늘', icon: <Sun size={15} />, run: () => { close(); go({ view: 'today' }) }, hint: '1' },
      { g: '이동', label: '이사회', icon: <Users size={15} />, run: () => { close(); go({ view: 'board' }) }, hint: '3' },
      { g: '이동', label: '라운지', icon: <Coffee size={15} />, run: () => { close(); go({ view: 'lounge' }) }, hint: '4' },
      ...s.tracks.map(t => ({ g: '트랙', label: `${t.emoji} ${t.title}`, icon: null, run: () => { close(); go({ view: 'track', id: t.id }) } })),
      ...s.pledges.filter(p => !p.isExample && sel.isOpen(p)).map(p => ({ g: '약속', label: p.title, icon: <span className="check" style={{ width: 14, height: 14 }} />, run: () => open({ kind: 'complete', id: p.id }), hint: p.due != null ? dueLabel(p.due) : undefined })),
      ...s.records.map(r => ({ g: '기록', label: r.title, icon: <AlignLeft size={15} />, run: () => { close(); go({ view: 'lounge', recordId: r.id }) }, hint: RECORD_LABEL[r.kind] })),
    ]
    const n = q.trim().toLowerCase()
    return (n ? cmds.filter(c => c.label.toLowerCase().includes(n)) : cmds.filter(c => c.g === '동작' || c.g === '이동' || c.g === '트랙')).slice(0, 40)
  }, [q, s, close])
  useEffect(() => setI(0), [q])
  let lastG = ''
  return (
    <Modal onClose={close} className="palette">
      <input autoFocus placeholder="무엇을 할까요? 약속, 트랙, 기록 검색…" value={q} onChange={e => setQ(e.target.value)}
        onKeyDown={e => {
          if (e.key === 'ArrowDown') { e.preventDefault(); setI(x => Math.min(items.length - 1, x + 1)) }
          if (e.key === 'ArrowUp') { e.preventDefault(); setI(x => Math.max(0, x - 1)) }
          if (e.key === 'Enter' && !e.nativeEvent.isComposing) items[i]?.run()
        }} />
      <div className="res">
        {items.map((c, k) => {
          const head = c.g !== lastG ? (lastG = c.g) : null
          return (
            <div key={k}>
              {head && <div className="grp">{head}</div>}
              <button className={`opt ${k === i ? 'on' : ''}`} onMouseMove={() => setI(k)} onClick={c.run} ref={el => { if (k === i) el?.scrollIntoView({ block: 'nearest' }) }}>
                <span style={{ width: 18, display: 'grid', placeItems: 'center', color: 'var(--text-2)' }}>{c.icon}</span>
                <span className="grow" style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{c.label}</span>
                {c.hint && <span className="faint" style={{ fontSize: 12 }}>{c.hint}</span>}
              </button>
            </div>
          )
        })}
        {items.length === 0 && <div className="empty" style={{ padding: 14 }}><Search size={14} /> 결과가 없어요</div>}
      </div>
    </Modal>
  )
}

// ───────── 새 약속 ─────────
function AddModal({ close }: P) {
  const s = useBoard()
  const [text, setText] = useState('')
  const [trackId, setTrackId] = useState(s.lastTrackId ?? s.tracks.find(t => t.ownerIds.includes(s.meId))?.id ?? s.tracks[0]?.id)
  const [due, setDue] = useState<number | undefined>(startOfDay())
  const [owner, setOwner] = useState(s.meId)
  const [added, setAdded] = useState<string[]>([])
  const track = sel.track(s, trackId)
  const parsed = parseNatural(text, track?.cycle?.end)
  const add = () => {
    const t = text.trim(); if (!t || !trackId) return
    act.addPledge(parsed?.rest || t, trackId, parsed?.date ?? due, owner)
    setAdded(a => [...a, parsed?.rest || t]); setText('')
  }
  return (
    <Modal onClose={close}>
      <div className="modal-b" style={{ paddingTop: 18 }}>
        <input className="big-input" autoFocus placeholder="약속 한 줄 — 예) 금요일까지 랜딩페이지 배포" value={text} onChange={e => setText(e.target.value)}
          onKeyDown={e => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) add() }} />
        {added.map(a => <div key={a} className="row" style={{ color: 'var(--green)', fontSize: 13.5, marginTop: 6, animation: 'rowIn .2s' }}><CheckIcon size={14} />{a}</div>)}
        <div className="row" style={{ marginTop: 14, flexWrap: 'wrap', gap: 6 }}>
          <select className="chip on" value={trackId} onChange={e => setTrackId(e.target.value)} style={{ border: 0, appearance: 'none', paddingRight: 10 }}>
            {s.tracks.map(t => <option key={t.id} value={t.id}>{t.emoji} {t.title}</option>)}
          </select>
          {parsed
            ? <span className="chip on"><Calendar size={13} />{parsed.phrase} → {dueLabel(parsed.date)}</span>
            : <>
              {[['오늘', startOfDay()], ['내일', addDays(startOfDay(), 1)], ['금요일', nextWeekday(5)], ...(track?.cycle ? [['이번 사이클', track.cycle.end]] : []), ['마감 없음', undefined]].map(([l, d]) => (
                <button key={l as string} className={`chip ${due === d ? 'on' : ''}`} onClick={() => setDue(d as number | undefined)}>{l as string}</button>
              ))}
            </>}
          {track && track.ownerIds.length > 1 && track.ownerIds.map(id => {
            const m = sel.member(s, id)!
            return <button key={id} className={`chip ${owner === id ? 'on' : ''}`} onClick={() => setOwner(id)}><span style={{ width: 8, height: 8, borderRadius: 4, background: colorVar(m.color) }} />{m.name}</button>
          })}
        </div>
      </div>
      <div className="modal-f">
        <span className="hint grow" style={{ margin: 0 }}>Enter로 계속 추가 · Esc로 닫기</span>
        <button className="btn ghost" onClick={close}>{added.length ? '완료' : '취소'}</button>
        <button className="btn primary" disabled={!text.trim()} onClick={add}>추가</button>
      </div>
    </Modal>
  )
}

// ───────── 완료: 산출물 ─────────
function CompleteModal({ id, close }: { id: string } & P) {
  const s = useBoard()
  const p = s.pledges.find(x => x.id === id)
  const [link, setLink] = useState('')
  const [note, setNote] = useState('')
  const [clip, setClip] = useState<string | null>(null)
  const fileRef = useRef<HTMLInputElement>(null)
  useEffect(() => { navigator.clipboard?.readText?.().then(t => /^https?:\/\//.test(t.trim()) && setClip(t.trim())).catch(() => {}) }, [])
  if (!p) return null
  const finish = (kind: 'link' | 'note' | 'file' | 'photo', value: string) => { p.state === 'done' ? act.update(p.id, { artifact: { kind, value } }) : act.complete(p.id, { kind, value }); close() }
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>{p.title}</h3><div className="sub">산출물 하나를 붙이면 완료가 확정돼요</div></div>
      <div className="modal-b">
        {clip && <button className="option" style={{ background: 'var(--accent-soft)', marginBottom: 10 }} onClick={() => finish('link', clip)}>
          <Link2 size={16} color="var(--accent)" /><span className="grow"><div style={{ fontSize: 12, color: 'var(--accent)', fontWeight: 600 }}>방금 복사한 링크</div><div style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{clip}</div></span>
        </button>}
        <div className="label" style={{ marginTop: 4 }}>링크</div>
        <input className="field" autoFocus={!clip} placeholder="https://" value={link} onChange={e => setLink(e.target.value)} onKeyDown={e => e.key === 'Enter' && link && finish('link', link)} />
        <div className="label">한 줄 메모</div>
        <input className="field" placeholder="예) 38/40 맞음" value={note} onChange={e => setNote(e.target.value)} onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && note && finish('note', note)} />
        <div className="row" style={{ marginTop: 12 }}>
          <button className="btn secondary" onClick={() => fileRef.current?.click()}>파일 · 사진 첨부</button>
          <input ref={fileRef} type="file" hidden onChange={e => { const f = e.target.files?.[0]; if (f) finish(f.type.startsWith('image') ? 'photo' : 'file', f.name) }} />
        </div>
      </div>
      <div className="modal-f">
        {p.state !== 'done' && <button className="btn ghost" style={{ marginRight: 'auto' }} onClick={() => { act.complete(p.id); close() }}>산출물은 나중에</button>}
        <button className="btn ghost" onClick={close}>취소</button>
        <button className="btn primary" style={{ background: 'var(--green)' }} disabled={!link && !note} onClick={() => (link ? finish('link', link) : finish('note', note))}><CheckIcon size={15} />완료</button>
      </div>
    </Modal>
  )
}

function PostponeModal({ id, close }: { id: string } & P) {
  const [r, setR] = useState('')
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>세 번째 미루기예요</h3><div className="sub">한 줄 이유를 남기면 이사회가 도와줄 수 있어요.</div></div>
      <div className="modal-b"><input className="field" autoFocus value={r} onChange={e => setR(e.target.value)} placeholder="이유" onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && (act.postpone(id, r), close())} /></div>
      <div className="modal-f"><button className="btn ghost" onClick={close}>취소</button><button className="btn primary" onClick={() => { act.postpone(id, r); close() }}>내일로</button></div>
    </Modal>
  )
}

// ───────── 출근 ─────────
function CheckInModal({ close }: P) {
  const s = useBoard()
  const left = [...sel.leftovers(s), ...sel.today(s).filter(p => sel.isOpen(p) && !sel.leftovers(s).includes(p))]
  const [keep, setKeep] = useState(() => new Set(sel.leftovers(s).map(p => p.id)))
  const [line, setLine] = useState('')
  const [news, setNews] = useState<{ title: string; trackId: string; due?: number }[]>([])
  const trackId = s.lastTrackId ?? s.tracks.find(t => t.ownerIds.includes(s.meId))?.id ?? ''
  const addLine = () => {
    const t = line.trim(); if (!t) return news
    const p = parseNatural(t, sel.track(s, trackId)?.cycle?.end)
    const n = [...news, { title: p?.rest || t, trackId, due: p?.date }]
    setNews(n); setLine(''); return n
  }
  const go = (focus: boolean) => { const n = addLine(); act.checkIn([...keep], n); if (focus) act.startFocus(); close() }
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>좋은 아침이에요</h3><div className="sub">어제 못 끝낸 약속은 미리 골라 뒀어요</div></div>
      <div className="modal-b">
        {left.length > 0 && <>
          <div className="label" style={{ marginTop: 4 }}>이어서 할 것</div>
          <div className="row" style={{ flexWrap: 'wrap', gap: 6 }}>
            {left.map(p => (
              <button key={p.id} className={`chip ${keep.has(p.id) ? 'on' : ''}`} onClick={() => setKeep(k => { const n = new Set(k); n.has(p.id) ? n.delete(p.id) : n.add(p.id); return n })}>
                {keep.has(p.id) ? <CheckIcon size={12} /> : <Plus size={12} />}{p.title}
              </button>
            ))}
          </div>
        </>}
        <div className="label">새 약속</div>
        {news.map((n, i) => <div key={i} className="row" style={{ fontSize: 13.5, height: 26, color: 'var(--accent)' }}><Plus size={13} />{n.title}{n.due != null && <span className="faint">· {dueLabel(n.due)}</span>}</div>)}
        <input className="field" autoFocus placeholder="한 줄 입력 후 Enter" value={line} onChange={e => setLine(e.target.value)} onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && addLine()} />
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={() => go(false)}>체크인만</button>
        <button className="btn primary" onClick={() => go(true)}><Sunrise size={15} />출근하고 집중 시작</button>
      </div>
    </Modal>
  )
}

// ───────── 퇴근 ─────────
function CloseDayModal({ close }: P) {
  const s = useBoard()
  const today = sel.today(s)
  const done = today.filter(p => p.state === 'done')
  const openList = today.filter(sel.isOpen)
  const [drops, setDrops] = useState<Record<string, string>>({})
  const [asking, setAsking] = useState<string | null>(null)
  const [ok, setOk] = useState(false)
  return (
    <Modal onClose={close}>
      <div className="modal-h row" style={{ gap: 14 }}>
        <Ring value={today.length ? done.length / Math.max(1, today.filter(p => p.state !== 'dropped').length) : 0} size={46} stroke={5} color="var(--green)">{done.length}</Ring>
        <div><h3>오늘 {done.length}개 완료</h3><div className="sub">{openList.length ? `남은 ${openList.length}개는 내일로 넘어가요. 버릴 건 이유와 함께.` : '남은 약속이 없어요'}</div></div>
      </div>
      <div className="modal-b">
        {done.length > 0 && <><div className="label" style={{ marginTop: 0 }}>완료</div><div className="list" style={{ margin: 0 }}>{done.map(p => <PledgeItem key={p.id} p={p} readOnly />)}</div></>}
        {openList.length > 0 && <><div className="label">미룸 · 버림</div>
          {openList.map(p => (
            <div key={p.id} className="row" style={{ minHeight: 40, borderBottom: '1px solid var(--line)' }}>
              <span className="grow" style={{ textDecoration: drops[p.id] ? 'line-through' : undefined, color: drops[p.id] ? 'var(--text-3)' : undefined }}>{p.title}</span>
              {drops[p.id] != null ? <span className="faint" style={{ fontSize: 12.5 }}>버림 · {drops[p.id] || '이유 없음'}</span>
                : asking === p.id ? <input className="field" autoFocus style={{ width: 200, height: 30 }} placeholder="한 줄 이유 — Enter"
                  onKeyDown={e => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { setDrops(d => ({ ...d, [p.id]: (e.target as HTMLInputElement).value })); setAsking(null) } if (e.key === 'Escape') { e.stopPropagation(); setAsking(null) } }} />
                : <>
                  <span className="faint" style={{ fontSize: 12.5 }}>내일로</span>
                  <button className="icon-btn" title="완료" onClick={() => open({ kind: 'complete', id: p.id })}><CheckIcon size={15} /></button>
                  <button className="icon-btn" title="버리기" onClick={() => setAsking(p.id)}><X size={15} /></button>
                </>}
            </div>
          ))}</>}
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={close}>닫기</button>
        <button className="btn primary" style={{ background: ok ? 'var(--green)' : 'var(--indigo)', transition: 'background .25s' }}
          onClick={() => { act.closeDay(drops); setOk(true); setTimeout(close, 900) }}>
          {ok ? <><CheckIcon size={15} />이사회에 공유했어요</> : <><Moon size={15} />마감하고 이사회에 공유</>}
        </button>
      </div>
    </Modal>
  )
}

// ───────── 리뷰 요청 ─────────
function ReviewModal({ m, close }: { m: Extract<ModalRoute, { kind: 'review' }> } & P) {
  const s = useBoard()
  const [to, setTo] = useState<string | null>(null)
  const [due, setDue] = useState(addDays(startOfDay(), 2) + 18 * 3600_000)
  const [qs, setQs] = useState(['', '', ''])
  const presets: [string, number][] = [['오늘', startOfDay() + 21 * 3600_000], ['내일', addDays(startOfDay(), 1) + 18 * 3600_000], ['이틀 뒤', addDays(startOfDay(), 2) + 18 * 3600_000], ['금요일', nextWeekday(5, startOfDay(), false) + 18 * 3600_000]]
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>리뷰 요청</h3><div className="sub">{m.title}</div></div>
      <div className="modal-b">
        <div className="label" style={{ marginTop: 4 }}>누구에게</div>
        <div className="row" style={{ gap: 6, flexWrap: 'wrap' }}>
          {s.members.filter(x => x.id !== s.meId).map(x => (
            <button key={x.id} className={`option ${to === x.id ? 'on' : ''}`} style={{ width: 'auto', boxShadow: to === x.id ? `inset 0 0 0 1.5px ${colorVar(x.color)}` : 'inset 0 0 0 1px var(--line)' }} onClick={() => setTo(x.id)}>
              <Avatar m={x} size={22} ring={false} />{x.name}
            </button>
          ))}
        </div>
        <div className="label">마감</div>
        <div className="row" style={{ gap: 6 }}>{presets.map(([l, d]) => <button key={l} className={`chip ${due === d ? 'on' : ''}`} onClick={() => setDue(d)}>{l}</button>)}</div>
        <div className="label">보고 싶은 점 (최대 3개)</div>
        {qs.map((q, i) => <input key={i} className="field" style={{ marginBottom: 6 }} placeholder={i === 0 ? '예) 첫 문장이 바로 이해되는지' : '선택'} value={q} onChange={e => setQs(a => a.map((x, j) => (j === i ? e.target.value : x)))} />)}
        <div className="hint">마감 하루 전에 한 번만 알림이 가요.</div>
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={close}>취소</button>
        <button className="btn primary" disabled={!to} onClick={() => { act.requestReview(m.title, to!, due, qs, m.pledgeId, m.recordId); close() }}>보내기</button>
      </div>
    </Modal>
  )
}

// ───────── 새 트랙 ─────────
function NewTrackModal({ close }: P) {
  const s = useBoard()
  const [kind, setKind] = useState<TrackKind | null>(null)
  const [title, setTitle] = useState('')
  const [emoji, setEmoji] = useState('')
  const [members, setMembers] = useState<string[]>([s.meId])
  const [decider, setDecider] = useState(s.meId)
  if (!kind) return (
    <Modal onClose={close} wide>
      <div className="modal-h"><h3>새 트랙</h3><div className="sub">템플릿은 블록 조합을 미리 채워둔 것일 뿐, 언제든 바꿀 수 있어요.</div></div>
      <div className="modal-b">
        <div className="grid3">
          {(Object.keys(KIND) as TrackKind[]).map(k => (
            <button key={k} className="card" style={{ padding: 16, textAlign: 'left', transition: 'box-shadow .15s, transform .15s' }}
              onMouseEnter={e => (e.currentTarget.style.boxShadow = '0 0 0 1.5px var(--accent)')} onMouseLeave={e => (e.currentTarget.style.boxShadow = '')}
              onClick={() => { setKind(k); setEmoji(KIND[k].emoji); if (k === 'shared' || k === 'discussion') setMembers(s.members.map(m => m.id)) }}>
              <div style={{ fontSize: 24 }}>{KIND[k].emoji}</div>
              <div style={{ fontWeight: 600, marginTop: 8 }}>{KIND[k].title}</div>
              <div className="faint" style={{ fontSize: 12.5, marginTop: 2 }}>{KIND[k].blurb}</div>
            </button>
          ))}
        </div>
      </div>
    </Modal>
  )
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>{KIND[kind].title}</h3><div className="sub">{KIND[kind].days ? `${KIND[kind].days}일 사이클 · ${KIND[kind].ritual}` : '사이클 없음'}</div></div>
      <div className="modal-b">
        <div className="row">
          <input className="field" style={{ width: 52, textAlign: 'center', fontSize: 20 }} value={emoji} onChange={e => setEmoji(e.target.value)} />
          <input className="field" autoFocus placeholder="트랙 이름" value={title} onChange={e => setTitle(e.target.value)} />
        </div>
        {s.members.length > 1 && <>
          <div className="label">멤버 · 결정권자</div>
          {s.members.map(m => (
            <div key={m.id} className="option" style={{ cursor: 'default' }}>
              <input type="checkbox" checked={members.includes(m.id)} onChange={e => setMembers(x => (e.target.checked ? [...x, m.id] : x.filter(y => y !== m.id)))} />
              <Avatar m={m} size={22} ring={false} /><span className="grow">{m.name}</span>
              <label className="faint" style={{ fontSize: 12.5 }}><input type="radio" checked={decider === m.id} onChange={() => setDecider(m.id)} /> 결정권자</label>
            </div>
          ))}
        </>}
      </div>
      <div className="modal-f">
        <button className="btn ghost" style={{ marginRight: 'auto' }} onClick={() => setKind(null)}>← 템플릿</button>
        <button className="btn primary" onClick={() => { const t = act.addTrack(title || KIND[kind].title, emoji || KIND[kind].emoji, kind, members, decider); close(); go({ view: 'track', id: t.id }) }}>트랙 만들기</button>
      </div>
    </Modal>
  )
}

// ───────── 소식 공유 ─────────
function ShareModal({ close }: P) {
  const s = useBoard()
  const [url, setUrl] = useState('')
  const [title, setTitle] = useState('')
  const [why, setWhy] = useState('')
  const [trackId, setTrackId] = useState('')
  useEffect(() => { navigator.clipboard?.readText?.().then(t => /^https?:\/\//.test(t.trim()) && setUrl(t.trim())).catch(() => {}) }, [])
  const t = (() => { try { const v = new URL(url).searchParams.get('t'); return v ? parseInt(v) : undefined } catch { return undefined } })()
  let host = ''; try { host = new URL(url).host.replace('www.', '') } catch { /* */ }
  return (
    <Modal onClose={close}>
      <div className="modal-h"><h3>소식 공유</h3></div>
      <div className="modal-b">
        <input className="field" autoFocus placeholder="링크 붙여넣기" value={url} onChange={e => setUrl(e.target.value)} />
        {host && <input className="field" style={{ marginTop: 8 }} placeholder={`제목 (${host})`} value={title} onChange={e => setTitle(e.target.value)} />}
        {t != null && <div className="hint" style={{ color: 'var(--red)' }}>▶ {Math.floor(t / 60)}:{String(t % 60).padStart(2, '0')} 타임스탬프로 저장돼요</div>}
        <div className="label">왜 공유하나요? (필수)</div>
        <textarea className="field" rows={2} placeholder="한 줄이면 충분해요. 이유가 있어야 대화가 시작돼요." value={why} onChange={e => setWhy(e.target.value)} />
        <div className="label">어디에</div>
        <select className="field" value={trackId} onChange={e => setTrackId(e.target.value)}>
          <option value="">라운지</option>
          {s.tracks.map(x => <option key={x.id} value={x.id}>{x.emoji} {x.title}</option>)}
        </select>
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={close}>취소</button>
        <button className="btn primary" disabled={!url || !why.trim()} onClick={() => { act.addRecord({ kind: 'link', title: title || host || url, body: '', url, why, timestamp: t, trackId: trackId || undefined }); close() }}>공유</button>
      </div>
    </Modal>
  )
}

// ───────── 기록 (메모 · 결정 · 글 · 토론 메모) ─────────
function RecordModal({ kind, trackId, close }: { kind: RecordKind; trackId?: string } & P) {
  const s = useBoard()
  const [title, setTitle] = useState('')
  const [body, setBody] = useState('')
  const [tid, setTid] = useState(trackId ?? '')
  const disc = kind === 'discussionNote'
  return (
    <Modal onClose={close} wide={kind === 'writing'}>
      <div className="modal-h"><h3>{RECORD_LABEL[kind]}</h3></div>
      <div className="modal-b">
        <input className="big-input" autoFocus placeholder={kind === 'decision' ? '무엇을 결정했나' : '제목'} value={title} onChange={e => setTitle(e.target.value)} />
        <textarea className="field" rows={kind === 'writing' ? 12 : 4} style={{ marginTop: 10 }} placeholder={kind === 'decision' ? '왜, 누가 — 나중에 다시 논쟁하지 않게' : '내용'} value={body} onChange={e => setBody(e.target.value)} />
        <div className="row" style={{ marginTop: 10 }}>
          <select className="field" style={{ width: 'auto' }} value={tid} onChange={e => setTid(e.target.value)}>
            <option value="">트랙 없음</option>
            {s.tracks.map(x => <option key={x.id} value={x.id}>{x.emoji} {x.title}</option>)}
          </select>
          {disc && <span className="row faint" style={{ fontSize: 12.5 }}><Lock size={13} />토론일 전까지 다른 멤버에게 보이지 않아요</span>}
        </div>
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={close}>취소</button>
        <button className="btn primary" disabled={!title.trim()} onClick={() => {
          act.addRecord({ kind, title, body, trackId: tid || undefined, revealAt: disc ? sel.track(s, tid)?.discussionDate : undefined }); close()
        }}>저장</button>
      </div>
    </Modal>
  )
}

// ───────── 설정 ─────────
function SettingsModal({ close }: P) {
  const s = useBoard()
  const me = sel.me(s)
  const [name, setName] = useState(me.name)
  const [board, setBoard] = useState(s.boardName)
  const colors: MemberColor[] = ['blue', 'green', 'orange', 'pink', 'purple', 'teal', 'indigo', 'red']
  return (
    <Modal onClose={() => { act.setProfile(name, me.color); act.setBoardName(board); close() }}>
      <div className="modal-h"><h3>설정</h3></div>
      <div className="modal-b">
        <div className="label" style={{ marginTop: 4 }}>이름</div>
        <input className="field" value={name} onChange={e => setName(e.target.value)} />
        <div className="label">내 색</div>
        <div className="row" style={{ gap: 8 }}>{colors.map(c => <button key={c} onClick={() => act.setProfile(name, c)} style={{ width: 26, height: 26, borderRadius: 13, background: `var(--${c})`, boxShadow: me.color === c ? `0 0 0 2px var(--bg-elev), 0 0 0 4px var(--${c})` : 'none' }} />)}</div>
        <div className="label">이사회 이름</div>
        <input className="field" value={board} onChange={e => setBoard(e.target.value)} />
        {!demo && <Account />}
        <AdvancedToggle />
        <div className="label">데이터는 우리 것</div>
        <button className="btn secondary" onClick={() => {
          const md = getState().tracks.map(t => act.markdown(t.id)).join('\n\n---\n\n')
          const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([md], { type: 'text/markdown' })); a.download = 'Crew.md'; a.click()
        }}>전체 마크다운 내보내기</button>
        <div className="label">단축키</div>
        <div className="muted" style={{ fontSize: 13, lineHeight: 2 }}>⌘K 명령 · N 새 약속 · C 출근/마감 · 1–4 이동 · ⌘Z 되돌리기 · 오른쪽 클릭 메뉴</div>
      </div>
      <div className="modal-f"><button className="btn primary" onClick={() => { act.setProfile(name, me.color); act.setBoardName(board); close() }}>완료</button></div>
    </Modal>
  )
}

function Account() {
  const [board, setBoard] = useState<BoardRow | null>(null)
  const [copied, setCopied] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)
  useEffect(() => { const id = localStorage.getItem('small-board/boardId'); myBoards().then(bs => setBoard(bs.find(b => b.id === id) ?? null)) }, [])
  return <>
    <div className="label">멤버 초대</div>
    {board ? <div className="row">
      <input className="field" readOnly value={inviteLink(board.invite_code)} onFocus={e => e.target.select()} />
      <button className="btn secondary" onClick={() => { navigator.clipboard.writeText(inviteLink(board.invite_code)); setCopied(true) }}>{copied ? '복사됨' : '링크 복사'}</button>
    </div> : <div className="faint">불러오는 중…</div>}
    {board && <div className="hint">초대 코드 <b className="num">{board.invite_code}</b> — 링크를 열거나 앱·웹에서 코드를 입력하면 합류해요.</div>}
    <div className="label">계정</div>
    <div className="row" style={{ flexWrap: 'wrap' }}>
      <span className="muted grow">{session?.user.email}</span>
      <button className="btn secondary" onClick={() => { localStorage.removeItem('small-board/boardId'); location.reload() }}>이사회 바꾸기</button>
      <button className="btn secondary" onClick={() => signOut()}>로그아웃</button>
    </div>
    <div className="row" style={{ marginTop: 8 }}>
      {!confirmDel ? <button className="btn ghost" style={{ color: 'var(--red)', paddingLeft: 0 }} onClick={() => setConfirmDel(true)}>계정 삭제…</button>
        : <><span style={{ color: 'var(--red)', fontSize: 13 }} className="grow">계정과 프로필이 영구 삭제되고 모든 이사회에서 나가요. 되돌릴 수 없어요.</span>
          <button className="btn ghost" onClick={() => setConfirmDel(false)}>취소</button>
          <button className="btn primary" style={{ background: 'var(--red)' }} onClick={() => deleteAccount()}>영구 삭제</button></>}
    </div>
  </>
}

function AdvancedToggle() {
  const adv = useAdvanced()
  return <>
    <div className="label">고급 기능</div>
    <label className="row" style={{ gap: 10, cursor: 'pointer' }}>
      <input type="checkbox" checked={adv} onChange={e => setAdvanced(e.target.checked)} />
      <span>트랙 · 목표 · 정기 이사회 · 라운지 켜기 <span className="faint">(처음엔 꺼 두는 걸 추천해요)</span></span>
    </label>
  </>
}

// ───────── 멤버 ─────────
function MemberModal({ id, close }: { id: string } & P) {
  const s = useBoard()
  useTick(1000)
  const m = sel.member(s, id)
  if (!m) return null
  const ps = sel.today(s, m.id)
  return (
    <Modal onClose={close}>
      <div className="modal-h row" style={{ gap: 14 }}>
        <Avatar m={m} size={48} />
        <div className="grow"><h3>{m.name}</h3><div className="sub" style={{ color: m.presence === 'working' ? 'var(--green)' : undefined }}>
          {m.presence === 'working' ? `출근 중 · ${m.nowDoing ?? ''}${m.presenceSince ? ` · ${fmtElapsed(m.presenceSince)}` : ''}` : PRESENCE_LABEL[m.presence]}</div></div>
      </div>
      <div className="modal-b">
        <div className="label" style={{ marginTop: 4 }}>오늘 약속</div>
        <div className="list" style={{ margin: 0 }}>{ps.map(p => <PledgeItem key={p.id} p={p} readOnly={m.id !== s.meId} />)}</div>
        {ps.length === 0 && <div className="empty">아직 정한 약속이 없어요</div>}
        <div className="grid2" style={{ marginTop: 14 }}>
          <div className="card stat"><div><div className="v">{Math.round(sel.keepRate(s, m.id) * 100)}%</div><div className="l">약속 이행률</div></div></div>
          <div className="card stat"><div><div className="v">{sel.reviewHours(s, m.id) == null ? '—' : `${Math.round(sel.reviewHours(s, m.id)!)}h`}</div><div className="l">리뷰 응답 평균</div></div></div>
        </div>
      </div>
      {m.id !== s.meId && <div className="modal-f">
        <span className="hint grow" style={{ margin: 0 }}>{act.canNudge(m.id) ? '하루에 한 번만 보낼 수 있어요' : '오늘은 이미 보냈어요'}</span>
        <button className="btn secondary" disabled={!act.canNudge(m.id)} onClick={() => { act.nudge(m.id, false); close() }}>콕 찌르기 👉</button>
        <button className="btn primary" disabled={!act.canNudge(m.id)} onClick={() => { act.nudge(m.id, true); close() }}>응원하기 👏</button>
      </div>}
    </Modal>
  )
}

// ───────── 이사회 회의: 안건 · 회의 모드(한 사람씩 + 타이머) · 결정 · 다음 약속 ─────────
function MeetingModal({ id, close }: { id: string } & P) {
  const s = useBoard()
  useTick(1000)
  const base = s.meetings.find(m => m.id === id)!
  const [agenda, setAgenda] = useState<AgendaItem[]>(() => [...act.autoAgenda(), ...base.agenda])
  const [mode, setMode] = useState<'agenda' | 'live'>('agenda')
  const [who, setWho] = useState(0)
  const [turnAt, setTurnAt] = useState(Date.now())
  const [newItem, setNewItem] = useState('')
  const [decisions, setDecisions] = useState<string[]>([''])
  const [actions, setActions] = useState<{ title: string; ownerId: string }[]>([])
  const [actText, setActText] = useState('')
  const [actOwner, setActOwner] = useState(s.meId)
  const people = base.attendeeIds.map(i => sel.member(s, i)!).filter(Boolean)
  const p = people[who]
  return (
    <Modal onClose={close} wide>
      <div className="modal-h row">
        <div className="grow"><h3>{base.title}</h3><div className="sub">{dueLabel(base.date)} {timeLabel(base.date)} · {base.place}</div></div>
        <div className="seg"><button className={mode === 'agenda' ? 'on' : ''} onClick={() => setMode('agenda')}>안건 · 기록</button><button className={mode === 'live' ? 'on' : ''} onClick={() => { setMode('live'); setTurnAt(Date.now()) }}>회의 모드</button></div>
      </div>
      <div className="modal-b">
        {mode === 'live' && p ? (
          <div>
            <div className="row" style={{ gap: 6, marginBottom: 16 }}>
              {people.map((x, i) => <button key={x.id} className={`chip ${i === who ? 'on' : ''}`} onClick={() => { setWho(i); setTurnAt(Date.now()) }}>{x.name}</button>)}
              <span className="grow" /><span className="row num" style={{ fontWeight: 600 }}><Timer size={15} />{fmtElapsed(turnAt)}</span>
            </div>
            <div className="row" style={{ gap: 12 }}><Avatar m={p} size={44} ring={false} /><div><div style={{ fontSize: 20, fontWeight: 700 }}>{p.name}</div><div className="faint">이행 {Math.round(sel.keepRate(s, p.id) * 100)}%</div></div></div>
            <div className="grid2" style={{ marginTop: 16 }}>
              <div><div className="label" style={{ marginTop: 0 }}>완료 · 산출물</div>{s.pledges.filter(x => x.ownerId === p.id && x.state === 'done').slice(0, 6).map(x => <PledgeItem key={x.id} p={x} readOnly />)}</div>
              <div><div className="label" style={{ marginTop: 0 }}>미완료</div>{s.pledges.filter(x => x.ownerId === p.id && sel.isOpen(x) && !x.isExample).slice(0, 6).map(x => <PledgeItem key={x.id} p={x} readOnly />)}</div>
            </div>
            <div className="row" style={{ justifyContent: 'flex-end', marginTop: 12 }}>
              <button className="btn secondary" disabled={who >= people.length - 1} onClick={() => { setWho(w => w + 1); setTurnAt(Date.now()) }}>다음 사람 →</button>
            </div>
          </div>
        ) : <>
          <div className="label" style={{ marginTop: 4 }}>안건 — 자동 생성 + 같이 채우기</div>
          {agenda.map(a => { const o = sel.member(s, a.ownerId); return (
            <div key={a.id} className="row" style={{ minHeight: 32, fontSize: 13.5 }}>
              {o && <span style={{ width: 8, height: 8, borderRadius: 4, background: colorVar(o.color), flex: 'none' }} />}
              <span className="grow">{a.title}</span>{a.carried && <span className="faint" style={{ fontSize: 12 }}>지난 회의에서 넘어옴</span>}
            </div>) })}
          <input className="field" placeholder="안건 추가 — Enter" value={newItem} onChange={e => setNewItem(e.target.value)}
            onKeyDown={e => { if (e.key === 'Enter' && newItem.trim() && !e.nativeEvent.isComposing) { setAgenda(a => [...a, { id: uid(), title: newItem.trim(), ownerId: s.meId }]); setNewItem('') } }} />
          <div className="label">결정</div>
          {decisions.map((d, i) => <input key={i} className="field" style={{ marginBottom: 6 }} placeholder="무엇을 왜 결정했나" value={d}
            onChange={e => setDecisions(x => x.map((y, j) => (j === i ? e.target.value : y)))}
            onKeyDown={e => e.key === 'Enter' && d && i === decisions.length - 1 && setDecisions(x => [...x, ''])} />)}
          <div className="label">다음 약속 — 담당자의 약속이 돼요</div>
          {actions.map((a, i) => <div key={i} className="row" style={{ fontSize: 13.5, height: 26 }}><Plus size={13} />{a.title}<span className="faint">· {sel.member(s, a.ownerId)?.name}</span></div>)}
          <div className="row">
            <input className="field" placeholder="액션 아이템 — Enter" value={actText} onChange={e => setActText(e.target.value)}
              onKeyDown={e => { if (e.key === 'Enter' && actText.trim() && !e.nativeEvent.isComposing) { setActions(x => [...x, { title: actText.trim(), ownerId: actOwner }]); setActText('') } }} />
            <select className="field" style={{ width: 110 }} value={actOwner} onChange={e => setActOwner(e.target.value)}>{people.map(x => <option key={x.id} value={x.id}>{x.name}</option>)}</select>
          </div>
        </>}
      </div>
      <div className="modal-f">
        <button className="btn ghost" onClick={close}>닫기</button>
        <button className="btn primary" onClick={() => { act.finalize({ ...base, agenda }, decisions, actions); close() }}>회의록 확정</button>
      </div>
    </Modal>
  )
}
