"""Gemini TTS → WAV.  python tts.py out.wav "텍스트" [voice] [style]
API 키는 바탕화면 gemini_api_key.txt (KEY=값) 에서 읽는다. 저장소에는 절대 넣지 않는다."""
import base64, json, sys, urllib.request, urllib.error, wave, pathlib, os

KEY_FILE = pathlib.Path(os.environ.get("GEMINI_KEY_FILE", r"C:\Users\taeah\OneDrive\Desktop\gemini_api_key.txt"))
MODELS = ["gemini-2.5-pro-preview-tts", "gemini-2.5-flash-preview-tts"]

DEFAULT_STYLE = ("차분하고 따뜻한 한국어 앱 튜토리얼 내레이터처럼, 또박또박 자연스럽게, 살짝 미소 띤 톤으로 읽어 주세요. "
                 "광고처럼 과장하지 말고, 친구에게 앱을 보여 주듯 편안하게.")


def key() -> str:
    return KEY_FILE.read_text().strip().split("=", 1)[-1].strip()


def synth(text: str, out: str, voice: str = "Kore", style: str = DEFAULT_STYLE) -> str:
    body = {
        "contents": [{"parts": [{"text": f"{style}\n\n{text}"}]}],
        "generationConfig": {
            "responseModalities": ["AUDIO"],
            "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}},
        },
    }
    last = ""
    for model in MODELS:
        req = urllib.request.Request(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
            data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": key()})
        try:
            resp = json.load(urllib.request.urlopen(req, timeout=300))
        except urllib.error.HTTPError as e:
            last = f"{model}: {e.code} {e.read().decode()[:300]}"
            continue
        for c in resp.get("candidates", []):
            for p in c.get("content", {}).get("parts", []):
                if "inlineData" in p:
                    pcm = base64.b64decode(p["inlineData"]["data"])
                    with wave.open(out, "wb") as w:
                        w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000); w.writeframes(pcm)
                    return model
        last = f"{model}: no audio {json.dumps(resp)[:300]}"
    raise RuntimeError(last)


if __name__ == "__main__":
    out, text = sys.argv[1], sys.argv[2]
    voice = sys.argv[3] if len(sys.argv) > 3 else "Kore"
    print(synth(text, out, voice), "→", out)
