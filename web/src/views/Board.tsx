import { useState, type CSSProperties } from 'react'
import { ThumbsUp, PenLine, Hourglass, HelpCircle, ChevronRight, Inbox } from 'lucide-react'
import { act, sel, useBoard } from '../store'
import { go, open } from '../nav'
import { Avatar, Badge, colorVar } from '../ui'
import { dueLabel, relative, timeLabel } from '../dates'
import type { Comment, Verdict } from '../types'
import { uid } from '../seed'

export default function Board({ reviewId }: { reviewId?: string }) {
  const s = useBoard()
  const [box, setBox] = useState<'in' | 'out'>('in')
  const list = box === 'in' ? sel.inbox(s) : sel.sent(s)
  const current = s.reviews.find(r => r.id === reviewId) ?? null
  const meeting = s.meetings.filter(m => !m.finalized).sort((a, b) => a.date - b.date)[0]

  return (
    <div className="split" style={{ height: '100%' }}>
      <div className="split-list">
        {meeting && (
          <button className="meeting-card" style={{ marginBottom: 14 }} onClick={() => open({ kind: 'meeting', id: meeting.id })}>
            <div className="row" style={{ fontSize: 12, fontWeight: 600, opacity: .85 }}><span className="grow">다음 이사회</span>{dueLabel(meeting.date)} {timeLabel(meeting.date)}</div>
            <div style={{ fontSize: 18, fontWeight: 700, margin: '6px 0 10px' }}>{meeting.title}</div>
            <div className="row">
              <span className="row" style={{ gap: 0 }}>{meeting.attendeeIds.map(id => sel.member(s, id)).filter(Boolean).map(m => <span key={m!.id} style={{ marginRight: -6 }}><Avatar m={m!} size={22} ring={false} /></span>)}</span>
              <span className="grow" />
              <span style={{ fontSize: 13, fontWeight: 500 }}>안건 열기</span><ChevronRight size={14} />
            </div>
          </button>
        )}
        <div className="row" style={{ padding: '0 4px 8px' }}>
          <div className="seg">
            <button className={box === 'in' ? 'on' : ''} onClick={() => setBox('in')}>받은 요청 {sel.inbox(s).filter(r => !r.answeredAt).length || ''}</button>
            <button className={box === 'out' ? 'on' : ''} onClick={() => setBox('out')}>보낸 요청</button>
          </div>
        </div>
        {list.map(r => {
          const other = sel.member(s, box === 'in' ? r.fromId : r.toId)!
          const hrs = (r.due - Date.now()) / 3600_000
          return (
            <button key={r.id} className={`rv ${current?.id === r.id ? 'on' : ''}`} onClick={() => go({ view: 'board', reviewId: r.id })}>
              <Avatar m={other} size={30} ring={false} />
              <div className="grow">
                <div className="rt" style={{ color: r.answeredAt ? 'var(--text-2)' : undefined }}>{r.title}</div>
                <div className="rm">
                  <span>{box === 'in' ? `${other.name}님 요청` : `${other.name}님에게`}</span>
                  {!r.answeredAt
                    ? <span style={{ color: hrs < 24 ? 'var(--red)' : undefined }}>{hrs < 0 ? '마감 지남' : hrs < 24 ? `${Math.floor(hrs)}시간 남음` : dueLabel(r.due)}</span>
                    : r.verdict && <Badge color={r.verdict === 'good' ? 'var(--green)' : 'var(--orange)'}>{r.verdict === 'good' ? '좋음' : '고쳐보기'}</Badge>}
                </div>
              </div>
            </button>
          )
        })}
        {list.length === 0 && <div className="empty" style={{ padding: 12 }}>{box === 'in' ? '받은 리뷰 요청이 없어요' : '약속이나 글에서 오른쪽 클릭 → 리뷰 요청'}</div>}
      </div>

      <div className="split-detail">
        {current ? <ReviewDetail key={current.id} id={current.id} /> : <Overview />}
      </div>
    </div>
  )
}

function Overview() {
  const s = useBoard()
  const decisions = s.records.filter(r => r.kind === 'decision').sort((a, b) => b.createdAt - a.createdAt)
  return (
    <div className="page" style={{ paddingTop: 12 }}>
      <h1 className="h1">이사회</h1>
      <div className="sub">서로의 트랙을 지켜보고, 결정을 남기고, 다음 약속을 정해요.</div>

      <div className="h2">결정 기록</div>
      <table className="rec">
        <thead><tr><th>결정</th><th>트랙</th><th>누가</th><th style={{ width: 90 }}>언제</th></tr></thead>
        <tbody>
          {decisions.map(d => {
            const t = sel.track(s, d.trackId)
            return (
              <tr key={d.id} onClick={() => go({ view: 'lounge', recordId: d.id })} style={{ cursor: 'default' }}>
                <td><div style={{ fontWeight: 500 }}>{d.title}</div>{d.body && <div className="faint" style={{ fontSize: 12.5 }}>{d.body}</div>}</td>
                <td className="muted">{t ? `${t.emoji} ${t.title}` : '—'}</td>
                <td>{sel.member(s, d.authorId)?.name}</td>
                <td className="muted">{relative(d.createdAt)}</td>
              </tr>
            )
          })}
        </tbody>
      </table>
      {decisions.length === 0 && <div className="empty">누가 무엇을 왜 결정했는지 남겨서, 나중에 다시 논쟁하지 않게 해요.</div>}

      <div className="h2">이사회 기록 <span className="muted faint">점수가 아니라 기록이에요</span></div>
      <table className="rec">
        <thead><tr><th>멤버</th><th>약속 이행률</th><th>리뷰 응답</th><th>오늘</th></tr></thead>
        <tbody>
          {s.members.map(m => {
            const rate = sel.keepRate(s, m.id)
            const h = sel.reviewHours(s, m.id)
            return (
              <tr key={m.id}>
                <td><span className="row"><Avatar m={m} size={22} />{m.name}</span></td>
                <td><span className="row num"><span className="bar" style={{ width: 80, margin: 0 }}><i style={{ width: `${rate * 100}%`, background: colorVar(m.color) }} /></span>{Math.round(rate * 100)}%</span></td>
                <td className="muted num">{h == null ? '—' : `평균 ${Math.round(h)}시간`}</td>
                <td className="muted num">{Math.round(sel.progress(s, m.id) * 100)}%</td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

/** 리뷰어 화면: 문장을 클릭해 코멘트, 좋음/고쳐보기, 한 줄 총평 */
function ReviewDetail({ id }: { id: string }) {
  const s = useBoard()
  const r = s.reviews.find(x => x.id === id)!
  const incoming = r.toId === s.meId && !r.answeredAt
  const rec = s.records.find(x => x.id === r.subjectRecordId)
  const sentences = (rec?.body ?? '').split(/(?<=[.?!。])\s+/).filter(Boolean)
  const [draft, setDraft] = useState<Comment[]>([])
  const [active, setActive] = useState<number | null>(null)
  const [text, setText] = useState('')
  const [verdict, setVerdict] = useState<Verdict | null>(null)
  const [summary, setSummary] = useState('')
  const all = [...r.comments, ...draft]
  const from = sel.member(s, r.fromId)!, to = sel.member(s, r.toId)!

  return (
    <div className="page" style={{ paddingTop: 12, maxWidth: 760 }}>
      <div className="row sub" style={{ gap: 6 }}><Avatar m={from} size={18} ring={false} />{from.name} → {to.name} · 마감 {dueLabel(r.due)}</div>
      <h1 className="h1">{r.title}</h1>

      {r.questions.length > 0 && <div className="card pad" style={{ marginTop: 16 }}>
        <div className="label" style={{ marginTop: 0 }}>보고 싶은 점</div>
        {r.questions.map(q => <div key={q} className="row" style={{ height: 28 }}><HelpCircle size={15} className="faint" />{q}</div>)}
      </div>}

      {sentences.length > 0 ? (
        <div style={{ marginTop: 24 }}>
          <div className="prose">
            {sentences.map((t, i) => {
              const cs = all.filter(c => c.anchor === String(i))
              const c0 = cs[0] && sel.member(s, cs[0].authorId)
              return (
                <span key={i}>
                  <span className={`sentence ${cs.length ? 'has' : ''}`} style={{ '--c': c0 ? colorVar(c0.color) : undefined } as CSSProperties}
                    onClick={() => incoming && setActive(i)}>{t}</span>{' '}
                  {active === i && (
                    <span style={{ display: 'block', margin: '8px 0' }}>
                      <input className="field" autoFocus placeholder="이 문장에 대한 코멘트 — Enter" value={text} onChange={e => setText(e.target.value)}
                        onKeyDown={e => {
                          if (e.key === 'Escape') setActive(null)
                          if (e.key === 'Enter' && text.trim() && !e.nativeEvent.isComposing) { setDraft(d => [...d, { id: uid(), authorId: s.meId, body: text.trim(), anchor: String(i), createdAt: Date.now() }]); setText(''); setActive(null) }
                        }} />
                    </span>
                  )}
                  {cs.map(c => { const m = sel.member(s, c.authorId); return <span key={c.id} className="margin-note" style={{ display: 'block', '--c': m ? colorVar(m.color) : undefined } as CSSProperties}><b>{m?.name}</b> {c.body}</span> })}
                </span>
              )
            })}
          </div>
          {incoming && <div className="hint">문장을 클릭해 코멘트를 달아요.</div>}
        </div>
      ) : (
        <div className="lock" style={{ marginTop: 24 }}><Inbox size={15} />본문 없이 요청된 리뷰예요. 보고 싶은 점에 답해 주세요.</div>
      )}

      {incoming ? (
        <div style={{ marginTop: 32 }}>
          <div className="row" style={{ gap: 10 }}>
            <button className={`verdict good ${verdict === 'good' ? 'on' : ''}`} onClick={() => setVerdict('good')}><ThumbsUp size={16} />좋음</button>
            <button className={`verdict revise ${verdict === 'revise' ? 'on' : ''}`} onClick={() => setVerdict('revise')}><PenLine size={16} />고쳐보기</button>
          </div>
          <input className="field" style={{ marginTop: 10 }} placeholder="한 줄 총평" value={summary} onChange={e => setSummary(e.target.value)} />
          <div className="row" style={{ justifyContent: 'flex-end', marginTop: 12 }}>
            <button className="btn primary lg" disabled={!verdict} onClick={() => { act.answer(r.id, verdict!, summary, draft); go({ view: 'board' }) }}>리뷰 보내기</button>
          </div>
        </div>
      ) : r.verdict ? (
        <div className="card pad" style={{ marginTop: 28 }}>
          <Badge color={r.verdict === 'good' ? 'var(--green)' : 'var(--orange)'}>{r.verdict === 'good' ? '좋음' : '고쳐보기'}</Badge>
          {r.summary && <div style={{ marginTop: 8, fontSize: 15 }}>“{r.summary}”</div>}
          <div className="faint" style={{ fontSize: 12.5, marginTop: 6 }}>{to.name} · {r.answeredAt && relative(r.answeredAt)}</div>
        </div>
      ) : (
        <div className="lock" style={{ marginTop: 28 }}><Hourglass size={15} />{to.name}님이 리뷰 중이에요. 마감 하루 전에 한 번만 알림이 가요.</div>
      )}
    </div>
  )
}
