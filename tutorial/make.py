"""Crew 튜토리얼 영상 만들기 — 앱이 바뀌면 이것만 다시 돌리면 된다.

  python tutorial/make.py voice          # script.json 내레이션 → Gemini TTS (바뀐 문장만 다시 생성)
  python tutorial/make.py fetch          # 클라우드 맥의 장면 녹화(/tmp/tut) 가져오기
  python tutorial/make.py build [id ...] # 장면 합성 → tutorial/out/crew-tutorial.mp4
  python tutorial/make.py all            # voice + fetch + build

장면 녹화는 Mac에서: bash scripts/tutorial-record.sh [testName ...]
"""
import hashlib, json, math, os, re, shutil, subprocess, sys, wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent
BUILD, OUT, ASSETS = ROOT / "build", ROOT / "out", ROOT / "assets"
SCRIPT = json.loads((ROOT / "script.json").read_text(encoding="utf-8"))

FFMPEG_DIR = next(iter(sorted(Path(os.environ["LOCALAPPDATA"], "Microsoft/WinGet/Packages").glob("Gyan.FFmpeg*/ffmpeg-*/bin"))), None) \
    if os.name == "nt" else None
FFMPEG = str(FFMPEG_DIR / "ffmpeg.exe") if FFMPEG_DIR else "ffmpeg"
FFPROBE = str(FFMPEG_DIR / "ffprobe.exe") if FFMPEG_DIR else "ffprobe"

# ───────── 디자인 ─────────
W, H, FPS = 1920, 1080, 30
BG = (245, 245, 243)
INK, INK2, INK3 = (24, 24, 22), (88, 87, 83), (150, 149, 144)
ACCENT, GREEN = (47, 107, 255), (47, 179, 90)
PHONE_H = 940                     # 화면(스크린) 높이 px
PHONE_CX = 1390                   # 폰 중심 x
TEXT_X, TEXT_W = 170, 720
LEAD, TAIL = 0.25, 0.3            # 장면 앞뒤 여유(초)
SPEED = float(SCRIPT.get("speed", 1.0))   # 전체 재생 속도 (내레이션·화면 모두)


def font(weight: str, size: int):
    return ImageFont.truetype(str(ASSETS / f"Pretendard-{weight}.otf"), size)


def sentences(text: str):
    parts = re.split(r"(?<=[.?!])\s+", text.strip())
    return [p for p in parts if p]


def wrap(draw, text, f, width):
    lines, cur = [], ""
    for word in text.split(" "):
        t = (cur + " " + word).strip()
        if draw.textlength(t, font=f) <= width or not cur:
            cur = t
        else:
            lines.append(cur); cur = word
    if cur: lines.append(cur)
    return lines


def wav_len(p: Path) -> float:
    with wave.open(str(p)) as w:
        return w.getnframes() / w.getframerate()


# ───────── 1. 내레이션 (Gemini TTS, 캐시) ─────────

def voice_path(s) -> Path:
    h = hashlib.sha1(f"{SCRIPT['voice']}|{SCRIPT['style']}|{s['narration']}".encode()).hexdigest()[:10]
    return BUILD / "voice" / f"{s['id']}-{h}.wav"


def cmd_voice():
    sys.path.insert(0, str(ROOT))
    from tts import synth
    (BUILD / "voice").mkdir(parents=True, exist_ok=True)
    from concurrent.futures import ThreadPoolExecutor
    todo = [s for s in SCRIPT["scenes"] if not voice_path(s).exists()]
    def one(s):
        for attempt in range(3):
            try:
                synth(s["narration"], str(voice_path(s)), SCRIPT["voice"], SCRIPT["style"])
                return f"  ✓ {s['id']} {wav_len(voice_path(s)):.1f}s"
            except Exception as e:
                err = e
        return f"  ✗ {s['id']}: {err}"
    with ThreadPoolExecutor(4) as ex:
        for line in ex.map(one, todo): print(line)
    print(f"voice: {len(todo)} generated, {len(SCRIPT['scenes']) - len(todo)} cached")


# ───────── 2. 녹화 가져오기 ─────────

def cmd_fetch():
    rec = BUILD / "rec"; rec.mkdir(parents=True, exist_ok=True)
    p1 = subprocess.Popen(["ssh", "mac", "cd /tmp/tut && tar cf - *.mp4 *.jsonl *.recstart"], stdout=subprocess.PIPE)
    subprocess.run(["tar", "xf", "-", "-C", str(rec)], stdin=p1.stdout, check=True)
    print("fetched:", sorted(p.name for p in rec.glob("*.mp4")))


# ───────── 3. 합성 ─────────

class Phone:
    """녹화 화면을 실제 아이폰처럼: 둥근 화면 + 얇은 검정 베젤 + 부드러운 그림자"""
    def __init__(self, src_w, src_h):
        self.sh = PHONE_H
        self.sw = round(PHONE_H * src_w / src_h) // 2 * 2
        r = round(self.sw * 0.135)
        bez = 13
        self.x = PHONE_CX - self.sw // 2
        self.y = (H - self.sh) // 2
        self.mask = Image.new("L", (self.sw, self.sh), 0)
        ImageDraw.Draw(self.mask).rounded_rectangle([0, 0, self.sw - 1, self.sh - 1], radius=r, fill=255)
        self.mask_np = np.asarray(self.mask, dtype=np.float32)[..., None] / 255
        # 베젤 + 그림자 레이어
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle([self.x - bez, self.y - bez + 22, self.x + self.sw + bez, self.y + self.sh + bez + 22], radius=r + bez, fill=(0, 0, 0, 70))
        sh = sh.filter(ImageFilter.GaussianBlur(38))
        layer.alpha_composite(sh)
        d = ImageDraw.Draw(layer)
        d.rounded_rectangle([self.x - bez, self.y - bez, self.x + self.sw + bez, self.y + self.sh + bez], radius=r + bez, fill=(18, 18, 18, 255))
        d.rounded_rectangle([self.x - bez + 2, self.y - bez + 2, self.x + self.sw + bez - 2, self.y + self.sh + bez - 2], radius=r + bez - 2, outline=(70, 70, 70, 255), width=2)
        self.frame_layer = layer


def base_canvas():
    img = Image.new("RGB", (W, H), BG)
    # 아주 옅은 비네트: 가운데가 살짝 밝게
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse([W * 0.35, -H * 0.4, W * 1.25, H * 1.3], fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(260))
    white = Image.new("RGB", (W, H), (252, 252, 251))
    return Image.composite(white, img, glow)


def caption_layer(scene, idx, total, text, card=False):
    """왼쪽 글 영역 (장 번호 · 제목 · 현재 문장) 을 투명 레이어로"""
    L = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(L)
    if card:
        return L
    y = 300
    if scene.get("chapter"):
        d.text((TEXT_X, y), scene["chapter"], font=font("SemiBold", 30), fill=ACCENT + (255,))
        y += 52
    for line in wrap(d, scene["title"], font("ExtraBold", 78), TEXT_W):
        d.text((TEXT_X, y), line, font=font("ExtraBold", 78), fill=INK + (255,)); y += 96
    y += 22
    d.rounded_rectangle([TEXT_X, y, TEXT_X + 56, y + 5], radius=3, fill=INK + (255,))
    y += 46
    f = font("Medium", 38)
    for line in wrap(d, text, f, TEXT_W):
        d.text((TEXT_X, y), line, font=f, fill=INK2 + (255,)); y += 58
    # 아래: 진행 표시
    d.text((TEXT_X, H - 110), f"{SCRIPT['title']}", font=font("SemiBold", 24), fill=INK3 + (255,))
    bw = 300
    d.rounded_rectangle([TEXT_X, H - 72, TEXT_X + bw, H - 66], radius=3, fill=(225, 225, 222, 255))
    d.rounded_rectangle([TEXT_X, H - 72, TEXT_X + max(6, round(bw * idx / total)), H - 66], radius=3, fill=ACCENT + (255,))
    return L


def card_layer(scene, text):
    L = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(L)
    logo = Image.open(ROOT.parent / "art/icons/c_mark.png").convert("RGB").resize((150, 150), Image.LANCZOS)
    m = Image.new("L", (150, 150), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, 149, 149], radius=34, fill=255)
    L.paste(logo, ((W - 150) // 2, 250), m)
    tf = font("ExtraBold", 86)
    tw = d.textlength(scene["title"], font=tf)
    d.text(((W - tw) / 2, 445), scene["title"], font=tf, fill=INK + (255,))
    if scene["id"] == "intro":
        sf = font("Medium", 34); sw = d.textlength(SCRIPT["subtitle"], font=sf)
        d.text(((W - sw) / 2, 560), SCRIPT["subtitle"], font=sf, fill=INK3 + (255,))
    f = font("Medium", 40)
    y = 690
    for line in wrap(d, text, f, 1200):
        lw = d.textlength(line, font=f)
        d.text(((W - lw) / 2, y), line, font=f, fill=INK2 + (255,)); y += 60
    return L


def diagram_layer(scene, active: int, text: str):
    """한눈에 보기: 단계 카드가 한 줄로, 지금 단계만 강조. active = 지금 읽는 문장 번호"""
    L = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(L)
    tf = font("ExtraBold", 64)
    tw = d.textlength(scene["title"], font=tf)
    d.text(((W - tw) / 2, 170), scene["title"], font=tf, fill=INK + (255,))
    steps = scene["diagram"]
    n = len(steps)
    cw, ch, gap = 270, 230, 62
    x0 = (W - (n * cw + (n - 1) * gap)) / 2
    y0 = 360
    for i, st in enumerate(steps):
        x = x0 + i * (cw + gap)
        on, done = i == active, i < active
        if on:
            box, fg, sub, num_bg, num_fg = ACCENT, (255, 255, 255), (220, 230, 255), (255, 255, 255), ACCENT
        elif done:
            box, fg, sub, num_bg, num_fg = (255, 255, 255), INK, INK3, ACCENT, (255, 255, 255)
        else:
            box, fg, sub, num_bg, num_fg = (236, 236, 233), (170, 169, 165), (190, 189, 185), (222, 222, 219), (170, 169, 165)
        if on:   # 은은한 그림자
            sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(sh).rounded_rectangle([x, y0 + 18, x + cw, y0 + ch + 18], radius=30, fill=ACCENT + (90,))
            L.alpha_composite(sh.filter(ImageFilter.GaussianBlur(24)))
            d = ImageDraw.Draw(L)
        d.rounded_rectangle([x, y0, x + cw, y0 + ch], radius=30, fill=box + (255,),
                            outline=(225, 225, 222, 255) if done else None, width=2)
        d.ellipse([x + 28, y0 + 28, x + 76, y0 + 76], fill=num_bg + (255,))
        nf = font("Bold", 26); nw = d.textlength(str(i + 1), font=nf)
        d.text((x + 52 - nw / 2, y0 + 36), str(i + 1), font=nf, fill=num_fg + (255,))
        lf = font("ExtraBold", 44 if len(st["label"]) <= 4 else 36)
        d.text((x + 28, y0 + 100), st["label"], font=lf, fill=fg + (255,))
        d.text((x + 28, y0 + 160), st["sub"], font=font("Medium", 27), fill=sub + (255,))
        if i < n - 1:   # 화살표
            ax, ay = x + cw + 12, y0 + ch / 2
            col = (ACCENT if i < active else (205, 205, 201)) + (255,)
            d.line([ax, ay, ax + gap - 24, ay], fill=col, width=5)
            d.polygon([(ax + gap - 24, ay - 11), (ax + gap - 10, ay), (ax + gap - 24, ay + 11)], fill=col)
    # 지금 단계 예시 칩
    if 0 <= active < n and steps[active].get("eg"):
        eg = steps[active]["eg"]; ef = font("SemiBold", 28)
        ew = d.textlength(eg, font=ef) + 44
        cx = x0 + active * (cw + gap) + cw / 2
        d.rounded_rectangle([cx - ew / 2, y0 + ch + 30, cx + ew / 2, y0 + ch + 82], radius=26, fill=(255, 255, 255, 255), outline=(225, 225, 222, 255), width=2)
        d.text((cx - ew / 2 + 22, y0 + ch + 40), eg, font=ef, fill=INK2 + (255,))
    # 아래 자막
    f = font("Medium", 40); y = 790
    for line in wrap(d, text, f, 1300):
        lw = d.textlength(line, font=f)
        d.text(((W - lw) / 2, y), line, font=f, fill=INK2 + (255,)); y += 60
    return L


def ease(t): return 1 - (1 - min(1, max(0, t))) ** 3


def draw_touches(img: Image.Image, phone: Phone, events, t):
    """탭·길게 누르기·스와이프를 부드러운 원으로 표시"""
    ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for e in events:
        dt = t - e["t"]
        kind = e["type"]
        life = {"tap": 0.55, "press": 1.25, "swipe": 0.6}.get(kind)
        if life is None or dt < -0.12 or dt > life:
            continue
        x = phone.x + e["x"] * phone.sw
        y = phone.y + e["y"] * phone.sh
        if kind == "swipe":
            p = ease(dt / 0.45)
            x += e.get("dx", 0) * phone.sw * p
            y += e.get("dy", 0) * phone.sh * p
        if dt < 0:      # 누르기 직전: 손가락이 내려오는 느낌
            a = 1 + dt / 0.12; r = 30
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, int(120 * a)), outline=(0, 0, 0, int(60 * a)), width=2)
            continue
        hold = 0.8 if kind == "press" else 0.12
        if dt < hold:
            r = 26 if kind != "press" else 26 + 6 * math.sin(dt * 6)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 150), outline=(20, 20, 20, 90), width=2)
        else:
            p = ease((dt - hold) / (life - hold))
            r = 26 + 34 * p
            a = int(150 * (1 - p))
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, a // 2), outline=(20, 20, 20, int(90 * (1 - p))), width=2)
    img.alpha_composite(ov)


def probe_size(p: Path):
    out = subprocess.run([FFPROBE, "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0", str(p)],
                         capture_output=True, text=True).stdout.strip()
    w, h = out.split(",")[:2]
    return int(w), int(h)


def read_frames(src: Path, start: float, dur: float, pw, ph, speed: float = 1.0):
    """녹화에서 [start, start+dur] 구간을 30fps · 폰 크기로 꺼낸다 (speed배 빠르게)"""
    # 시뮬레이터 녹화는 화면이 바뀔 때만 프레임이 있다(VFR) → 먼저 30fps로 채운 뒤 자른다
    cmd = [FFMPEG, "-v", "error", "-i", str(src),
           "-vf", f"scale={pw}:{ph}:flags=lanczos,fps={FPS},trim=start={max(0, start):.3f}:duration={dur:.3f},setpts=(PTS-STARTPTS)/{speed:.4f},fps={FPS}",
           "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = pw * ph * 3
    while True:
        buf = proc.stdout.read(size)
        if len(buf) < size: break
        yield np.frombuffer(buf, np.uint8).reshape(ph, pw, 3)
    proc.wait()


def build_scene(scene, idx, total, canvas: Image.Image, out: Path):
    vp = voice_path(scene)
    if not vp.exists(): raise SystemExit(f"내레이션 없음: {scene['id']} — 먼저 make.py voice")
    alen = wav_len(vp) / SPEED          # 빨라진 내레이션 길이
    sents = sentences(scene["narration"])
    weights = [len(s) for s in sents]
    bounds, acc = [], LEAD
    for wgt in weights:
        seg = alen * wgt / sum(weights)
        bounds.append((acc, acc + seg)); acc += seg

    card = scene.get("card", False)
    events, seg_start, seg_len, phone, frames = [], 0.0, 0.0, None, None
    if not card:
        rec = BUILD / "rec"
        test = scene["test"]
        evs = [json.loads(l) for l in (rec / f"{test}.jsonl").read_text().splitlines() if l.strip()]
        rec0 = float((rec / f"{test}.recstart").read_text())
        st = next(e["t"] for e in evs if e["type"] == "start")
        en = next((e["t"] for e in evs if e["type"] == "end"), evs[-1]["t"])
        seg_start, seg_len = st - rec0, en - st
        # 화면 동작은 내레이션 안에 다 들어가도록 압축 (최소 SPEED배)
        vspeed = max(SPEED, seg_len / max(1.0, alen + TAIL * 0.5))
        events = [dict(e, t=(e["t"] - st) / vspeed + LEAD) for e in evs if e["type"] in ("tap", "press", "swipe")]
        sw, sh = probe_size(rec / f"{test}.mp4")
        phone = Phone(sw, sh)
        frames = read_frames(rec / f"{test}.mp4", seg_start, seg_len, phone.sw, phone.sh, vspeed)

    dur = alen + LEAD + TAIL
    n = math.ceil(dur * FPS)

    if scene.get("diagram"):
        layers = {i: diagram_layer(scene, i, s) for i, s in enumerate(sents)}
    else:
        layers = {i: (card_layer(scene, s) if card else caption_layer(scene, idx, total, s)) for i, s in enumerate(sents)}
    base = canvas.convert("RGBA")
    if phone: base.alpha_composite(phone.frame_layer)
    base_np = np.asarray(base.convert("RGB"), dtype=np.uint8)

    # 오디오는 미리 따로 만든다 (앞 여유만큼 지연 + 장면 길이까지 무음). 파이프 영상과 오디오 필터를
    # 한 ffmpeg에서 같이 돌리면 ffmpeg 7+ 스케줄러가 멈추는 문제가 있다.
    scene_wav = out.with_suffix(".wav")
    subprocess.run([FFMPEG, "-v", "error", "-y", "-i", str(vp), "-af", f"atempo={SPEED},adelay={int(LEAD*1000)}:all=1,apad=whole_dur={n / FPS:.3f}",
                    "-ar", "48000", "-ac", "2", "-t", f"{n / FPS:.3f}", str(scene_wav)], check=True)
    enc = subprocess.Popen([FFMPEG, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                            "-i", "-", "-i", str(scene_wav), "-map", "0:v", "-map", "1:a",
                            "-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
                            "-t", f"{n / FPS:.3f}", "-movflags", "+faststart", str(out)], stdin=subprocess.PIPE)
    last = None
    for i in range(n):
        t = i / FPS
        frame = base_np.copy()
        if phone:
            # 영상 앞 LEAD초는 첫 프레임을 보여 주고, 녹화가 끝나면 마지막 프레임 유지
            if t >= LEAD or last is None:
                nxt = next(frames, None)
                if nxt is not None: last = nxt
            if last is not None:
                region = frame[phone.y:phone.y + phone.sh, phone.x:phone.x + phone.sw].astype(np.float32)
                frame[phone.y:phone.y + phone.sh, phone.x:phone.x + phone.sw] = (last * phone.mask_np + region * (1 - phone.mask_np)).astype(np.uint8)
        img = Image.fromarray(frame).convert("RGBA")
        # 현재 문장 자막 (0.25초 페이드)
        cur = 0
        for k, (a, b) in enumerate(bounds):
            if t >= a - 0.05: cur = k
        lay = layers[cur]
        fade_in = min(1, max(0, (t - (bounds[cur][0] - 0.05)) / 0.25)) if cur > 0 else min(1, t / 0.35)
        if fade_in < 1:
            prev = layers[cur - 1] if cur > 0 else None
            if prev is not None: img.alpha_composite(Image.blend(Image.new("RGBA", (W, H)), prev, 1 - fade_in))
            img.alpha_composite(Image.blend(Image.new("RGBA", (W, H)), lay, fade_in))
        else:
            img.alpha_composite(lay)
        if phone: draw_touches(img, phone, events, t)
        # 장면 시작·끝 페이드 (배경색으로)
        edge = min(t / 0.3, (dur - t) / 0.3, 1)
        out_np = np.asarray(img.convert("RGB"))
        if edge < 1:
            out_np = (out_np.astype(np.float32) * edge + np.array(BG, np.float32) * (1 - edge)).astype(np.uint8)
        enc.stdin.write(out_np.tobytes())
    enc.stdin.close(); enc.wait()
    return dur


def _build_one(sid: str) -> str:
    """병렬 작업 단위 (프로세스마다 따로 실행)"""
    scenes = SCRIPT["scenes"]
    chapters = [s for s in scenes if not s.get("card")]
    s = next(x for x in scenes if x["id"] == sid)
    idx = chapters.index(s) + 1 if s in chapters else 0
    d = build_scene(s, idx, len(chapters), base_canvas(), BUILD / "scenes" / f"{sid}.mp4")
    return f"  ✓ {sid:10s} {d:5.1f}s"


def cmd_build(only, concat=True):
    """only: 이 장면만 다시 합성 (비우면 아직 없는 장면만). 장면들은 CPU 코어 수만큼 동시에 합성한다."""
    from concurrent.futures import ProcessPoolExecutor
    (BUILD / "scenes").mkdir(parents=True, exist_ok=True); OUT.mkdir(exist_ok=True)
    scenes = SCRIPT["scenes"]
    todo = [s["id"] for s in scenes if (s["id"] in only) or (not only and not (BUILD / "scenes" / f"{s['id']}.mp4").exists())]
    with ProcessPoolExecutor(max(1, min(4, (os.cpu_count() or 2) // 3))) as ex:
        for line in ex.map(_build_one, todo): print(line, flush=True)
    if not concat: return
    missing = [s["id"] for s in scenes if not (BUILD / "scenes" / f"{s['id']}.mp4").exists()]
    if missing: print("아직 없는 장면:", missing); return
    lst = BUILD / "scenes" / "list.txt"
    lst.write_text("".join(f"file '{(BUILD / 'scenes' / (s['id'] + '.mp4')).as_posix()}'\n" for s in scenes))
    final = OUT / "crew-tutorial.mp4"
    subprocess.run([FFMPEG, "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(lst), "-c", "copy", "-movflags", "+faststart", str(final)], check=True)
    # 챕터 목록 (유튜브 설명란에 그대로 붙여 넣기)
    t, lines = 0.0, []
    for s in scenes:
        d = float(subprocess.run([FFPROBE, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(BUILD / "scenes" / f"{s['id']}.mp4")],
                                 capture_output=True, text=True).stdout)
        lines.append(f"{int(t // 60)}:{int(t % 60):02d} {s['title'] if not s.get('card') or s['id'] == 'intro' else s['title']}")
        t += d
    (OUT / "chapters.txt").write_text("\n".join(lines), encoding="utf-8")
    print(f"→ {final}  ({int(t // 60)}분 {int(t % 60)}초)")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "all"
    if cmd in ("voice", "all"): cmd_voice()
    if cmd in ("fetch", "all"): cmd_fetch()
    if cmd in ("build", "all"): cmd_build(set(sys.argv[2:]))
    if cmd == "scenes": cmd_build(set(sys.argv[2:]), concat=False)   # 합치지 않고 장면만
