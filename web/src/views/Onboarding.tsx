import { useState } from 'react'
import { act, getState } from '../store'
import { KIND, type MemberColor, type TrackKind } from '../types'
import { sendMagicLink } from '../supabase'

const COLORS: MemberColor[] = ['blue', 'green', 'orange', 'pink', 'purple', 'teal', 'indigo', 'red']

/** 첫 실행: 이름 → 색 → 첫 트랙 (앱과 같은 60초 흐름). 이메일 로그인은 선택 */
export default function Onboarding({ done }: { done: () => void }) {
  const [step, setStep] = useState(0)
  const [name, setName] = useState('')
  const [color, setColor] = useState<MemberColor>('blue')
  const [kind, setKind] = useState<TrackKind>('personal')
  const [title, setTitle] = useState('')
  const [email, setEmail] = useState('')
  const [sent, setSent] = useState(false)

  const finish = () => {
    act.setProfile(name || '나', color)
    const s = getState()
    if (!s.tracks.some(t => t.ownerIds.includes(s.meId))) act.addTrack(title || KIND[kind].title, KIND[kind].emoji, kind, [s.meId], s.meId)
    done()
  }

  return (
    <div className="onboard">
      <div className="box card" style={{ padding: 32, animation: 'modalIn .3s var(--ease)' }} key={step}>
        {step === 0 && <>
          <div className="row" style={{ gap: 0, marginBottom: 20 }}>
            {['blue', 'orange', 'green'].map((c, i) => <span key={c} style={{ width: 34, height: 34, borderRadius: '50%', background: `var(--${c})`, marginLeft: i ? -10 : 0, border: '2px solid var(--bg-elev)' }} />)}
          </div>
          <h1 className="h1" style={{ margin: 0 }}>작은 이사회</h1>
          <p className="muted" style={{ fontSize: 15, marginTop: 6 }}>같이 일하고 같이 자라는, 우리끼리의 이사회.</p>
          <div className="label">이메일로 로그인 (선택 · 앱과 동기화)</div>
          <div className="row">
            <input className="field" placeholder="you@example.com" value={email} onChange={e => setEmail(e.target.value)} />
            <button className="btn secondary" disabled={!email.includes('@') || sent} onClick={async () => { await sendMagicLink(email); setSent(true) }}>{sent ? '메일 보냄' : '링크 받기'}</button>
          </div>
          {sent && <div className="hint">메일의 링크를 누르면 로그인돼요. 그동안 계속 진행해도 돼요.</div>}
          <button className="btn primary lg" style={{ width: '100%', marginTop: 24 }} onClick={() => setStep(1)}>시작하기</button>
          <a href="?demo" className="hint" style={{ display: 'block', textAlign: 'center', marginTop: 12, color: 'var(--text-3)' }}>데모 이사회 둘러보기</a>
        </>}
        {step === 1 && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>이사회에서 뭐라고 부를까요?</h2>
          <input className="field" autoFocus style={{ marginTop: 18, height: 44, fontSize: 16 }} placeholder="이름" value={name} onChange={e => setName(e.target.value)}
            onKeyDown={e => e.key === 'Enter' && name.trim() && setStep(2)} />
          <div className="label">내 색 — 아바타 · 약속 · 코멘트 하이라이트에 같은 색이 쓰여요</div>
          <div className="row" style={{ gap: 10 }}>
            {COLORS.map(c => (
              <button key={c} onClick={() => setColor(c)} aria-label={c}
                style={{ width: 34, height: 34, borderRadius: '50%', background: `var(--${c})`, color: '#fff', fontWeight: 600,
                  boxShadow: color === c ? `0 0 0 2px var(--bg-elev), 0 0 0 4px var(--${c})` : 'none', transition: 'box-shadow .15s' }}>{name.slice(0, 1)}</button>
            ))}
          </div>
          <button className="btn primary lg" style={{ width: '100%', marginTop: 28 }} disabled={!name.trim()} onClick={() => setStep(2)}>다음</button>
        </>}
        {step === 2 && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>지금 진행 중인 일 하나</h2>
          <p className="muted">공부, 앱 개발, 글쓰기, 독서 — 무엇이든 트랙이 돼요.</p>
          {(['personal', 'exam', 'discussion', 'writing'] as TrackKind[]).map(k => (
            <button key={k} className={`option ${kind === k ? 'on' : ''}`} onClick={() => setKind(k)}>
              <span style={{ fontSize: 20 }}>{KIND[k].emoji}</span>
              <span className="grow"><div style={{ fontWeight: 500 }}>{KIND[k].title}</div><div className="faint" style={{ fontSize: 12.5 }}>{KIND[k].blurb}</div></span>
              <span style={{ width: 16, height: 16, borderRadius: '50%', boxShadow: kind === k ? 'inset 0 0 0 5px var(--accent)' : 'inset 0 0 0 1.5px var(--line-strong)', transition: 'box-shadow .15s' }} />
            </button>
          ))}
          <input className="field" style={{ marginTop: 12 }} placeholder={`트랙 이름 · 예) ${kind === 'exam' ? '본2 순환기' : '수학 과외 앱'}`} value={title} onChange={e => setTitle(e.target.value)}
            onKeyDown={e => e.key === 'Enter' && finish()} />
          <button className="btn primary lg" style={{ width: '100%', marginTop: 20 }} onClick={finish}>시작하기</button>
        </>}
      </div>
    </div>
  )
}
