// 날짜 도우미 + 자연어 마감 ('금요일까지', '내일', '이번 사이클', '3일 뒤', '12/5')

export const DAY = 86_400_000
export const startOfDay = (t: number = Date.now()) => { const d = new Date(t); d.setHours(0, 0, 0, 0); return d.getTime() }
export const addDays = (t: number, n: number) => { const d = new Date(t); d.setDate(d.getDate() + n); return d.getTime() }
export const sameDay = (a: number, b: number) => startOfDay(a) === startOfDay(b)
export const isOverdue = (t: number) => startOfDay(t) < startOfDay()
export const daysBetween = (a: number, b: number) => Math.round((startOfDay(b) - startOfDay(a)) / DAY)

const WD = ['일', '월', '화', '수', '목', '금', '토']

export function dueLabel(t: number): string {
  const d = daysBetween(Date.now(), t)
  if (d === 0) return '오늘'
  if (d === 1) return '내일'
  if (d === -1) return '어제'
  if (d < 0) return `${-d}일 지남`
  if (d < 7) return `${WD[new Date(t).getDay()]}요일`
  const x = new Date(t)
  return `${x.getMonth() + 1}월 ${x.getDate()}일`
}

export const timeLabel = (t: number) => new Date(t).toLocaleTimeString('ko-KR', { hour: 'numeric', minute: '2-digit' })
export const longDate = (t: number = Date.now()) =>
  new Date(t).toLocaleDateString('ko-KR', { month: 'long', day: 'numeric', weekday: 'long' })

export function relative(t: number): string {
  const s = (Date.now() - t) / 1000
  if (s < 60) return '방금'
  if (s < 3600) return `${Math.floor(s / 60)}분 전`
  if (s < 86400) return `${Math.floor(s / 3600)}시간 전`
  if (s < 86400 * 7) return `${Math.floor(s / 86400)}일 전`
  return dueLabel(t)
}

export function nextWeekday(wd: number, from = startOfDay(), allowToday = true) {
  const cur = new Date(from).getDay()
  let diff = (wd - cur + 7) % 7
  if (diff === 0 && !allowToday) diff = 7
  return addDays(from, diff)
}

export interface Parsed { date: number; phrase: string; rest: string }

export function parseNatural(text: string, cycleEnd?: number): Parsed | null {
  const today = startOfDay()
  const suffix = '(\\s*(까지|에|마감))?'
  const hit = (p: string) => text.match(new RegExp(p + suffix))
  const res = (date: number, m: RegExpMatchArray): Parsed => ({
    date, phrase: m[0].trim(), rest: (text.slice(0, m.index) + text.slice((m.index ?? 0) + m[0].length)).replace(/\s+/g, ' ').trim(),
  })
  let m: RegExpMatchArray | null
  if ((m = hit('오늘'))) return res(today, m)
  if ((m = hit('내일'))) return res(addDays(today, 1), m)
  if ((m = hit('모레'))) return res(addDays(today, 2), m)
  if ((m = hit('이번 ?사이클')) && cycleEnd) return res(startOfDay(cycleEnd), m)
  if ((m = hit('이번 ?주말'))) return res(nextWeekday(6, today), m)
  if ((m = text.match(/(\d{1,2})일 ?(뒤|후)/))) return res(addDays(today, +m[1]), m)
  if ((m = text.match(new RegExp('(\\d{1,2})월\\s*(\\d{1,2})일' + suffix))) || (m = text.match(new RegExp('(\\d{1,2})/(\\d{1,2})' + suffix)))) {
    const d = new Date(today); d.setMonth(+m[1] - 1, +m[2])
    let t = d.getTime(); if (t < today) { d.setFullYear(d.getFullYear() + 1); t = d.getTime() }
    return res(t, m)
  }
  for (let i = 0; i < 7; i++) {
    const n = `${WD[i]}(요일|욜)`
    if ((m = hit('다음 ?주 ?' + n))) return res(addDays(nextWeekday(i, today), 7), m)
    if ((m = hit('(이번 ?주 ?)?' + n))) return res(nextWeekday(i, today), m)
  }
  if ((m = hit('다음 ?주'))) return res(nextWeekday(1, addDays(today, 1)), m)
  return null
}
