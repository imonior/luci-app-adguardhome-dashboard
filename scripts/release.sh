#!/bin/sh
# ─────────────────────────────────────────────────────────────────────────────
# Release orchestrator: run the full pre-push preflight check, then build the
# offline installer tarball (via scripts/make_package.sh).
#
# 发布编排器：先跑「推送前完整检查」，再构建离线安装包
# （构建本身委托给 scripts/make_package.sh）。
#
# Usage / 用法:
#   sh scripts/release.sh              # 1) preflight check  2) build package
#   sh scripts/release.sh --check      # preflight check only (CI 在构建前调用)
#   sh scripts/release.sh --no-package # 仅检查（同上）
#   sh scripts/release.sh --strict     # 把原本只是告警的项（脏工作树/未打 tag）也视为失败
#
# Exit code: number of mandatory check failures (0 = all pass).
# 退出码 = 强制检查失败数（0 表示全部通过）。
# ─────────────────────────────────────────────────────────────────────────────

CHECK_ONLY=0
STRICT=0
for a in "$@"; do
    case "$a" in
        --check|--no-package) CHECK_ONLY=1 ;;
        --strict) STRICT=1 ;;
        -h|--help) sed -n '3,22p' "$0"; exit 0 ;;
        *) echo "unknown arg: $a" >&2; exit 2 ;;
    esac
done

SCRIPT_PATH="$0"
ROOT="$(cd "$(dirname "$SCRIPT_PATH")/.." 2>/dev/null && pwd)"
if [ -z "$ROOT" ]; then echo "error: cannot resolve project root" >&2; exit 2; fi
cd "$ROOT" || { echo "error: cannot cd to $ROOT" >&2; exit 2; }

FAIL=0
WARN_COUNT=0

ok()   { printf '[OK]    %s\n' "$1"; }
warn() { printf '[WARN]  %s\n' "$1"; WARN_COUNT=$((WARN_COUNT+1)); }
fail() { printf '[FAIL]  %s\n' "$1"; FAIL=$((FAIL+1)); }
hdr()  { printf '\n=== %s ===\n' "$1"; }

have() { command -v "$1" >/dev/null 2>&1; }

# ── 1. version (single source of truth: manifest.json) ──
hdr "Version consistency / 版本一致性"
MANIFEST_VER=$(grep '"version"' manifest.json 2>/dev/null \
    | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
if [ -z "$MANIFEST_VER" ]; then
    fail "manifest.json: cannot read \"version\""
else
    ok "manifest.json version = $MANIFEST_VER"
fi

JS_VER=$(grep 'DASHBOARD_VIEW_VERSION = ' files/view/dashboard.js 2>/dev/null \
    | head -n1 | sed -n 's/.*"\([^"]*\)".*/\1/p')
if [ -n "$MANIFEST_VER" ] && [ "$JS_VER" != "$MANIFEST_VER" ]; then
    fail "dashboard.js DASHBOARD_VIEW_VERSION ($JS_VER) != manifest.json ($MANIFEST_VER)"
else
    ok "dashboard.js DASHBOARD_VIEW_VERSION = ${JS_VER:-<none>}"
fi

# README 顶部版本标记 `**vX.Y.Z**`（heading）。中英文两份都要有。
for rf in README.md README.zh-CN.md; do
    if [ ! -f "$rf" ]; then
        fail "$rf: missing"
        continue
    fi
    if [ -n "$MANIFEST_VER" ] && ! grep -qF "**v${MANIFEST_VER}**" "$rf"; then
        fail "$rf: top version marker **v${MANIFEST_VER}** not found"
    else
        ok "$rf: version marker present"
    fi
done

# ── 2. Release notes (bilingual, published on the GitHub Release page) / 双语发布说明 ──
# README 不承载 release 说明；发布说明维护在 CHANGELOG.md / CHANGELOG.zh-CN.md，
# 由 .github/workflows/release.yml 在打 tag 时发布到 Release 页面。
# Release notes live in CHANGELOG.md / CHANGELOG.zh-CN.md (not README.md) and are
# published to the GitHub Release page by .github/workflows/release.yml on tag push.
hdr "Release notes / 双语发布说明"
for rf in CHANGELOG.md CHANGELOG.zh-CN.md; do
    if [ ! -f "$rf" ]; then
        fail "$rf: missing (release notes source for the Release page)"
    elif [ -n "$MANIFEST_VER" ] && ! grep -qE "^-[[:space:]]*\*\*v${MANIFEST_VER}\*\*" "$rf"; then
        fail "$rf: no release-notes entry '- **v${MANIFEST_VER}**' found"
    else
        ok "$rf: release-notes entry present"
    fi
done

# ── 3. Code syntax / 代码语法 ──
hdr "Code syntax / 代码语法"
if [ -f scripts/install.sh ]; then
    if sh -n scripts/install.sh 2>/dev/null; then ok "install.sh: POSIX syntax OK"; else fail "install.sh: POSIX syntax error (sh -n)"; fi
else
    warn "scripts/install.sh missing — skipped"
fi
if [ -f scripts/make_package.sh ]; then
    if sh -n scripts/make_package.sh 2>/dev/null; then ok "make_package.sh: POSIX syntax OK"; else fail "make_package.sh: POSIX syntax error (sh -n)"; fi
fi
if [ -f scripts/uninstall.sh ]; then
    if sh -n scripts/uninstall.sh 2>/dev/null; then ok "uninstall.sh: POSIX syntax OK"; else fail "uninstall.sh: POSIX syntax error (sh -n)"; fi
fi

if [ -f files/view/dashboard.js ]; then
    if have node; then
        if node --check files/view/dashboard.js 2>/dev/null; then ok "dashboard.js: JS syntax OK (node --check)"; else fail "dashboard.js: JS syntax error (node --check)"; fi
    else
        # 缺工具 = 静默漏检。--strict 下视为失败，确保门禁不被降级绕过。
        # Missing tool means a silently skipped gate: fail under --strict.
        if [ "$STRICT" = 1 ]; then fail "node not found — cannot verify dashboard.js syntax (required under --strict)"; else warn "node not found — skipping dashboard.js syntax check"; fi
    fi
else
    warn "files/view/dashboard.js missing — skipped"
fi

if [ -f files/luci/controller/adguardhome.lua ]; then
    # 校验器探测：优先 `luac -p`，其次 `lua` 的 loadfile。
    # 兼容 brew 的 lua/luac 与 Ubuntu 的 lua5.4 / luac5.4（runner 上无版本无关名字）。
    # Checker discovery: prefer `luac -p`, fall back to `lua` loadfile; probes the
    # version-suffixed names too, since CI runners expose only lua5.4/luac5.4.
    LUAC_BIN=""
    for c in luac luac5.4 luac5.3 luac5.1; do
        have "$c" && { LUAC_BIN="$c"; break; }
    done
    LUA_BIN=""
    for c in lua lua5.4 lua5.3 lua5.1; do
        have "$c" && { LUA_BIN="$c"; break; }
    done
    if [ -n "$LUAC_BIN" ]; then
        if "$LUAC_BIN" -p files/luci/controller/adguardhome.lua 2>/dev/null; then ok "adguardhome.lua: Lua syntax OK ($LUAC_BIN -p)"; else fail "adguardhome.lua: Lua syntax error ($LUAC_BIN -p)"; fi
    elif [ -n "$LUA_BIN" ]; then
        if "$LUA_BIN" -e 'assert(loadfile("files/luci/controller/adguardhome.lua"))' 2>/dev/null; then ok "adguardhome.lua: Lua load OK ($LUA_BIN)"; else fail "adguardhome.lua: Lua load failed ($LUA_BIN)"; fi
    else
        # Lua 语法是本项目历史 P0 高发区，绝不能静默跳过。
        # Lua syntax is this project's historical P0 hotspot — never skip it silently.
        if [ "$STRICT" = 1 ]; then fail "no lua/luac found — cannot verify Lua syntax (install lua5.4; required under --strict)"; else warn "no lua/luac found — skipping Lua syntax check"; fi
    fi
else
    warn "files/luci/controller/adguardhome.lua missing — skipped"
fi

# ── 4. Content fingerprint / 内容指纹 ──
hdr "Content fingerprint / 内容指纹 (checksums.sha256)"
if [ -f checksums.sha256 ]; then
    if have sha256sum; then
        if sha256sum -c checksums.sha256 >/dev/null 2>&1; then ok "checksums.sha256 matches files/"; else fail "checksums.sha256 does NOT match files/ (run: sh scripts/make_package.sh after regenerating)"; fi
    else
        warn "sha256sum not found — cannot verify checksums"
    fi
else
    fail "checksums.sha256 missing"
fi

# ── 4b. release signature / 发布签名 ──
# 自 v2.6.13 起签名机器已移除（stock OpenWrt 上的 openssl 会把有效签名误报为无效，
# 把签名当硬门禁会卡死升级）。升级/安装现在只做逐文件 sha256 完整性校验（与 2.6.2 一致）。
# As of v2.6.13 the signature machinery is removed: a stock OpenWrt openssl misreports a valid
# signature as invalid, and gating on it bricked upgrades. Upgrade/install now use per-file sha256
# integrity only (matching 2.6.2). There is intentionally no checksums.sha256.sig requirement.
# ── 4b. release signature removed / 发布签名已移除 ──
if [ -f checksums.sha256.sig ]; then
    warn "checksums.sha256.sig present but no longer used — the release-signature feature was removed in v2.6.13; you can delete it"
else
    ok "no checksums.sha256.sig (expected — signature feature removed in v2.6.13)"
fi

# ── 5. i18n / 多语言（po ↔ lmo 同步、漏翻、JS 字典、双语 README 结构） ──
#
# 历史坑：备份管理的英文 .po 条目整段未翻译（英文界面直接显示中文），且改了 .po
# 忘记重编 .lmo（运行时只加载 .lmo，改 po 不生效）。这两类问题界面上看不出来、
# 语法/指纹检查也发现不了，所以必须有专门的一节。
#
# Historical pitfall: the "backup management" strings were left untranslated in the
# English .po (the English UI showed Chinese), and .po edits were shipped without
# recompiling .lmo (only the .lmo is loaded at runtime). Neither is visible in the UI
# nor caught by the syntax/fingerprint gates — hence a dedicated section.
hdr "i18n / 多语言"
if have python3 && [ -f tools/po2lmo.py ]; then
    if python3 - "$STRICT" <<'PY'
import re, sys, os, subprocess, tempfile

STRICT = len(sys.argv) > 1 and sys.argv[1] == "1"
fails = []
def OK(m):   print("[OK]    " + m)
def WARN(m): print("[WARN]  " + m)
def FAIL(m):
    fails.append(m); print("[FAIL]  " + m)

CJK = re.compile(r'[\u4e00-\u9fff]')

def unquote(s):
    s = s.strip()
    if s.startswith('"') and s.endswith('"'): s = s[1:-1]
    return s.replace('\\\\', '\x00').replace('\\"', '"').replace('\\n', '\n').replace('\x00', '\\')

def parse_po(path):
    """Parse a .po into {msgid: msgstr}; supports multi-line strings."""
    d, key, val, mode = {}, None, None, None
    with open(path, encoding='utf-8') as f:
        for line in f:
            s = line.strip()
            if s.startswith('msgid '):
                if key and val is not None: d[key] = val
                key, val, mode = unquote(s[6:]), None, 'id'
            elif s.startswith('msgstr '):
                val, mode = unquote(s[7:]), 'str'
            elif s.startswith('"') and mode:
                if mode == 'id': key += unquote(s)
                else: val += unquote(s)
            else:
                mode = None
    if key and val is not None: d[key] = val
    return d

EN_PO = 'files/luci/i18n/adguardhome.po'
ZH_PO = 'files/luci/i18n/adguardhome.zh-cn.po'
en = parse_po(EN_PO); zh = parse_po(ZH_PO)
OK("po entries: en=%d zh=%d" % (len(en), len(zh)))

only_en = [k for k in en if k not in zh]
only_zh = [k for k in zh if k not in en]
if only_en: FAIL("i18n: %d msgid(s) missing from zh-cn.po, e.g. %r" % (len(only_en), only_en[0]))
if only_zh: FAIL("i18n: %d msgid(s) only in zh-cn.po, e.g. %r" % (len(only_zh), only_zh[0]))
if not only_en and not only_zh: OK("po msgid sets are identical (en ↔ zh-cn)")

# 英文 .po 的译文仍含中文 = 英文界面会显示中文（漏翻）。专有名词/URL 除外不了，逐条看。
# An English msgstr containing CJK means the English UI shows Chinese (untranslated).
untranslated = [k for k, v in en.items() if k and CJK.search(v)]
if untranslated:
    FAIL("i18n: %d English msgstr(s) still Chinese, e.g. %r" % (len(untranslated), untranslated[0]))
    for k in untranslated[:5]: print("        ↳ %s" % k)
else:
    OK("en msgstr: no untranslated (Chinese) entries")

empty_zh = [k for k, v in zh.items() if k and not v]
if empty_zh: FAIL("i18n: %d empty zh-cn msgstr(s), e.g. %r" % (len(empty_zh), empty_zh[0]))
else: OK("zh-cn msgstr: no empty entries")

# .lmo 必须与 .po 编译结果字节一致（只加载 .lmo，改 po 不重编 = 改动根本不生效）
# The .lmo must be byte-identical to a fresh compile of its .po.
tmp = tempfile.mkdtemp()
for po, lmo in ((EN_PO, 'files/luci/i18n/adguardhome.lmo'),
                (ZH_PO, 'files/luci/i18n/adguardhome.zh-cn.lmo')):
    if not (os.path.exists(po) and os.path.exists(lmo)):
        FAIL("i18n: missing %s or %s" % (po, lmo)); continue
    data = open(lmo, 'rb').read()
    if data[-4:] != b'LMO\x00':
        FAIL("i18n: %s has a bad LMO magic footer" % lmo); continue
    out = os.path.join(tmp, os.path.basename(lmo))
    r = subprocess.run([sys.executable, 'tools/po2lmo.py', po, out], capture_output=True)
    if r.returncode != 0:
        FAIL("i18n: po2lmo failed for %s: %s" % (po, r.stderr.decode('utf-8', 'replace').strip())); continue
    if open(out, 'rb').read() != data:
        FAIL("i18n: %s is stale — recompile: python3 tools/po2lmo.py %s %s" % (lmo, po, lmo))
    else:
        OK("lmo matches po: %s" % os.path.basename(lmo))

# JS 侧兜底字典（英文界面走这里，不经过 .po）
# The client-side fallback dictionary (English UI goes through this, not the .po).
src = open('files/view/dashboard.js', encoding='utf-8').read()
m = re.search(r'var _EN = \{(.*?)\n\};', src, re.S)
if not m:
    FAIL("i18n: view JS fallback dictionary _EN not found")
else:
    entries = re.findall(r"'((?:[^'\\]|\\.)*)'\s*:\s*'((?:[^'\\]|\\.)*)'", m.group(1))
    d = dict(entries)
    bad = [k for k, v in d.items() if CJK.search(v)]
    if bad: FAIL("i18n: %d _EN value(s) still Chinese, e.g. %r" % (len(bad), bad[0]))
    else: OK("_EN dictionary: %d entries, none untranslated" % len(d))
    used = set(re.findall(r"\bT\(\s*'((?:[^'\\]|\\.)*)'\s*\)", src))
    missing = sorted(k for k in used if k not in d)
    if missing:
        FAIL("i18n: %d T() key(s) absent from _EN, e.g. %r" % (len(missing), missing[0]))
    else:
        OK("all %d T() keys are covered by _EN" % len(used))

# 两份 README 的章节结构（数量不同 = 漏章节）
# Both READMEs must expose the same section structure.
def heads(p):
    return [l.strip() for l in open(p, encoding='utf-8') if re.match(r'^#{1,3} ', l)]
he, hz = heads('README.md'), heads('README.zh-CN.md')
if len(he) != len(hz):
    FAIL("i18n: README section count differs (en=%d, zh=%d) — the zh-CN file is a full translation companion" % (len(he), len(hz)))
else:
    OK("README section structure matches (%d headings each)" % len(he))

sys.exit(1 if fails else 0)
PY
    then ok "i18n: all checks passed"
    else fail "i18n: check(s) failed — see the [FAIL] lines above"
    fi
else
    # 缺工具 = 静默漏检（历史 P0 高发区），--strict 下视为失败。
    # Missing tooling means a silently skipped gate — fail under --strict.
    if [ "$STRICT" = 1 ]; then fail "python3 or tools/po2lmo.py missing — cannot verify i18n (required under --strict)"; else warn "python3 or tools/po2lmo.py missing — skipping i18n checks"; fi
fi

# ── 6. changes_package sync / 本地测试目录同步 ──
hdr "changes_package sync / 本地测试目录同步"
if [ -d changes_package ]; then
    for f in files/luci/controller/adguardhome.lua:changes_package/adguardhome.lua \
             files/view/dashboard.js:changes_package/dashboard.js \
             manifest.json:changes_package/manifest.json \
             checksums.sha256:changes_package/checksums.sha256; do
        src="${f%%:*}"; dst="${f##*:}"
        if [ ! -f "$dst" ]; then fail "changes_package: $dst missing"; continue; fi
        if cmp -s "$src" "$dst" 2>/dev/null; then ok "changes_package: $(basename "$dst") byte-identical"; else fail "changes_package: $(basename "$dst") differs from $src (re-sync: cp $src $dst)"; fi
    done
else
    warn "changes_package/ not present (gitignored, local-only) — skipped"
fi

# ── 7. Git state (advisory unless --strict) / 仓库状态 ──
hdr "Git state / 仓库状态"
if have git && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    dirty=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
    if [ "$dirty" -gt 0 ]; then
        if [ "$STRICT" = 1 ]; then fail "working tree is dirty ($dirty changed file(s)) — commit before release"; else warn "working tree is dirty ($dirty changed file(s)) — commit before pushing"; fi
    else
        ok "working tree clean"
    fi
    tag=$(git describe --exact-match --tags 2>/dev/null || true)
    if [ -n "$tag" ]; then
        tver=$(printf '%s' "$tag" | sed -n 's/^v\(.*\)$/\1/p')
        if [ -n "$MANIFEST_VER" ] && [ "$tver" != "$MANIFEST_VER" ]; then
            fail "current tag $tag (v$tver) != manifest version $MANIFEST_VER"
        else
            ok "on tag $tag matching manifest version"
        fi
    else
        if [ "$STRICT" = 1 ]; then fail "not on a git tag — tag the release first"; else warn "not on a git tag (advisory; CI builds on tag push)"; fi
    fi
else
    warn "git not available / not a repo — skipped"
fi

# ── summary / 汇总 ──
hdr "Result / 结论"
if [ "$FAIL" -eq 0 ]; then
    printf 'PREFLIGHT PASSED (%s warning(s))\n' "$WARN_COUNT"
else
    printf 'PREFLIGHT FAILED: %s mandatory check(s) failed\n' "$FAIL"
fi

[ "$CHECK_ONLY" = 1 ] && { [ "$FAIL" -eq 0 ] && exit 0 || exit "$FAIL"; }

# ── build package / 构建压缩包 ──
if [ "$FAIL" -ne 0 ]; then
    printf '\nRefusing to build package with failing preflight checks.\n' >&2
    exit "$FAIL"
fi
hdr "Build package / 构建离线安装包"
if [ -f scripts/make_package.sh ]; then
    sh scripts/make_package.sh || exit $?
else
    fail "scripts/make_package.sh missing — cannot build"
    exit "$FAIL"
fi

printf '\nRelease artifacts ready in dist/. Push the tag to publish.\n' >&2
exit 0
