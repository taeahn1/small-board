import { useEffect, useRef, useState } from 'react'
import { ArrowRight, Users, Plus } from 'lucide-react'
import { act, connectBoard, getState, sel } from '../store'
import { createBoard, joinBoard, myBoards, onAuth, sendCode, session, signInWithApple, signOut, verifyCode, type BoardRow } from '../supabase'
import { KIND, type MemberColor, type TrackKind } from '../types'

const COLORS: MemberColor[] = ['blue', 'green', 'orange', 'pink', 'purple', 'teal', 'indigo', 'red']

/** 로그인(이메일 6자리 코드) → 이사회 선택·만들기·합류 → (처음이면) 이름·색·첫 트랙 */
export default function Onboarding({ done }: { done: () => void }) {
  const [step, setStep] = useState<'email' | 'code' | 'board' | 'profile' | 'track'>(session ? 'board' : 'email')
  const [email, setEmail] = useState('')
  const [code, setCode] = useState('')
  const [err, setErr] = useState('')
  const [busy, setBusy] = useState(false)
  const [boards, setBoards] = useState<BoardRow[] | null>(null)
  const [boardName, setBoardName] = useState('우리 크루')
  const [joinCode, setJoinCode] = useState(() => new URLSearchParams(location.search).get('join') ?? '')
  const [name, setName] = useState('')
  const [color, setColor] = useState<MemberColor>('blue')
  const [kind, setKind] = useState<TrackKind>('personal')
  const [title, setTitle] = useState('')
  const codeRef = useRef<HTMLInputElement>(null)

  useEffect(() => { if (step === 'board') myBoards().then(setBoards) }, [step])
  // 메일 링크로 돌아오면 세션이 생긴다 → 이사회 단계로
  useEffect(() => onAuth(() => { if (session && (step === 'email' || step === 'code')) setStep('board') }), [step])
  useEffect(() => { if (step === 'code') codeRef.current?.focus() }, [step])

  const run = async (f: () => Promise<void>) => { setBusy(true); setErr(''); try { await f() } catch (e: any) { setErr(e?.message ?? '문제가 생겼어요') } finally { setBusy(false) } }

  const enter = async (b: BoardRow, isNew: boolean) => {
    await connectBoard(b.id, session!.user.id, b.name, session!.user.email ?? undefined)
    const s = getState()
    if (isNew || sel.me(s).name === (session!.user.email ?? '').split('@')[0]) { setName(sel.me(s).name); setStep('profile') } else done()
  }

  const finishProfile = () => {
    act.setProfile(name.trim() || '나', color)
    const s = getState()
    if (!s.tracks.some(t => t.ownerIds.includes(s.meId))) setStep('track'); else done()
  }

  return (
    <div className="onboard">
      <div className="box card" style={{ padding: 32, animation: 'modalIn .3s var(--ease)' }} key={step}>
        {step === 'email' && <>
          <Logo />
          <h1 className="h1" style={{ margin: '18px 0 0' }}>Crew</h1>
          <p className="muted" style={{ fontSize: 15, marginTop: 6 }}>같이 일하고 같이 자라는, 우리끼리의 이사회.</p>
          <div className="label">이메일</div>
          <input className="field" autoFocus type="email" placeholder="you@example.com" value={email} onChange={e => setEmail(e.target.value)}
            onKeyDown={e => e.key === 'Enter' && email.includes('@') && run(async () => { const { error } = await sendCode(email); if (error) throw error; setStep('code') })} />
          <div className="hint">앱과 같은 이메일로 로그인하면 같은 계정이에요. 비밀번호 없이 6자리 코드를 보내 드려요.</div>
          {err && <Err>{err}</Err>}
          <button className="btn primary lg" style={{ width: '100%', marginTop: 20 }} disabled={!email.includes('@') || busy}
            onClick={() => run(async () => { const { error } = await sendCode(email); if (error) throw error; setStep('code') })}>
            {busy ? '보내는 중…' : '코드 받기'}
          </button>
          <div className="row" style={{ margin: '16px 0', color: 'var(--text-3)', fontSize: 12.5 }}><span className="grow" style={{ height: 1, background: 'var(--line)' }} />또는<span className="grow" style={{ height: 1, background: 'var(--line)' }} /></div>
          <button className="btn lg" style={{ width: '100%', background: '#000', color: '#fff' }} onClick={() => run(async () => { const { error } = await signInWithApple(); if (error) throw error })}>
            <svg width="16" height="18" viewBox="0 0 814 1000" fill="currentColor" aria-hidden><path d="M788 340c-5 4-109 63-109 193 0 151 132 204 136 205-1 3-21 73-70 144-43 62-89 124-158 124s-87-40-167-40c-78 0-106 41-169 41s-107-57-158-128C34 795 0 676 0 563c0-182 118-278 235-278 62 0 113 41 152 41 37 0 95-43 166-43 27 0 124 2 188 95zM554 170c29-35 50-83 50-131 0-7-1-14-2-19-47 2-104 32-138 72-27 31-52 79-52 128 0 7 1 15 2 17 3 1 8 1 13 1 43 0 97-29 127-68z" /></svg>
            Apple로 계속
          </button>
          <div className="hint" style={{ textAlign: 'center' }}>아이폰 앱에서 Apple로 로그인했다면 여기서도 Apple로 로그인하세요.</div>
          <a href="?demo" className="hint" style={{ display: 'block', textAlign: 'center', marginTop: 14, color: 'var(--text-3)' }}>데모 둘러보기</a>
        </>}

        {step === 'code' && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>메일을 확인해 주세요</h2>
          <p className="muted">{email}로 로그인 메일을 보냈어요. 메일의 링크를 누르면 바로 로그인돼요.<br />메일에 6자리 코드가 있다면 아래에 입력해도 돼요.</p>
          <input ref={codeRef} className="field num" inputMode="numeric" autoComplete="one-time-code" maxLength={6} placeholder="000000"
            style={{ height: 52, fontSize: 26, letterSpacing: '0.4em', textAlign: 'center', fontWeight: 600 }} value={code}
            onChange={e => {
              const v = e.target.value.replace(/\D/g, '').slice(0, 6); setCode(v)
              if (v.length === 6) run(async () => { const { error } = await verifyCode(email, v); if (error) throw error; setStep('board') })
            }} />
          {err && <Err>{err === 'Token has expired or is invalid' ? '코드가 맞지 않거나 만료됐어요' : err}</Err>}
          <div className="row" style={{ marginTop: 16, justifyContent: 'space-between' }}>
            <button className="btn ghost" onClick={() => { setCode(''); setStep('email') }}>← 이메일 바꾸기</button>
            <button className="btn ghost" disabled={busy} onClick={() => run(async () => { await sendCode(email) })}>코드 다시 받기</button>
          </div>
        </>}

        {step === 'board' && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>이사회</h2>
          <p className="muted" style={{ marginTop: 4 }}>{session?.user.email}</p>
          {boards == null && <div className="empty">불러오는 중…</div>}
          {boards?.map(b => (
            <button key={b.id} className="option" style={{ boxShadow: 'inset 0 0 0 1px var(--line)', marginTop: 8 }} disabled={busy} onClick={() => run(() => enter(b, false))}>
              <Users size={18} /><span className="grow" style={{ fontWeight: 500 }}>{b.name}</span><ArrowRight size={16} className="faint" />
            </button>
          ))}
          <div className="label">초대 코드로 합류</div>
          <div className="row">
            <input className="field" placeholder="초대 코드" value={joinCode} onChange={e => setJoinCode(e.target.value)} />
            <button className="btn secondary" disabled={!joinCode.trim() || busy} onClick={() => run(async () => enter(await joinBoard(joinCode), true))}>합류</button>
          </div>
          <div className="label">새 이사회 만들기</div>
          <div className="row">
            <input className="field" value={boardName} onChange={e => setBoardName(e.target.value)} />
            <button className="btn primary" disabled={!boardName.trim() || busy} onClick={() => run(async () => enter(await createBoard(boardName.trim()), true))}><Plus size={15} />만들기</button>
          </div>
          {err && <Err>{err}</Err>}
          <button className="btn ghost" style={{ marginTop: 18 }} onClick={() => signOut().then(() => setStep('email'))}>다른 계정으로 로그인</button>
        </>}

        {step === 'profile' && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>이사회에서 뭐라고 부를까요?</h2>
          <input className="field" autoFocus style={{ marginTop: 18, height: 44, fontSize: 16 }} placeholder="이름" value={name} onChange={e => setName(e.target.value)}
            onKeyDown={e => e.key === 'Enter' && name.trim() && finishProfile()} />
          <div className="label">내 색 — 아바타 · 약속 · 코멘트 하이라이트에 같은 색이 쓰여요</div>
          <div className="row" style={{ gap: 10 }}>
            {COLORS.map(c => (
              <button key={c} onClick={() => setColor(c)} aria-label={c}
                style={{ width: 34, height: 34, borderRadius: '50%', background: `var(--${c})`, color: '#fff', fontWeight: 600,
                  boxShadow: color === c ? `0 0 0 2px var(--bg-elev), 0 0 0 4px var(--${c})` : 'none', transition: 'box-shadow .15s' }}>{name.slice(0, 1)}</button>
            ))}
          </div>
          <button className="btn primary lg" style={{ width: '100%', marginTop: 28 }} disabled={!name.trim()} onClick={finishProfile}>다음</button>
        </>}

        {step === 'track' && <>
          <h2 style={{ margin: 0, fontSize: 22 }}>지금 진행 중인 일 하나</h2>
          <p className="muted">공부, 앱 개발, 글쓰기, 독서 — 무엇이든 트랙이 돼요.</p>
          {(['personal', 'exam', 'discussion', 'writing'] as TrackKind[]).map(k => (
            <button key={k} className={`option ${kind === k ? 'on' : ''}`} onClick={() => setKind(k)}>
              <span style={{ fontSize: 20 }}>{KIND[k].emoji}</span>
              <span className="grow"><div style={{ fontWeight: 500 }}>{KIND[k].title}</div><div className="faint" style={{ fontSize: 12.5 }}>{KIND[k].blurb}</div></span>
              <span style={{ width: 16, height: 16, borderRadius: '50%', boxShadow: kind === k ? 'inset 0 0 0 5px var(--accent)' : 'inset 0 0 0 1.5px var(--line-strong)', transition: 'box-shadow .15s' }} />
            </button>
          ))}
          <input className="field" style={{ marginTop: 12 }} placeholder={`트랙 이름 · 예) ${kind === 'exam' ? '본2 순환기' : '수학 과외 앱'}`} value={title} onChange={e => setTitle(e.target.value)} />
          <button className="btn primary lg" style={{ width: '100%', marginTop: 20 }}
            onClick={() => { const s = getState(); act.addTrack(title || KIND[kind].title, KIND[kind].emoji, kind, [s.meId], s.meId); done() }}>시작하기</button>
        </>}
      </div>
    </div>
  )
}

const Logo = () => (
  <span style={{ display: 'inline-grid', placeItems: 'center', width: 52, height: 52, borderRadius: 13, background: '#0B0B0C', color: '#fff', fontWeight: 800, fontSize: 26, position: 'relative' }}>
    C<span style={{ position: 'absolute', width: 7, height: 7, borderRadius: 4, background: '#2FB35A', right: 11, bottom: 13 }} />
  </span>
)
const Err = ({ children }: { children: React.ReactNode }) => <div style={{ color: 'var(--red)', fontSize: 13, marginTop: 10 }}>{children}</div>
