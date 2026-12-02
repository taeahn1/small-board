"""Sign in with Apple(웹)용 client secret(JWT) 만들기 — Supabase Apple 설정의 'Secret Key (for OAuth)'에 붙여 넣는다.
Apple 규정상 최대 6개월 유효 → 만료 전에 다시 실행해서 갱신.

  python scripts/apple-client-secret.py <AuthKey_XXXX.p8 경로> <KEY_ID>
결과는 화면에 출력하지 않고 ~/.smallboard-ci/apple_client_secret.txt 에 저장한다.
"""
import sys, time, pathlib, jwt

TEAM_ID = "4SC678LTNZ"
SERVICES_ID = "io.github.taeahn1.smallboard.web"

p8, key_id = sys.argv[1], sys.argv[2]
now = int(time.time())
token = jwt.encode(
    {"iss": TEAM_ID, "iat": now, "exp": now + 180 * 86400, "aud": "https://appleid.apple.com", "sub": SERVICES_ID},
    pathlib.Path(p8).read_text(), algorithm="ES256", headers={"kid": key_id},
)
out = pathlib.Path.home() / ".smallboard-ci" / "apple_client_secret.txt"
out.write_text(token)
print(f"저장: {out}  (만료: {time.strftime('%Y-%m-%d', time.localtime(now + 180 * 86400))})")
