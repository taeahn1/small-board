import { useEffect, useRef, useState, type ReactNode, type CSSProperties } from 'react'
import type { Member, MemberColor, Pledge } from './types'
import { act, getState, sel, useToast } from './store'
import { dueLabel, isOverdue } from './dates'
import { Link2, FileText, Image, AlignLeft } from 'lucide-react'

export const colorVar = (c: MemberColor) => `var(--${c})`

export function Avatar({ m, size = 28, ring = true }: { m: Member; size?: number; ring?: boolean }) {
  return (
    <span className="avatar" title={m.name}
      style={{ width: size, height: size, background: colorVar(m.color), fontSize: size * 0.42, '--c': colorVar(m.color) } as CSSProperties}>
      {m.name.slice(0, 1)}
      {ring && <span className={`ring ${m.presence}`} />}
    </span>
  )
}

export function Ring({ value, size = 40, stroke = 4, color = 'var(--accent)', children }: { value: number; size?: number; stroke?: number; color?: string; children?: ReactNode }) {
  const r = (size - stroke) / 2
  const c = 2 * Math.PI * r
  return (
    <span style={{ position: 'relative', width: size, height: size, display: 'inline-grid', placeItems: 'center', flex: 'none' }}>
      <svg className="ring-svg" width={size} height={size} style={{ position: 'absolute', transform: 'rotate(-90deg)' }}>
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={color} strokeOpacity={0.14} strokeWidth={stroke} />
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={color} strokeWidth={stroke} strokeLinecap="round"
          strokeDasharray={c} strokeDashoffset={c * (1 - Math.max(0.001, value))} />
      </svg>
      <span style={{ position: 'relative', fontSize: 12, fontWeight: 600 }} className="num">{children}</span>
    </span>
  )
}

export function Badge({ children, color = 'var(--accent)' }: { children: ReactNode; color?: string }) {
  return <span className="badge" style={{ color, background: `color-mix(in srgb, ${color} 13%, transparent)` }}>{children}</span>
}

export const ArtifactIcon = ({ kind, size = 13 }: { kind: string; size?: number }) =>
  kind === 'link' ? <Link2 size={size} /> : kind === 'photo' ? <Image size={size} /> : kind === 'file' ? <FileText size={size} /> : <AlignLeft size={size} />

/** 약속 메타 줄: 트랙 · 마감 · 상태 · 산출물 */
export function PledgeMeta({ p, showTrack = true }: { p: Pledge; showTrack?: boolean }) {
  const s = getState()
  const t = sel.track(s, p.trackId)
  return (
    <div className="meta">
      {showTrack && t && s.tracks.length > 1 && <span>{t.emoji} {t.title}</span>}
      {p.due != null && sel.isOpen(p) && <span className={isOverdue(p.due) ? 'over' : ''}>{dueLabel(p.due)}</span>}
      {p.state === 'review' && <Badge color="var(--purple)">리뷰 대기</Badge>}
      {p.state === 'done' && !p.artifact && <Badge color="var(--orange)">증빙 대기</Badge>}
      {p.artifact && <span className="row" style={{ gap: 4, color: 'var(--accent)' }}><ArtifactIcon kind={p.artifact.kind} />{p.artifact.value}</span>}
      {p.postponeCount > 0 && sel.isOpen(p) && <span style={{ color: 'var(--orange)' }}>미룸 {p.postponeCount}</span>}
      {p.isExample && <span>예시</span>}
    </div>
  )
}

export function Check({ p, onClick }: { p: Pledge; onClick: () => void }) {
  const owner = sel.member(getState(), p.ownerId)
  return (
    <button className={`check ${p.state}`} onClick={e => { e.stopPropagation(); onClick() }}
      aria-label={p.state === 'done' ? '완료됨' : '완료하기'}
      style={{ '--c': p.isExample ? 'var(--line-strong)' : owner ? colorVar(owner.color) : undefined } as CSSProperties}>
      {p.state === 'done' && <svg width="11" height="11" viewBox="0 0 12 12"><path d="M2.5 6.2 5 8.6l4.6-5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>}
      {p.state === 'dropped' && <span style={{ fontSize: 11, color: 'var(--text-3)' }}>✕</span>}
    </button>
  )
}

// ───────── 모달 ─────────

export function Modal({ onClose, children, wide, className = '' }: { onClose: () => void; children: ReactNode; wide?: boolean; className?: string }) {
  useEffect(() => {
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); onClose() } }
    window.addEventListener('keydown', k, true)
    return () => window.removeEventListener('keydown', k, true)
  }, [onClose])
  return (
    <div className="overlay" onMouseDown={e => { if (e.target === e.currentTarget) onClose() }}>
      <div className={`modal ${wide ? 'wide' : ''} ${className}`} role="dialog">{children}</div>
    </div>
  )
}

// ───────── 컨텍스트 메뉴 ─────────

export interface MenuItem { label: string; icon?: ReactNode; onClick?: () => void; danger?: boolean; sep?: boolean; disabled?: boolean }
let openMenu: ((x: number, y: number, items: MenuItem[]) => void) | null = null
export const showMenu = (e: { clientX: number; clientY: number; preventDefault?: () => void }, items: MenuItem[]) => {
  e.preventDefault?.(); openMenu?.(e.clientX, e.clientY, items)
}

export function MenuHost() {
  const [m, setM] = useState<{ x: number; y: number; items: MenuItem[] } | null>(null)
  const ref = useRef<HTMLDivElement>(null)
  useEffect(() => { openMenu = (x, y, items) => setM({ x, y, items }) }, [])
  useEffect(() => {
    if (!m) return
    const close = (e: Event) => { if (!ref.current?.contains(e.target as Node)) setM(null) }
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && setM(null)
    window.addEventListener('mousedown', close); window.addEventListener('keydown', esc); window.addEventListener('blur', () => setM(null))
    return () => { window.removeEventListener('mousedown', close); window.removeEventListener('keydown', esc) }
  }, [m])
  if (!m) return null
  const x = Math.min(m.x, window.innerWidth - 220), y = Math.min(m.y, window.innerHeight - m.items.length * 32 - 20)
  return (
    <div className="menu" ref={ref} style={{ left: x, top: y }}>
      {m.items.map((it, i) => it.sep ? <hr key={i} /> : (
        <button key={i} className={it.danger ? 'danger' : ''} disabled={it.disabled} style={it.disabled ? { opacity: .4 } : undefined}
          onClick={() => { setM(null); it.onClick?.() }}>
          <span style={{ width: 16, display: 'grid', placeItems: 'center', color: it.danger ? undefined : 'var(--text-2)' }}>{it.icon}</span>{it.label}
        </button>
      ))}
    </div>
  )
}

export function ToastHost() {
  const t = useToast()
  if (!t) return null
  return (
    <div className="toast" key={t.id}>
      <span>{t.text}</span>
      {t.undo && <button onClick={act.undo}>되돌리기 <span style={{ opacity: .6, fontWeight: 500 }}>⌘Z</span></button>}
    </div>
  )
}

export function useTick(ms = 1000) {
  const [, set] = useState(0)
  useEffect(() => { const i = setInterval(() => set(x => x + 1), ms); return () => clearInterval(i) }, [ms])
}
export const fmtElapsed = (since: number) => {
  const s = Math.max(0, Math.floor((Date.now() - since) / 1000))
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60
  return (h ? `${h}:${String(m).padStart(2, '0')}` : `${m}`) + `:${String(sec).padStart(2, '0')}`
}
