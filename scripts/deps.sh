#!/bin/sh
# deps.sh — regenerate DEPS.md, the project's dependency inventory.
#
# Usage:
#   scripts/deps.sh            rewrite DEPS.md from the manifests in this repo
#   scripts/deps.sh --check    exit 1 if DEPS.md is missing or out of date
#   scripts/deps.sh --stdout   print what DEPS.md would contain, change nothing
#   scripts/deps.sh --scan     check the lockfiles for known vulnerabilities
#                              (osv-scanner; falls back to npm audit / pip-audit)
#
# DEPS.md is GENERATED: the manifests and lockfiles are the source of truth, and
# a hand-maintained list would drift from them within a week. Everything above
# the `## Notes` heading is rewritten on every run; the Notes section (why a
# version is pinned, an accepted risk, an upgrade blocked on something) is
# hand-written and preserved verbatim.
#
# It lists DIRECT dependencies only — what this project chose and would have to
# bump. Transitive ones stay in the lockfiles, which is what --scan reads.
#
# Reads tracked files only (git ls-files) so node_modules/.venv never count.
# Fleet-identical: distributed via bootstrap.sh's GATE_FILES / --sync-tooling.
set -eu

MODE="write"
case "${1:-}" in
  --check)  MODE="check" ;;
  --stdout) MODE="stdout" ;;
  --scan)   MODE="scan" ;;
  -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
  "") ;;
  *) echo "deps.sh: unknown option '$1' (try --help)" >&2; exit 2 ;;
esac

ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$ROOT"

if [ "$MODE" = "scan" ]; then
  if command -v osv-scanner >/dev/null 2>&1; then
    # osv-scanner exits 1 when it finds vulnerabilities, 128 when there is
    # nothing to scan — pass the first through, treat the second as clean.
    set +e
    osv-scanner scan source -r .; rc=$?
    set -e
    [ "$rc" = 128 ] && { echo "deps.sh: no lockfiles to scan."; exit 0; }
    exit "$rc"
  fi
  echo "deps.sh: osv-scanner not installed — falling back to per-ecosystem audits." >&2
  echo "         (install: sudo pacman -S osv-scanner  |  brew install osv-scanner)" >&2
  rc=0
  for lock in $(git ls-files '*package-lock.json' | grep -v node_modules/); do
    echo "== npm audit: $lock"
    (cd "$(dirname "$lock")" && npm audit --omit=dev) || rc=1
  done
  if command -v pip-audit >/dev/null 2>&1; then
    for req in $(git ls-files '*requirements*.txt'); do
      echo "== pip-audit: $req"; pip-audit -r "$req" || rc=1
    done
  fi
  exit "$rc"
fi

NEW=$(python3 - <<'PY'
import json, os, re, subprocess, sys
try:
    import tomllib
except ImportError:  # python < 3.11
    tomllib = None

def tracked():
    try:
        out = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout
        files = out.splitlines()
    except Exception:
        files = []
        for d, dirs, fs in os.walk("."):
            dirs[:] = [x for x in dirs if x not in ("node_modules", ".venv", "venv", ".git", "vendor", "target")]
            files += [os.path.relpath(os.path.join(d, f)) for f in fs]
    skip = ("node_modules/", ".venv/", "venv/", "vendor/", "site-packages/")
    return sorted(f for f in files if not any(s in f for s in skip) and os.path.isfile(f))

FILES = tracked()
def named(*names):
    return [f for f in FILES if os.path.basename(f) in names]

# Frameworks and core libraries — the ones whose advisories matter most and whose
# upgrades are the most work. Flagged so a reader (or Claude) triages them first.
CORE = {
    "npm": {"react", "react-dom", "next", "vue", "nuxt", "svelte", "@sveltejs/kit", "angular", "@angular/core",
            "express", "fastify", "koa", "@nestjs/core", "hono", "vite", "webpack", "electron", "typescript",
            "axios", "socket.io", "prisma", "@prisma/client", "pg", "mysql2", "mongoose", "sequelize",
            "jsonwebtoken", "passport", "ws", "tailwindcss", "astro", "remix", "@remix-run/node"},
    "pypi": {"django", "flask", "fastapi", "starlette", "uvicorn", "gunicorn", "sqlalchemy", "pydantic",
             "requests", "httpx", "aiohttp", "celery", "psycopg2", "psycopg2-binary", "psycopg", "asyncpg",
             "jinja2", "werkzeug", "pyjwt", "cryptography", "pillow", "numpy", "pandas", "torch",
             "transformers", "anthropic", "openai", "mcp", "fastmcp", "langchain", "redis", "boto3", "pyyaml"},
    "crates.io": {"tokio", "axum", "actix-web", "hyper", "reqwest", "serde", "sqlx", "diesel", "rustls", "openssl", "tauri"},
    "go": {"github.com/gin-gonic/gin", "github.com/labstack/echo/v4", "github.com/gofiber/fiber/v2",
           "golang.org/x/crypto", "golang.org/x/net", "google.golang.org/grpc", "github.com/jackc/pgx/v5"},
}

rows = []      # (ecosystem, name, spec, resolved, manifest, scope)
locks = []
images = []    # (image, source)

def norm_py(n):
    return re.sub(r"[-_.]+", "-", n).lower()

# ---- npm ---------------------------------------------------------------
for pj in named("package.json"):
    try:
        data = json.load(open(pj))
    except Exception:
        continue
    d = os.path.dirname(pj)
    lockp = os.path.join(d, "package-lock.json")
    resolved = {}
    if os.path.isfile(lockp):
        locks.append(lockp)
        try:
            lk = json.load(open(lockp))
            for k, v in (lk.get("packages") or {}).items():
                if k.startswith("node_modules/") and "/node_modules/" not in k[len("node_modules/"):]:
                    resolved[k[len("node_modules/"):]] = v.get("version", "")
            for k, v in (lk.get("dependencies") or {}).items():
                resolved.setdefault(k, v.get("version", ""))
        except Exception:
            pass
    for scope, key in (("prod", "dependencies"), ("dev", "devDependencies"), ("peer", "peerDependencies")):
        for n, spec in sorted((data.get(key) or {}).items()):
            rows.append(("npm", n, str(spec), resolved.get(n, ""), pj, scope))
for lk in named("pnpm-lock.yaml", "yarn.lock", "bun.lockb", "bun.lock"):
    locks.append(lk)

# ---- Python ------------------------------------------------------------
REQ = re.compile(r"^\s*([A-Za-z0-9][A-Za-z0-9._-]*)\s*(\[[^\]]*\])?\s*([<>=!~^][^;#]*)?")
py_resolved = {}
for lk in named("uv.lock", "poetry.lock"):
    locks.append(lk)
    if tomllib:
        try:
            for p in tomllib.load(open(lk, "rb")).get("package", []):
                py_resolved.setdefault(os.path.dirname(lk), {})[norm_py(p["name"])] = p.get("version", "")
        except Exception:
            pass
for lk in named("Pipfile.lock"):
    locks.append(lk)

def add_py(n, spec, manifest, scope):
    pin = spec.strip()[2:].strip() if spec.strip().startswith("==") else ""
    res = py_resolved.get(os.path.dirname(manifest), {}).get(norm_py(n), pin)
    rows.append(("pypi", norm_py(n), spec.strip() or "*", res, manifest, scope))

def req_lines(path):
    for line in open(path, errors="replace"):
        line = line.split("#", 1)[0].strip().rstrip("\\").strip()
        if not line or line.startswith(("-", "git+", "http")):
            continue
        m = REQ.match(line)
        if m:
            yield m.group(1), (m.group(3) or "").strip()

# A requirements.txt with a sibling requirements.in is pip-compile OUTPUT: a
# lockfile of the whole tree. The .in holds the direct deps; the .txt only
# supplies resolved versions. Listing the .txt as direct would bury the 5
# packages the project chose under 60 it merely inherited.
reqs = [f for f in FILES if re.search(r"(^|/)requirements[^/]*\.(txt|in)$", f)]
compiled = {f for f in reqs if f.endswith(".txt") and f[:-4] + ".in" in reqs}
for txt in compiled:
    py_resolved.setdefault(os.path.dirname(txt), {}).update(
        {norm_py(n): s[2:].strip() for n, s in req_lines(txt) if s.startswith("==")})
for req in reqs:
    if req.endswith(".txt"):
        locks.append(req)
    if req in compiled:
        continue
    scope = "dev" if re.search(r"dev|test|lint", os.path.basename(req)) else "prod"
    for n, spec in req_lines(req):
        add_py(n, spec, req, scope)

if tomllib:
    for pp in named("pyproject.toml"):
        try:
            t = tomllib.load(open(pp, "rb"))
        except Exception:
            continue
        proj = t.get("project") or {}
        for dep in proj.get("dependencies") or []:
            m = REQ.match(dep)
            if m: add_py(m.group(1), m.group(3) or "", pp, "prod")
        for grp, deps in (proj.get("optional-dependencies") or {}).items():
            for dep in deps:
                m = REQ.match(dep)
                if m: add_py(m.group(1), m.group(3) or "", pp, f"extra:{grp}")
        for grp, deps in (t.get("dependency-groups") or {}).items():
            for dep in deps:
                if isinstance(dep, str):
                    m = REQ.match(dep)
                    if m: add_py(m.group(1), m.group(3) or "", pp, grp)
        poetry = (t.get("tool") or {}).get("poetry") or {}
        for n, spec in (poetry.get("dependencies") or {}).items():
            if n.lower() == "python": continue
            add_py(n, spec if isinstance(spec, str) else (spec.get("version", "") if isinstance(spec, dict) else ""), pp, "prod")

# ---- Rust --------------------------------------------------------------
if tomllib:
    for ct in named("Cargo.toml"):
        try:
            t = tomllib.load(open(ct, "rb"))
        except Exception:
            continue
        resolved = {}
        lockp = os.path.join(os.path.dirname(ct), "Cargo.lock")
        if not os.path.isfile(lockp) and os.path.isfile("Cargo.lock"):
            lockp = "Cargo.lock"
        if os.path.isfile(lockp):
            if lockp not in locks: locks.append(lockp)
            try:
                for p in tomllib.load(open(lockp, "rb")).get("package", []):
                    resolved.setdefault(p["name"], p.get("version", ""))
            except Exception:
                pass
        for scope, key in (("prod", "dependencies"), ("dev", "dev-dependencies"), ("build", "build-dependencies")):
            for n, spec in sorted((t.get(key) or {}).items()):
                v = spec if isinstance(spec, str) else (spec.get("version", "path/git") if isinstance(spec, dict) else "")
                rows.append(("crates.io", n, v, resolved.get(n, ""), ct, scope))

# ---- Go ----------------------------------------------------------------
for gm in named("go.mod"):
    if os.path.isfile(os.path.join(os.path.dirname(gm), "go.sum")):
        locks.append(os.path.join(os.path.dirname(gm), "go.sum"))
    block = False
    for line in open(gm):
        s = line.split("//", 1)[0].strip()
        indirect = "// indirect" in line
        if s.startswith("require ("):
            block = True; continue
        if block and s == ")":
            block = False; continue
        parts = s.split()
        if block and len(parts) >= 2 and not indirect:
            rows.append(("go", parts[0], parts[1], parts[1], gm, "prod"))
        elif s.startswith("require ") and len(parts) >= 3 and not indirect:
            rows.append(("go", parts[1], parts[2], parts[2], gm, "prod"))

# ---- Container images --------------------------------------------------
for df in [f for f in FILES if re.search(r"(^|/)([^/]*\.)?Dockerfile([.-][^/]*)?$|(^|/)Containerfile$", f)]:
    stages = set()
    for line in open(df, errors="replace"):
        m = re.match(r"^\s*FROM\s+(?:--platform=\S+\s+)?(\S+)(?:\s+AS\s+(\S+))?", line, re.I)
        if m:
            img = m.group(1)
            if img.lower() not in stages and img != "scratch" and "$" not in img:
                images.append((img, df))
            if m.group(2): stages.add(m.group(2).lower())
for cf in [f for f in FILES if re.search(r"(^|/)(docker-)?compose[^/]*\.ya?ml$", f)]:
    for line in open(cf, errors="replace"):
        m = re.match(r"^\s*image:\s*['\"]?([^'\"\s#]+)", line)
        if m and "$" not in m.group(1):
            images.append((m.group(1), cf))

# ---- Render ------------------------------------------------------------
out = []
w = out.append
w("# DEPS.md — Dependency Inventory")
w("")
w("> **Generated by `scripts/deps.sh` — do not edit above `## Notes`.** Regenerate after")
w("> any dependency change (`/end-session` does it; the pre-push gate warns when stale).")
w("> Lists **direct** dependencies; transitive ones live in the lockfiles below, which is")
w("> what `scripts/deps.sh --scan` checks against the OSV vulnerability database.")
w("> ★ = core framework/library: triage its advisories first, budget its upgrades.")
w("")

core = {}
for e, n, s, r, m, sc in rows:
    if n.lower() in CORE.get(e, set()):
        vs = core.setdefault((e, n), set())
        vs.add(r or s)
core_rows = [(e, n, "/".join(sorted(v))) for (e, n), v in sorted(core.items())]
w("## Summary")
w("")
by_eco = {}
for r in rows: by_eco.setdefault(r[0], set()).add(r[1])
if not rows and not images:
    w("No dependency manifests found in this repository.")
else:
    w("| Ecosystem | Direct deps | Manifests |")
    w("|-----------|-------------|-----------|")
    for e in sorted(by_eco):
        mans = sorted({r[4] for r in rows if r[0] == e})
        w(f"| {e} | {len(by_eco[e])} | {', '.join('`'+m+'`' for m in mans)} |")
    if images:
        w(f"| container images | {len({i for i, _ in images})} | {', '.join(sorted({'`'+s+'`' for _, s in images}))} |")
w("")
if core_rows:
    w("**Core:** " + ", ".join(f"{n} {v}".strip() for e, n, v in core_rows))
    w("")

w("## Lockfiles")
w("")
uniq_locks = sorted(set(locks))
if uniq_locks:
    for l in uniq_locks: w(f"- `{l}`")
else:
    w("None — versions are unpinned, so a scan cannot tell what is actually installed.")
w("")

for e, title in (("npm", "npm"), ("pypi", "Python (PyPI)"), ("crates.io", "Rust (crates.io)"), ("go", "Go modules")):
    er = [r for r in rows if r[0] == e]
    if not er: continue
    w(f"## {title}")
    w("")
    w("| Package | Requested | Resolved | Scope | Manifest |")
    w("|---------|-----------|----------|-------|----------|")
    for _, n, s, r, m, sc in sorted(set(er), key=lambda x: (x[4], x[5] != "prod", x[1].lower())):
        star = " ★" if n.lower() in CORE[e] else ""
        s = s.replace("|", "\\|")
        w(f"| {n}{star} | {s} | {r or '—'} | {sc} | `{m}` |")
    w("")

if images:
    w("## Container base images")
    w("")
    w("| Image | Source |")
    w("|-------|--------|")
    for img, src in sorted(set(images)):
        tag = img.split("@")[0].rsplit("/", 1)[-1]
        warn = "" if (":" in tag or "@" in img) and not tag.endswith(":latest") else " ⚠ unpinned"
        w(f"| `{img}`{warn} | `{src}` |")
    w("")

sys.stdout.write("\n".join(out))
PY
)

# Preserve the hand-written Notes section (from its heading to EOF).
NOTES_DEFAULT='## Notes

<!-- Hand-written; preserved by scripts/deps.sh. Record why a version is pinned,
     accepted risks (advisory ID + reason + review date), and blocked upgrades. -->'
if [ -f DEPS.md ] && grep -q '^## Notes' DEPS.md; then
  NOTES=$(sed -n '/^## Notes/,$p' DEPS.md)
else
  NOTES="$NOTES_DEFAULT"
fi
CONTENT=$(printf '%s\n\n%s\n' "$NEW" "$NOTES")

case "$MODE" in
  stdout) printf '%s\n' "$CONTENT" ;;
  check)
    if [ ! -f DEPS.md ]; then echo "deps.sh: DEPS.md missing — run scripts/deps.sh" >&2; exit 1; fi
    if [ "$(cat DEPS.md)" != "$CONTENT" ]; then
      echo "deps.sh: DEPS.md is out of date with the manifests — run scripts/deps.sh" >&2; exit 1
    fi
    echo "deps.sh: DEPS.md is current." ;;
  write)
    printf '%s\n' "$CONTENT" > DEPS.md
    echo "deps.sh: wrote DEPS.md" ;;
esac
