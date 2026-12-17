"""Same-origin static mirror for a small site.
usage: python -I mirror.py <start_url> <out_dir> [--dry-run] [--delay 0.5] [--max 800]
- follows only URLs on the start URL's host
- discovers links in HTML (src/href/srcset, inline import), JS/MJS (import/export from, import(), fetch(), new URL(), worker), CSS (url(), @import), JSON/webmanifest string paths
- never executes downloaded content; writes files under out_dir mirroring URL paths
"""
import json, os, re, sys, time, urllib.parse, urllib.request, hashlib

args = [a for a in sys.argv[1:] if not a.startswith("--")]
flags = sys.argv[1:]
START, OUT = args[0], args[1]
DRY = "--dry-run" in flags
DELAY = float(flags[flags.index("--delay") + 1]) if "--delay" in flags else 0.5
MAXN = int(flags[flags.index("--max") + 1]) if "--max" in flags else 800
UA = {"User-Agent": "Mozilla/5.0 (compatible; personal-site-backup/1.0)"}
host = urllib.parse.urlsplit(START).netloc

TEXT_EXT = (".html", ".htm", ".js", ".mjs", ".cjs", ".css", ".json", ".webmanifest", ".svg", ".txt", ".md", ".xml", ".glsl", ".frag", ".vert", ".wgsl")
LINK_PATTERNS = [
    r'(?:src|href|data-src|poster|data)\s*=\s*["\']([^"\'#?][^"\']*)["\']',
    r'srcset\s*=\s*["\']([^"\']+)["\']',
    r'\bimport\s+(?:[\w*{}\s,$]+\s+from\s+)?["\']([^"\']+)["\']',
    r'\bexport\s+[\w*{}\s,$]+\s+from\s+["\']([^"\']+)["\']',
    r'\bimport\s*\(\s*["\']([^"\']+)["\']\s*\)',
    r'new\s+URL\s*\(\s*["\']([^"\']+)["\']\s*,\s*import\.meta\.url',
    r'new\s+(?:Shared)?Worker\s*\(\s*["\']([^"\']+)["\']',
    r'url\(\s*["\']?([^"\')]+)["\']?\s*\)',
    r'@import\s+["\']([^"\']+)["\']',
    r'["\']((?:\.{0,2}/)?[\w\-./]+\.(?:json|js|mjs|css|svg|png|jpg|jpeg|gif|webp|ico|wasm|glsl|frag|vert|wgsl|html|woff2?|ttf|otf|mp3|wav|ogg|txt|md))["\']',
]
FETCH_PATTERN = r'\bfetch\s*\(\s*["\'`]([^"\'`$]+)["\'`]'

def norm(base, ref):
    ref = ref.strip()
    if not ref or ref.startswith(("data:", "blob:", "javascript:", "mailto:", "tel:", "#", "about:")):
        return None
    u = urllib.parse.urljoin(base, ref)
    p = urllib.parse.urlsplit(u)
    if p.scheme not in ("http", "https") or p.netloc != host:
        return None
    path = p.path or "/"
    if path.endswith("/"):
        path += "index.html"   # "/" 和 "index.html" 是同一个文件，避免抓两次
    return urllib.parse.urlunsplit((p.scheme, p.netloc, path, "", ""))

def local_path(u):
    p = urllib.parse.unquote(urllib.parse.urlsplit(u).path)
    if p.endswith("/"):
        p += "index.html"
    rel = p.lstrip("/")
    full = os.path.normpath(os.path.join(OUT, rel))
    if not full.startswith(os.path.normpath(OUT)):
        raise ValueError("path escapes out dir: " + u)
    return rel, full

def get(u, tries=3):
    last = None
    for k in range(tries):
        try:
            req = urllib.request.Request(u, headers=UA)
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.status, r.headers.get("Content-Type", ""), r.read()
        except urllib.error.HTTPError as e:
            return e.code, e.headers.get("Content-Type", "") if e.headers else "", b""
        except Exception as e:
            last = e
            time.sleep(2 + 2 * k)
    return -1, str(last), b""

queue, seen, results = [norm(START, START)], set(), []
while queue and len(seen) < MAXN:
    u = queue.pop(0)
    if u in seen:
        continue
    seen.add(u)
    status, ctype, body = get(u)
    rel, full = local_path(u)
    results.append({"url": u, "status": status, "type": ctype.split(";")[0], "bytes": len(body), "file": rel,
                    "sha256": hashlib.sha256(body).hexdigest() if status == 200 else ""})
    print(f"{status} {len(body):>8} {ctype.split(';')[0]:24s} {rel}", flush=True)
    if status != 200:
        continue
    if not DRY:
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb") as f:
            f.write(body)
    is_text = rel.lower().endswith(TEXT_EXT) or ctype.startswith(("text/", "application/javascript", "application/json", "image/svg"))
    if is_text:
        txt = body.decode("utf-8", "replace")
        for m in re.finditer(FETCH_PATTERN, txt):
            n = norm(START, m.group(1))          # fetch() 的相对路径相对页面解析
            if n and n not in seen and n not in queue:
                queue.append(n)
        for pat in LINK_PATTERNS:
            for m in re.finditer(pat, txt):
                val = m.group(1)
                refs = [x.strip().split(" ")[0] for x in val.split(",")] if "srcset" in pat else [val]
                for r in refs:
                    n = norm(u, r)
                    if n and n not in seen and n not in queue:
                        queue.append(n)
    time.sleep(DELAY)

ok = [r for r in results if r["status"] == 200]
print(f"\n== {len(ok)} ok / {len(results)} requested, {sum(r['bytes'] for r in ok)/1024:.1f} KiB total; queue left {len(queue)}")
bad = [r for r in results if r["status"] != 200]
for r in bad:
    print("   not-ok:", r["status"], r["url"])
if not DRY:
    with open(os.path.join(OUT, "_mirror_manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"start": START, "fetched_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "files": results}, f, ensure_ascii=False, indent=1)
