[🇨🇳 中文文档 / Chinese](README.zh-CN.md) · [Development](DEVELOPMENT.md)

# AdGuardHome LuCI Dashboard

**Standard AdGuard Home management panel for LuCI 2.0** | **LuCI 2.0 AdGuard Home Dashboard**
**v2.8.2**

A complete AdGuard Home management panel for OpenWrt / ImmortalWrt / iStoreOS.

---

## Install

### One-click install (recommended)

```sh
curl -fsSL https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/install.sh | sh
```

> Piping the script into `sh` (rather than `sh -c "$(curl …)"`) avoids the OS **per-argument length limit**: the old form passed the whole installer as a single command-line argument, and aborts *before running* as soon as the script grows past that limit. The prompts are read from the terminal, so the interactive steps are unaffected.

The install script runs in two steps:

1. **AdGuard Home core** — detects whether `/opt/AdGuardHome/AdGuardHome` is installed; if not, it calls the official script to auto-install. If already installed, you can choose to overwrite (auto-stops the running service) or skip.
2. **LuCI Dashboard** — downloads menu registration, Lua Controller, JS View, translations and `checksums.sha256` from GitHub into a temp dir, performs **sha256 content-fingerprint verification** (aborts immediately and prompts to switch proxy if a stale cached version is hit), then deploys to the corresponding system locations.

> Before overwriting, install.sh automatically backs up the existing panel files (including `manifest.json`) to `/root/agh_backup_dashboard_<ts>/` and generates `restore.sh` inside the backup dir. If the install fails or you want to roll back to the old panel, run `sh /root/agh_backup_dashboard_<ts>/restore.sh` (restores panel files only, does not touch the AGH core binary). A backup is only created when panel files already exist — i.e. a **fresh install produces no backup**, and what install.sh backs up is always an **upgrade**.

### Domestic acceleration / Proxy (two ways)

Two **semantically different** connection types are supported. They are **not interchangeable** — a mirror is a URL *prefix*, a full proxy is a `curl -x` target; using a proxy address as a prefix builds an invalid URL that always fails.

#### Way 1: Mirror prefix (default `gh-proxy.com`)

Wire form `mirror|<prefix>` — the default built-in mirror is `https://gh-proxy.com/` (`https://ghfast.top/` is the alternative). curl appends the original GitHub URL to the prefix, so the download URL looks like `https://gh-proxy.com/https://raw.githubusercontent.com/...`. **Mainland China only.**

The `curl` command that downloads `install.sh` and the `GITHUB_PROXY` spec handed to the installer must both use the same prefix:

```sh
curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/install.sh | GITHUB_PROXY=https://gh-proxy.com/ sh
```

> To use the alternative mirror, replace `gh-proxy.com` with `ghfast.top` in both places.

#### Way 2: Full proxy server (`curl -x`)

Wire form `proxy|<addr>`, e.g. `proxy|http://127.0.0.1:7890` or `proxy|socks5://127.0.0.1:1080`. curl uses `-x <addr>` and leaves the URL unchanged — **works in any region**. This must be a real HTTP/SOCKS forward proxy (CONNECT tunnel), **not** a GitHub URL-prefix mirror such as `gh-proxy.com` or `ghfast.top`; a prefix mirror behind `proxy|` fails every download. Quote the value so the shell does not interpret `|` as a pipe.

One-line install — `https_proxy` gets `install.sh` itself through the proxy, and `GITHUB_PROXY` configures all downloads inside the installer:

```sh
https_proxy=http://127.0.0.1:7890 curl -fsSL https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/install.sh | GITHUB_PROXY='proxy|http://127.0.0.1:7890' sh
```

> For a SOCKS5 proxy, replace `http://127.0.0.1:7890` in both places with `socks5://127.0.0.1:1080`.

Or in two steps (handy when re-running; if `install.sh` is already on the router, only the second line is needed):

```sh
curl -x http://127.0.0.1:7890 -fsSL https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/install.sh -o install.sh
GITHUB_PROXY='proxy|http://127.0.0.1:7890' sh install.sh
```

> **Never** put `gh-proxy.com` / `ghfast.top` behind `proxy|` or pass a bare `GITHUB_PROXY=gh-proxy.com` (a bare value without trailing `/` is parsed as a full proxy address). Use Way 1's `GITHUB_PROXY=https://gh-proxy.com/` instead. If `GITHUB_PROXY` is invalid or unreachable, the installer explains the mistake, ignores it, falls back to Direct and **still installs the panel** — if the core cannot be downloaded, install it afterwards from the dashboard (Services → AdGuard Home → Install core).

#### Built-in candidates and persistence

On startup the script auto-detects GitHub connectivity and tests each candidate, showing latency so you can pick a working one:

```
  #   connection              status
  ─────────────────────────────────────────
  1)  direct                  ✗ unavailable
  2)  gh-proxy.com            ✓ 450ms   [default, mainland China only]
  3)  ghfast.top              ✓ 320ms   [mainland China only]
  4)  Custom mirror URL       (prefix type)
  5)  Custom proxy server     (http://host:port | socks5://host:port)
```

`GITHUB_PROXY` accepts the same wire form and skips detection; a bare value ending in `/` is treated as a mirror (legacy compatibility), any other bare value as a full proxy address. Prefer explicit `mirror|` / `proxy|` to avoid ambiguity.

> **Region-aware**: the built-in mirrors only serve mainland China. When the router's egress IP is detected **outside mainland China**, `install.sh` skips them and offers only `Direct` + the two custom inputs; the dashboard hides the mirror rows as well. Both keep the **manual inputs available at all times**, and in the dashboard a previously selected **mirror** is automatically switched back to `Direct` (and stated in the banner) — so a hidden mirror can never keep breaking requests invisibly.

The selection is stored in `/etc/adguardhome-dashboard.proxy` in the wire form above (`proxy=mirror|https://gh-proxy.com/`), and the same format is used by `install.sh`, the dashboard and the generated upgrade scripts.

> **Scope**: both modes only govern this project's **GitHub** downloads (panel files, version checks, the official installer script, and the core upgrade's GitHub Releases fallback). A mirror prefix is a URL prefix for GitHub URLs, so it cannot help `static.adtidy.org`; neither mode exports system proxy environment variables, so the core's primary `AdGuardHome --update` (direct from `static.adtidy.org`) is unaffected by either mode.

### Install from a local clone

If you have cloned the project onto the router, running it from the project directory uses local files automatically (no network download needed):

```sh
cd /path/to/luci-app-adguardhome-dashboard
sh scripts/install.sh
```

> `install.sh` is idempotent for both install and update, and auto-cleans old version files.

### Offline install (release package)

Every release also publishes a self-contained tarball — `luci-app-adguardhome-dashboard-vX.Y.Z.tar.gz` — as an asset on the [Releases page](https://github.com/imonior/luci-app-adguardhome-dashboard/releases). Download it, extract it, and install **without any network access at all**:

```sh
# Get the tarball onto the router however suits you (scp, USB stick, ...), then:
tar xzf luci-app-adguardhome-dashboard-vX.Y.Z.tar.gz
cd luci-app-adguardhome-dashboard-vX.Y.Z
sh scripts/install.sh
```

The package carries an `OFFLINE_PACKAGE` marker, so `install.sh` detects it and skips the egress-IP probe, the connection test and every online version lookup. It deploys straight from `./files` and verifies each file against the bundled `checksums.sha256` — the same fingerprint check the online install performs.

Three things to know:

- The package bundles the **LuCI panel only**. The AdGuard Home core is never bundled — it is released on its own schedule, so it cannot be pinned into a package. To install the core offline, put the official tarball for your machine's architecture next to the package directory (the installer scans that folder and its parent):
  ```sh
  AdGuardHome_linux_arm64.tar.gz     # use the arch printed by `uname -m`
  ```
  The installer detects it, unpacks it into `/opt/AdGuardHome` and registers the service — still with zero network access. If the tarball is missing or its architecture does not match, only the panel is installed and the installer prints exactly which file to fetch. Get the tarball from the [AdGuard Home releases page](https://github.com/AdguardTeam/AdGuardHome/releases/latest).
- **Existing installations are never silently overwritten.** Both the AdGuard Home core and this panel are detected first, and in both online and offline runs you are asked whether to reinstall or keep the current version.
- The same offline behaviour can be forced on any checkout with `sh scripts/install.sh -l` (alias: `--local` / `--offline`).

To build the package yourself: `sh scripts/make_package.sh` (writes to `dist/`).

## Uninstall

```sh
curl -fsSL https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/uninstall.sh | sh
```

---

## Features

- **LuCI 2.0 standard architecture**: menu.json registration + JS View lifecycle management (not template rendering)
- **Backend RPC**: Lua Controller exposes 14 API endpoints, no ACL privilege escalation
- **Real-time status monitoring**: 5-second polling, live version/running state/PID/ports/proxy/panel version
- **Service console**: start/stop/restart/register system service, supports both init.d and binary modes
- **Layered log viewer**: stacked mode — top is the exec/upgrade log (EXEC_LOG), bottom appends AGH native log or system `logread` (latest 50/100 lines); supports manual refresh, 2-second auto-polling during upgrade, optional auto-refresh toggle (3s), and one-click clear of the middle-layer log
- **Core version management**: check update + one-click upgrade + force reinstall, with 2-second progress polling
- **Global proxy selection**: two **typed** connection kinds — **mirror** (`mirror|<prefix>`, a URL prefix, preset candidates labelled *mainland China only*) and **full proxy** (`proxy|<addr>`, `curl -x`, works anywhere, incl. `socks5://`) — each with its own custom input row, plus `Direct`; persisted immediately to `/etc/adguardhome-dashboard.proxy` on selection
- **Proxy latency test**: single-point / batch test of all candidates, each tested with its own type-aware invocation (mirror prefix vs `curl -x`), target matches the actual download domain (`raw.githubusercontent.com`)
- **Network egress / region detection**: on load the panel probes the router's public egress IP and region via public geo-IP services and shows the geolocation; when the region is **outside mainland China** the CN-only mirror rows are hidden, and a previously selected **mirror** is **automatically switched back to `Direct`** (persisted, and explicitly stated in the banner) so no hidden proxy keeps breaking requests. The two manual inputs (custom mirror / custom proxy server) and the `Direct` option always stay available; `install.sh` applies the same rule
- **Panel self-upgrade**: check panel version (reads `manifest.json`) → one-click upgrade (downloads 7 panel files including `manifest.json` and overwrites locally), no manual upload needed
- **Two-phase commit + auto rollback**: both core and panel upgrades use "download to temp dir + integrity check → backup + atomic mv overwrite"; any step failure auto-restores deployed files from backup
- **Integrity verification (two layers)**: ① type check — lmo magic `LMO\0` / lua contains `function` / js contains `view.extend` / po contains `msgid`, preventing empty files / 404 HTML / truncation; ② **sha256 content fingerprint**: both install and panel upgrade first download `checksums.sha256` and compare each panel file's sha256; any content inconsistent with the release manifest (especially stale proxy/CDN caches) is blocked and the upgrade aborts, avoiding a broken panel
- **Backup management**: lists all `/root/agh_backup_*` backup dirs (dashboard/core), showing type/timestamp/file count/size/contains-core/contains-restore.sh; supports one-click restore (only dashboard backups have restore.sh), shows restore command, and delete to free space
- **install self-backup**: install.sh auto-backs-up existing panel files (including `manifest.json`) + generates restore.sh, identical to the panel-upgrade backup mechanism
- **i18n support**: auto switch between Chinese and English based on LuCI system language (144 translations; every dictionary entry is referenced and every `T()` call has an entry)
- **Cross-platform**: OpenWrt / ImmortalWrt / iStoreOS

---

## Project Structure

```text
luci-app-adguardhome-dashboard/
├── scripts/
│   ├── install.sh        # install/update script (Part1: AGH core  Part2: Dashboard files + auto-backup + restore.sh)
│   └── uninstall.sh      # uninstall script
├── files/
│   ├── luci/
│   │   ├── menu.d/
│   │   │   └── luci-app-adguardhome-dashboard.json  # LuCI 2.0 menu registration
│   │   ├── acl.json      # rpcd access control
│   │   ├── controller/
│   │   │   └── adguardhome.lua  # backend Lua Controller (13 API endpoints)
│   │   └── i18n/
│   │       ├── adguardhome.po       # English translation source
│   │       ├── adguardhome.zh-cn.po # Chinese translation source
│   │       ├── adguardhome.lmo      # compiled English translation (LuCI binary format)
│   │       └── adguardhome.zh-cn.lmo# compiled Chinese translation
│   └── view/
│       └── dashboard.js  # LuCI 2.0 JS View (view.extend)
├── tools/
│   └── po2lmo.py         # .po → .lmo compiler (dev only, not deployed)
├── checksums.sha256      # release sha256 manifest (source of content fingerprint for install / panel upgrade)
├── manifest.json         # package manifest (panel self-upgrade version source)
├── README.md             # project docs (English, default)
└── README.zh-CN.md       # project docs (Chinese)
```

---

## API Endpoints

| Path | Method | Function |
|------|--------|----------|
| `/admin/services/adguardhome/status` | GET | get status (version/running/PID/ports/path/proxy/panel version) |
| `/admin/services/adguardhome/action` | POST | run action (start/stop/restart/install_service/install_core) |
| `/admin/services/adguardhome/set_proxy` | POST | persist the typed proxy spec immediately to `/etc/adguardhome-dashboard.proxy` (`mirror\|<prefix>` / `proxy\|<addr>` / empty = direct) |
| `/admin/services/adguardhome/proxy_test` | POST | test proxy latency with the type-aware invocation (mirror prefix vs `curl -x`; target: `raw.githubusercontent.com`) |
| `/admin/services/adguardhome/check_update` | POST | check latest AGH core version on GitHub (uses persisted proxy) |
| `/admin/services/adguardhome/upgrade` | POST | start AGH core upgrade (force=0 uses `--update` / force=1 uses install script `-r`) |
| `/admin/services/adguardhome/check_dashboard_update` | GET | check latest panel version (reads GitHub `manifest.json`) |
| `/admin/services/adguardhome/upgrade_dashboard` | POST | start panel self-upgrade (download 7 files incl. `manifest.json` and overwrite locally) |
| `/admin/services/adguardhome/log` | GET | get layered log (top EXEC_LOG + bottom AGH-native/logread + header summary) |
| `/admin/services/adguardhome/clear_log` | POST | clear middle-layer exec/upgrade log (EXEC_LOG) |
| `/admin/services/adguardhome/backups` | GET | list all `/root/agh_backup_*` backup dirs |
| `/admin/services/adguardhome/restore_backup` | POST | restore from a specified backup (runs `<dir>/restore.sh`) |
| `/admin/services/adguardhome/delete_backup` | POST | delete a specified backup dir |

---

## Upgrade Flow

> **Channel support**: This panel only upgrades AdGuard Home on the **stable (release)** channel. It cannot switch to or pull from the **beta / edge** channels — the core upgrade always targets the latest stable release. If you have manually installed a beta/edge build, upgrade via `AdGuardHome --update` directly or reinstall a stable build.

### AGH core upgrade (two-phase commit + auto rollback)

```
Phase 1: backup current binary → /root/agh_backup_core_<ts>/AdGuardHome
Phase 2: run upgrade
       ├─ force=1: multi-proxy download install.sh → stop service → sh install.sh -r
       ├─ force=0 + binary present: AdGuardHome --update
       └─ no binary: multi-proxy download install.sh → sh install.sh
Phase 3: integrity check (new binary exists + executable + can print version)
Phase 4: check failed → restore old binary from backup + restart service → write FAILED marker
Phase 5: restart service → write done marker
```

### Panel self-upgrade (two-phase commit + auto rollback)

```
Phase 1: download all 7 files to /tmp/agh_dash_new_<ts>/ + integrity check
       ├─ first download checksums.sha256 (content-fingerprint manifest, from GitHub main)
       ├─ compare each file's sha256 (pass only if consistent with release manifest; stale proxy cache is blocked)
       ├─ lmo: check trailing magic 4c4d6f00 (LMO\0)
       ├─ lua: check contains 'function' + 'list_backups'
       ├─ js:  check contains 'view.extend' + 'fetchBackups'
       └─ po:  check contains 'msgid'
       any failure → write FAILED marker + auto rollback → no target file touched
Phase 2: per-file backup + atomic mv overwrite
       any failure → restore deployed files from /root/agh_backup_dashboard_<ts>/ → write FAILED marker
Phase 2.5: generate restore.sh in backup dir (consistent with install.sh restore logic, restores 7 panel files incl. manifest.json)
Phase 3: clear LuCI cache + restart rpcd/uhttpd → write done marker
```

---

## Version Rollback

### In-panel downgrade is not supported

`check_dashboard_update` only prompts when the remote version on GitHub `main` is **newer** than the
installed one (`need_update = remote > local`). After the release source is rolled back, panels already
running the newer version simply show "up to date" — the upgrade flow never performs a downgrade.
Downgrading is a command-line operation only.

### Install any released version (works on the router directly)

Every tag has an auto-generated source archive on GitHub, which is itself a working installer package
(the archive mirrors the repo skeleton the installer expects):

```sh
cd /tmp
curl -fLO https://github.com/imonior/luci-app-adguardhome-dashboard/archive/refs/tags/v2.5.6.tar.gz
tar xzf v2.5.6.tar.gz
sh luci-app-adguardhome-dashboard-2.5.6/scripts/install.sh
# Detected local project files -> choose 1) Install using local files
```

- Replace `v2.5.6` with any released tag. Verify afterwards: `cat /usr/share/adguardhome-dashboard/manifest.json` should show the expected version.
- The archive download hits `codeload.github.com`; in mainland China prefix the URL with the default mirror (`https://gh-proxy.com/https://github.com/...`) or fetch it on another machine and `scp` it over.
- The AdGuard Home **core** is versioned independently of the panel — a panel rollback does not touch it.
- After a downgrade the panel will offer the newer version as an update again; just ignore it — nothing upgrades automatically.

### Rolling back the release itself

The release source is whatever sits on GitHub `main` (single source of truth = `manifest.json` there).
To retract a bad release, `git revert` the offending commits on `main` (avoid force-pushing): install.sh,
panel self-upgrade and `check_dashboard_update` immediately serve the previous version again, and
`checksums.sha256` reverts together with the code, so fingerprint checks stay consistent. Assets already
published under an existing tag are never overwritten or removed.

---

## Proxy Cache & Content Fingerprint

GitHub mirrors/CDNs (such as `gh-proxy.com`, `ghfast.top`) cache `raw.githubusercontent.com` content and often ignore the `?_cb=` timestamp parameter. If the cache holds an **older version missing some features**, install/upgrade silently installs a broken panel (this once caused the "Backup management" and "Clear log" buttons to disappear).

To fully guard against this, both install and panel upgrade use **two-layer verification**:

1. **sha256 content fingerprint (primary)**: first download `checksums.sha256` from GitHub main (records panel file sha256), then compare each downloaded file's sha256. Any content inconsistent with the release manifest (stale proxy cache, truncation, tampering) is **immediately aborted with a prompt to switch proxy** — a broken panel is never installed.
2. **Semantic feature (fallback)**: when `checksums.sha256` is unavailable (network etc.), degrade to keyword checks — `dashboard.js` must contain `fetchBackups`, `adguardhome.lua` must contain `list_backups`.

### Verify locally whether the deployed panel is up to date

```sh
# On the router: does the panel JS contain backup management? ( >0 means OK)
grep -c fetchBackups /www/luci-static/resources/view/adguardhome/dashboard.js

# In the repo: verify local files against the release manifest (all OK = matches release)
sha256sum -c checksums.sha256
```

### Hit an old version during install/upgrade?

The install log shows `sha256 mismatch` / `content verification failed` and prompts to switch proxy:

```sh
# Re-run with another proxy
curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/scripts/install.sh | GITHUB_PROXY=https://gh-proxy.com/ sh
# Or connect directly to raw.githubusercontent.com (bypass mirror cache)
curl -fsSL https://raw.githubusercontent.com/imonior/luci-app-adguardhome-dashboard/main/files/view/dashboard.js -o /www/luci-static/resources/view/adguardhome/dashboard.js
```

---

## Supply-chain integrity (mirror authenticity) / 供应链完整性（镜像真实性）

When you upgrade (or install) through a mirror (`mirror|…`), the files **and** `checksums.sha256` both come from that same mirror. The per-file sha256 check therefore proves **integrity** (no corruption, no truncated download) and blocks a **stale cached build** from a CDN — but it does **not** prove **authenticity**: a malicious mirror (or a man-in-the-middle) can serve a self-consistent `(files, checksums.sha256)` pair, and the hash comparison passes because the checksum list is itself fetched from the attacker.

**As of v2.6.13 the RSA release-signature check is removed.** It was added in v2.6.9 to close the self-referential-checksum gap, but on stock OpenWrt the `openssl` CLI misreports a perfectly valid signature as invalid (confirmed: the released files verify `Verified OK` off-router, yet a hard gate there bricked upgrades even after `openssl-util` was installed — directly violating the project rule "signature verification must never be a hard gate for upgrades"). Upgrade / install now use **per-file sha256 integrity only, exactly like 2.6.2** — which catches corruption and stale proxy caches, but cannot prove authenticity against a malicious mirror.

Mirrors are still a convenience, not a trust boundary: use a mirror you trust, or connect directly to `raw.githubusercontent.com`.

---

## Backup & Restore

### Two backup types

| Type | Created when | Path | Has restore.sh | Restores |
|------|------|------|:---:|------|
| dashboard | panel upgrade — via the panel's "Upgrade panel" button **or** install.sh (one-liner / offline package) run over an existing install | `/root/agh_backup_dashboard_<ts>` | ✓ | panel files (incl. manifest.json, core untouched) |
| core | AGH core upgrade | `/root/agh_backup_core_<ts>` | ✗ | old binary only (manual `cp`) |

> Dirs named `agh_backup_install_<ts>` are the legacy name for the same thing: install.sh only ever wrote a backup when panel files already existed (a fresh install has nothing to back up), so those are panel upgrades too and are listed as such. New backups always use the `dashboard` prefix. Hover a row's type in the panel to see its raw directory name.

### How to restore

**In-panel**: LuCI → Services → AdGuard Home → Backup management → find the backup → click "Restore" or "Command"

**Command line**:
```sh
# panel upgrade backups
sh /root/agh_backup_dashboard_<ts>/restore.sh

# core backup (manual)
/etc/init.d/AdGuardHome stop 2>/dev/null || /etc/init.d/adguardhome stop 2>/dev/null
cp /root/agh_backup_core_<ts>/AdGuardHome /opt/AdGuardHome/AdGuardHome
chmod 755 /opt/AdGuardHome/AdGuardHome
/etc/init.d/AdGuardHome start 2>/dev/null || /etc/init.d/adguardhome start 2>/dev/null
```

> Clean backups: click "Delete" in panel Backup management, or manually `rm -rf /root/agh_backup_*`

---

## Layered Log

```
┌─────────────────────────────────────────┐
│ === AdGuardHome status ===             │  ← header summary
│ AdGuard Home v0.107.52                 │
│ PID: 1234 (running)                    │
│ ========================...             │
│                                         │
│ === Exec/Upgrade log ===               │  ← middle layer EXEC_LOG
│ [output of upgrade/start/stop actions]  │
│                                         │
│ === System/Runtime log (latest) ===     │  ← runtime layer
│ [AGH native log tail -n 100]            │
│ or [logread -e AdGuardHome tail -n 50]  │
└─────────────────────────────────────────┘
```

**Operations**:
- "Refresh log" button: re-fetch latest content, auto-scroll to bottom
- "Clear log" button: clears EXEC_LOG (runtime log is managed by AGH/system and is unaffected)
- "Auto refresh" toggle: 3s interval auto-fetch (yields to upgrade polling while an upgrade is in progress)

---

## Requirements

- OpenWrt / ImmortalWrt / iStoreOS
- LuCI 2.0 (OpenWrt 21.02+)
- curl (built into most firmwares)
- At least 8MB free space

---

## Notes

- After install, open the dashboard at LuCI → **Services** → **AdGuard Home**
- Proxy persistence file: `/etc/adguardhome-dashboard.proxy` (holds the typed spec, e.g. `proxy=mirror|https://gh-proxy.com/` or `proxy=proxy|http://127.0.0.1:7890`)
- Exec/upgrade log: `/tmp/agh_exec.log` (EXEC_LOG, contains `done` / `FAILED` markers for frontend polling)
- Install log: `/etc/adguardhome-dashboard.log`
- Backup dirs: `/root/agh_backup_{dashboard,core}_<ts>` (kept by timestamp, cleanable in panel Backup management)

---

## Architecture

```
Browser JS View  ──HTTP──▸  Lua Controller  ──exec──▸  System commands
(view.extend)              (util.exec)               (pgrep/init.d/binary)
     │                          │
     │ 5s poll status           │ read persisted proxy
     │ 2s poll log (upgrading)  │ call GitHub raw / API
     │ 3s poll log (auto-refresh)│ write EXEC_LOG / backup dirs
     └──────────────────────────┘
```

---

**Release notes**: published on the [GitHub Releases page](https://github.com/imonior/luci-app-adguardhome-dashboard/releases); full history in [CHANGELOG.md](CHANGELOG.md) · [中文](CHANGELOG.zh-CN.md).

---

**MIT License** | Lightweight · Stable · Standard LuCI 2.0
