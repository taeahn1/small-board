import { useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { Search, Sun, Users, Coffee, Plus, Settings, Moon, ChevronRight } from 'lucide-react'
import { act, connectBoard, demo, getState, resetLocal, sel, useBoard } from './store'
import { authReady, getStatus, onAuth, onStatus, session } from './supabase'
import { go, open, useModal, useRoute } from './nav'
import { Avatar, MenuHost, ToastHost, showMenu } from './ui'
import { PRESENCE_LABEL } from './types'
import Today from './views/Today'
import TrackView from './views/Track'
import Board from './views/Board'
import Lounge from './views/Lounge'
import Modals from './Modals'
import Onboarding from './views/Onboarding'
import Home from './views/Home'
import { useAdvanced } from './simple'

export default function App() {
  const s = useBoard()
  const route = useRoute()
  const advanced = useAdvanced()
  const modal = useModal()
  const [scrolled, setScrolled] = useState(false)
  const scrollRef = useRef<HTMLDivElement>(null)
  const [phase, setPhase] = useState<'loading' | 'auth' | 'ready'>(demo ? 'ready' : 'loading')
  const sync = useSyncExternalStore(onStatus, getStatus)

  // 로그인 세션 + 마지막 이사회가 있으면 바로 연결, 없으면 로그인/이사회 화면
  useEffect(() => {
    if (demo) return
    authReady.then(() => {
      const bid = localStorage.getItem('small-board/boardId')
      if (session && bid) { setPhase('ready'); connectBoard(bid, session.user.id, getState().boardName).catch(() => {}) }
      else setPhase('auth')
    })
    return onAuth(() => { if (!session && !demo) { resetLocal(); setPhase('auth') } })
  }, [])

  // 단축키: ⌘K 명령 · N 새 약속 · C 출근 · 1~4 이동 · ⌘Z 되돌리기(store)
  useEffect(() => {
    const k = (e: KeyboardEvent) => {
      const typing = (e.target as HTMLElement)?.closest('input, textarea, [contenteditable]')
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); open(modal?.kind === 'palette' ? null : { kind: 'palette' }); return }
      if (typing || e.metaKey || e.ctrlKey || e.altKey || modal) return
      const t = s.tracks.find(x => x.ownerIds.includes(s.meId))
      if (e.key === 'n') { e.preventDefault(); open({ kind: 'add' }) }
      else if (e.key === 'c') { e.preventDefault(); open(sel.checkedIn(s) ? { kind: 'closeDay' } : { kind: 'checkIn' }) }
      else if (e.key === '1') go({ view: 'today' })
      else if (e.key === '2' && t) go({ view: 'track', id: t.id })
      else if (e.key === '3') go({ view: 'board' })
      else if (e.key === '4') go({ view: 'lounge' })
    }
    window.addEventListener('keydown', k)
    return () => window.removeEventListener('keydown', k)
  }, [s, modal])

  useEffect(() => { scrollRef.current?.scrollTo({ top: 0 }); setScrolled(false) }, [route])

  if (phase === 'loading') return <div className="onboard" />
  if (phase === 'auth') return <Onboarding done={() => setPhase('ready')} />

  const me = sel.me(s)
  const openReviews = sel.inbox(s).filter(r => !r.answeredAt).length
  const mine = s.tracks.filter(t => t.ownerIds.includes(s.meId))
  const others = s.tracks.filter(t => !t.ownerIds.includes(s.meId))
  const track = route.view === 'track' ? sel.track(s, route.id) : undefined

  return (
    <div className="app">
      <aside className="side">
        <button className="ws nav-item" style={{ height: 40, color: 'var(--text)' }} onClick={() => open({ kind: 'settings' })}>
          <Avatar m={me} size={22} ring={false} />
          <span className="ws-name">{s.boardName}</span>
          {!demo && <span title={{ off: '동기화 꺼짐', syncing: '동기화 중', ok: '동기화됨', offline: '오프라인 — 연결되면 자동으로 보내요' }[sync]}
            style={{ width: 7, height: 7, borderRadius: 4, flex: 'none', transition: 'background .3s',
              background: sync === 'ok' ? 'var(--green)' : sync === 'syncing' ? 'var(--orange)' : 'var(--text-3)' }} />}
          <Settings size={14} className="faint" />
        </button>
        <button className="side-search" onClick={() => open({ kind: 'palette' })}>
          <Search size={15} /> 검색과 명령 <span className="kbd">⌘K</span>
        </button>
        <div className="side-scroll">
          <Nav on={route.view === 'today'} icon={<Sun size={16} />} label="오늘" onClick={() => go({ view: 'today' })} />
          {advanced && <Nav on={route.view === 'board'} icon={<Users size={16} />} label="이사회" onClick={() => go({ view: 'board' })}
            right={openReviews ? <span className="count">{openReviews}</span> : undefined} />}
          <Nav on={route.view === 'lounge'} icon={<Coffee size={16} />} label={advanced ? '라운지' : '공유'} onClick={() => go({ view: 'lounge' })} />

          {!advanced && mine.filter(t => t.title !== '내 일').length > 0 && <div className="side-h">태그</div>}
          {!advanced && mine.filter(t => t.title !== '내 일').map(t => (
            <Nav key={t.id} on={route.view === 'track' && route.id === t.id} icon={<span className="emoji" style={{ color: 'var(--accent)' }}>#</span>} label={t.title}
              onClick={() => go({ view: 'track', id: t.id })} />
          ))}

          {advanced && <div className="side-h">내 트랙<button onClick={() => open({ kind: 'newTrack' })} aria-label="새 트랙"><Plus size={14} /></button></div>}
          {advanced && mine.map(t => (
            <Nav key={t.id} on={route.view === 'track' && route.id === t.id} icon={<span className="emoji">{t.emoji}</span>} label={t.title}
              onClick={() => go({ view: 'track', id: t.id })}
              right={t.resting ? <Moon size={12} className="faint" /> : undefined}
              onContext={e => showMenu(e, [
                { label: t.resting ? '쉼 모드 끄기' : '쉼 모드 켜기', icon: <Moon size={14} />, onClick: () => act.toggleRest(t.id) },
                { label: '마크다운 복사', onClick: () => navigator.clipboard.writeText(act.markdown(t.id)) },
              ])} />
          ))}
          {advanced && others.length > 0 && <div className="side-h">멤버 트랙</div>}
          {advanced && others.map(t => (
            <Nav key={t.id} on={route.view === 'track' && route.id === t.id} icon={<span className="emoji">{t.emoji}</span>} label={t.title}
              onClick={() => go({ view: 'track', id: t.id })} />
          ))}

          <div className="side-h">{advanced ? '멤버' : '크루'}</div>
          {s.members.map(m => (
            <button key={m.id} className="nav-item" style={{ height: 34 }} onClick={() => open({ kind: 'member', id: m.id })}
              onContextMenu={e => m.id !== s.meId && showMenu(e, [
                { label: '응원하기 👏', onClick: () => act.nudge(m.id, true), disabled: !act.canNudge(m.id) },
                { label: '콕 찌르기 👉', onClick: () => act.nudge(m.id, false), disabled: !act.canNudge(m.id) },
              ])}>
              <Avatar m={m} size={20} />
              <span className="nav-label" style={{ color: 'var(--text)' }}>{m.id === s.meId ? `${m.name} (나)` : m.name}</span>
              <span className="faint" style={{ marginLeft: 'auto', fontSize: 12, color: m.presence === 'working' ? 'var(--green)' : undefined }}>
                {PRESENCE_LABEL[m.presence]}
              </span>
            </button>
          ))}
        </div>
        {advanced && <div className="side-foot">
          <button className="btn secondary" style={{ width: '100%' }} onClick={() => open({ kind: 'add' })}>
            <Plus size={15} /> 새 약속 <span className="kbd" style={{ marginLeft: 6 }}>N</span>
          </button>
        </div>}
      </aside>

      <main className="main">
        <div className={`topbar ${scrolled ? 'scrolled' : ''}`}>
          <div className="crumb">
            {route.view === 'today' && <b>오늘</b>}
            {route.view === 'board' && <b>이사회</b>}
            {route.view === 'lounge' && <b>{advanced ? '라운지' : '공유'}</b>}
            {track && <><span>{track.ownerIds.includes(s.meId) ? '내 트랙' : '멤버 트랙'}</span><ChevronRight size={13} /><b>{track.emoji} {track.title}</b></>}
          </div>
          <div className="spacer" />
          {route.view === 'lounge' && <button className="btn ghost" onClick={() => open({ kind: 'share' })}><Plus size={15} />{advanced ? '소식 공유' : '링크 공유'}</button>}
          {route.view === 'board' && <button className="btn ghost" onClick={() => open({ kind: 'record', recordKind: 'decision' })}><Plus size={15} />결정 기록</button>}
        </div>
        <div className="scroll" ref={scrollRef} onScroll={e => setScrolled(e.currentTarget.scrollTop > 4)}>
          {route.view === 'today' && (advanced ? <Today /> : <Home />)}
          {route.view === 'track' && (track ? <TrackView track={track} key={track.id} /> : <Today />)}
          {route.view === 'board' && <Board reviewId={route.reviewId} />}
          {route.view === 'lounge' && <Lounge recordId={route.recordId} simple={!advanced} />}
        </div>
      </main>

      <Modals />
      <MenuHost />
      <ToastHost />
    </div>
  )
}

function Nav({ on, icon, label, onClick, right, onContext }: {
  on: boolean; icon: React.ReactNode; label: string; onClick: () => void; right?: React.ReactNode; onContext?: (e: React.MouseEvent) => void
}) {
  return (
    <button className={`nav-item ${on ? 'on' : ''}`} onClick={onClick} onContextMenu={onContext}>
      {icon}<span className="nav-label">{label}</span>{right && <span style={{ marginLeft: 'auto', display: 'flex' }}>{right}</span>}
    </button>
  )
}
