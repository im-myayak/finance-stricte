#!/usr/bin/env bash
# Scan MobSF (service local de la CI) d'un APK ; rapports mobsf-*.json.
# Échoue si le tableau de bord MobSF liste une faille « high ». Une
# exception assumée se documente dans docs/securite/audit-masvs-l2.md et
# s'ajoute à tool/mobsf_acceptes.txt (un titre exact par ligne).
set -euo pipefail
apk="$1"
# Facultatif : mapping R8, pour retrouver la classe d'origine d'un constat.
carte="${2:-}"
url="${MOBSF_URL:-http://localhost:8000}"
cle="${MOBSF_API_KEY:?}"
for _ in $(seq 60); do
  curl -sf "$url/api/v1/scans" -H "Authorization: $cle" >/dev/null && break
  sleep 5
done
empreinte=$(curl -sSf -F "file=@$apk" "$url/api/v1/upload" -H "Authorization: $cle" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["hash"])')
curl -sSf -X POST "$url/api/v1/scan" -H "Authorization: $cle" \
  --data-urlencode "hash=$empreinte" >/dev/null
curl -sSf -X POST "$url/api/v1/report_json" -H "Authorization: $cle" \
  --data-urlencode "hash=$empreinte" -o mobsf-rapport.json
curl -sSf -X POST "$url/api/v1/scorecard" -H "Authorization: $cle" \
  --data-urlencode "hash=$empreinte" -o mobsf-tableau.json
python3 - "$(dirname "$0")/mobsf_acceptes.txt" "$carte" <<'PY'
import json, re, sys
origines = {}
# Classes fusionnées par R8 : membres venus d'autres classes d'origine.
fusions = {}
if len(sys.argv) > 2 and sys.argv[2]:
    try:
        courante = None
        for l in open(sys.argv[2], encoding="utf-8"):
            m = re.match(r"^(\S+) -> (\S+):$", l.rstrip())
            if m:
                courante = m.group(2)
                origines[courante] = m.group(1)
                continue
            m = re.match(r"^\s+(?:\S+ )?([A-Za-z0-9_$.]+)\.[A-Za-z0-9_$<>]+[(:].* -> ", l)
            if courante and m and m.group(1) != origines[courante]:
                fusions.setdefault(courante, set()).add(m.group(1))
    except FileNotFoundError:
        pass
acceptes = set()
try:
    acceptes = {l.strip() for l in open(sys.argv[1], encoding="utf-8") if l.strip() and not l.startswith("#")}
except FileNotFoundError:
    pass
t = json.load(open("mobsf-tableau.json", encoding="utf-8"))
print("Score MobSF :", t.get("security_score"))
hautes = [f.get("title", "?") for f in t.get("high", [])]
for niveau in ("high", "warning"):
    for f in t.get(niveau, []):
        print(f"[{niveau}] {f.get('title')}")
# Fichiers en cause pour les constats « high » de l'analyse de code.
r = json.load(open("mobsf-rapport.json", encoding="utf-8"))
ca = r.get("code_analysis", {})
for cle, c in (ca.get("findings", ca) or {}).items():
    if not isinstance(c, dict) or c.get("metadata", {}).get("severity") != "high":
        continue
    print(f"  code high : {cle}")
    for f in list(c.get("files", {}))[:15]:
        nom = f.removesuffix(".java").replace("/", ".").removeprefix("defpackage.")
        print(f"    {f} = {origines.get(nom, '?')}")
        for o in sorted(fusions.get(nom, ()))[:20]:
            print(f"      + {o}")
nouvelles = [h for h in hautes if h not in acceptes]
if nouvelles:
    print("Failles high non acceptées :", *nouvelles, sep="\n  ", file=sys.stderr)
    sys.exit(1)
PY
