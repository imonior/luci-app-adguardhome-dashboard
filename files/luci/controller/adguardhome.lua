module("luci.controller.adguardhome", package.seeall)

local util = require "luci.util"
local fs = require "nixio.fs"
local http = require "luci.http"
-- nixio 仅用于取 PID 以生成唯一 runner 路径；取不到就降级为时间戳，绝不因此中断 / nixio is used
-- only to obtain the PID for unique runner paths; a failure degrades to timestamps, never aborts.
local ok_nixio, nixio = pcall(require, "nixio")
if not ok_nixio then nixio = nil end

local BIN_PATHS = {
    "/opt/AdGuardHome/AdGuardHome",
    "/usr/bin/AdGuardHome",
    "/usr/local/bin/AdGuardHome"
}

local INIT_SCRIPTS = {
    "/etc/init.d/AdGuardHome",
    "/etc/init.d/adguardhome"
}

local CONFIG_PATHS = {
    "/opt/AdGuardHome/AdGuardHome.yaml",
    "/etc/AdGuardHome.yaml",
    "/etc/adguardhome/adguardhome.yaml"
}

-- 统一运行时日志路径（挂载于 /tmp tmpfs 内存文件系统） / Unified runtime log path (mounted on /tmp tmpfs in-memory fs)
local EXEC_LOG = "/tmp/agh_exec.log"
local PROXY_CONF = "/etc/adguardhome-dashboard.proxy"
-- 用户在面板中删除（隐藏）的预置镜像清单，一行一条完整规格（如 mirror|https://ghfast.top/）。
-- 文件只写白名单内的字面量（见 PROXY_BUILTIN_MIRRORS），不存在注入面。
-- Mirrors the user removed in the panel, one full spec per line (e.g. mirror|https://ghfast.top/).
-- Only whitelisted literals (see PROXY_BUILTIN_MIRRORS) are ever written — no injection surface.
local PROXY_HIDDEN = "/etc/adguardhome-dashboard.proxy_hidden"
local DASHBOARD_VERSION = "2.5.0"   -- 兜底默认值：仅当本地 manifest.json 缺失（老版本升级前）时使用
local DASH_REPO = "imonior/luci-app-adguardhome-dashboard"
local DASH_BRANCH = "main"
-- 已安装版本统一从本地部署的 manifest.json 读取（单一数据源，避免与 manifest 漂移）； / Installed version is read from the locally-deployed manifest.json (single source of truth, avoids drift from the manifest);
-- 本地文件缺失时（老版本未部署 manifest）回落到 DASHBOARD_VERSION 常量。 / Falls back to the DASHBOARD_VERSION constant when the local file is missing (older versions without a deployed manifest).
local MANIFEST_LOCAL = "/usr/share/adguardhome-dashboard/manifest.json"

-- 日志写入统一入口：全部走 Lua io.open，**绝不经过 shell**。
-- 远端返回的版本号、代理规格等不可信内容都会写进执行日志；早先写法是
-- util.exec("echo '  result: latest = " .. v .. "' >> " .. EXEC_LOG)，
-- 值里只要有一个单引号就能闭合字面量并注入任意命令（uhttpd 以 root 运行）。
-- 改用 io.open 追加后，内容无论是什么都只是字节，注入面被彻底移除。
-- Unified log writer: everything goes through Lua io.open, NEVER through the shell.
-- Untrusted remote values (version strings, proxy specs) end up in the execution log;
-- the old form util.exec("echo '... " .. v .. "' >> " .. EXEC_LOG) let a single quote
-- close the literal and inject arbitrary commands as root. io.open only ever writes bytes.
local function log_line(s)
    local f = io.open(EXEC_LOG, "a")
    if not f then return false end
    f:write(tostring(s), "\n")
    f:close()
    return true
end

-- 任务开始时截断日志（对应早先的 ">" 重定向）/ Truncate the log when a task starts (replaces the old ">" redirect)
local function log_start(s)
    local f = io.open(EXEC_LOG, "w")
    if not f then return false end
    f:write(tostring(s), "\n")
    f:close()
    return true
end

-- 版本号白名单：远端版本串会进日志、JSON 与生成的 shell 脚本，只允许纯 semver 形状
-- （可选 v 前缀 + 预发布/构建后缀），其余一律判为无效。
-- Version whitelist: remote version strings flow into the log, the JSON response and the
-- generated shell script, so only plain semver shapes are accepted (optional v prefix plus
-- prerelease/build suffix); anything else is rejected.
local function safe_version(v)
    if type(v) ~= "string" then return "" end
    if v:match("^v?%d+%.%d+%.%d+[%w%.%+%-]*$") then return v end
    return ""
end

local function get_installed_version()
    local c = util.exec("cat " .. MANIFEST_LOCAL .. " 2>/dev/null")
    if c and #c > 0 then
        local v = c:match('"version"%s*:%s*"([^"]+)"')
        if v and #v > 0 then return v end
    end
    return DASHBOARD_VERSION
end

-- 面板文件清单 / Dashboard file manifest
-- ⚠ v2.8.0 起视图 JS 部署为版本化文件名（部署时按 manifest 版本重命名，dst 在此仅作占位），
--   menu.d 的 path 同步改写 —— 每个版本的视图 URL 唯一，浏览器不可能命中旧缓存（根治
--   「升级/降级后必须手动禁用缓存」）。文件名禁用点号：luci.js require() 会把名字里的
--   "." 全部替换成 "/"。菜单项本身（menu.d）加入清单，保证备份/恢复时 JS 与 menu.d 成对。
-- Since v2.8.0 the view JS is deployed under a version-named file (renamed from the manifest
-- version at deploy time; dst here is a placeholder) and menu.d's path is rewritten to match —
-- one unique view URL per version, so the browser can never hit a stale cached copy (root fix
-- for "must disable cache after upgrade/downgrade"). No dots in the filename: luci.js require()
-- replaces every "." with "/". menu.d joined the manifest so backups pair JS with menu.d.
local DASH_FILES = {
    { src = "files/view/dashboard.js",                  dst = "/www/luci-static/resources/view/adguardhome/dashboard.js", base = "dashboard.js", kind = "js",  min_size = 10000 },
    { src = "files/luci/menu.d/luci-app-adguardhome-dashboard.json", dst = "/usr/share/luci/menu.d/luci-app-adguardhome-dashboard.json", base = "luci-app-adguardhome-dashboard.json", kind = "menu", min_size = 50 },
    { src = "files/luci/i18n/adguardhome.po",           dst = "/usr/lib/lua/luci/i18n/adguardhome.po",           base = "adguardhome.po",        kind = "po",  min_size = 500 },
    { src = "files/luci/i18n/adguardhome.zh-cn.po",     dst = "/usr/lib/lua/luci/i18n/adguardhome.zh-cn.po",     base = "adguardhome.zh-cn.po",  kind = "po",  min_size = 500 },
    { src = "files/luci/i18n/adguardhome.lmo",           dst = "/usr/lib/lua/luci/i18n/adguardhome.lmo",           base = "adguardhome.lmo",       kind = "lmo", min_size = 100 },
    { src = "files/luci/i18n/adguardhome.zh-cn.lmo",     dst = "/usr/lib/lua/luci/i18n/adguardhome.zh-cn.lmo",     base = "adguardhome.zh-cn.lmo", kind = "lmo", min_size = 100 },
    { src = "files/luci/controller/adguardhome.lua",    dst = "/usr/lib/lua/luci/controller/adguardhome.lua",    base = "adguardhome.lua",       kind = "lua", min_size = 5000 },
    { src = "manifest.json",                            dst = "/usr/share/adguardhome-dashboard/manifest.json",  base = "manifest.json",          kind = "json", min_size = 20 }
}

-- 代理规格（wire 格式，与 install.sh / 面板共用；持久化于 /etc/adguardhome-dashboard.proxy）：
--   mirror|<prefix>  镜像源：把原 URL 拼到前缀后面（**仅中国大陆有效**）
--   proxy|<addr>     全量代理服务器：curl -x，URL 不变（类似系统代理，任意地区可用）
--   ""               直连
-- 向后兼容：不带竖线的裸值按 mirror 处理（历史文件格式）。
-- Proxy spec wire format shared with install.sh / the dashboard. A bare value without "|"
-- is treated as a mirror (legacy file format).
local PRIMARY_PROXY = ""        -- 规格字符串（沿用旧变量名，日志/生成脚本直接复用）
local PRIMARY_MODE = "direct"   -- mirror | proxy | direct
local PRIMARY_ADDR = ""         -- 具体地址；空 = 直连
local PROXY_LIST = {}

-- 解析规格 → mode, addr。/ Parse a spec into (mode, addr).
local function parse_proxy_spec(spec)
    if not spec or spec == "" then return "direct", "" end
    local m, v = spec:match("^(%a+)%|(.*)$")
    if m == "mirror" or m == "proxy" then
        if not v or v == "" then return "direct", "" end
        return m, v
    end
    return "mirror", spec
end

-- 合法性校验（防命令注入 + 防拼出非法 URL）。
-- ⚠ 必须定义在 resolve_proxy **之前**：Lua 词法作用域下，前置引用会编译成全局访问，
-- 运行时报 "attempt to call a nil value (global ...)"。
-- MUST stay ABOVE resolve_proxy — a forward reference compiles to a global (nil) call.
local function is_safe_spec(spec)
    if spec == nil then return false end
    if spec == "" then return true end
    local mode, addr = parse_proxy_spec(spec)
    if addr == "" then return true end
    if addr:match("['\"`$;|&()<>%s\\]") then return false end
    if mode == "proxy" then
        -- 全量代理：scheme://host[:port][/path] 或裸 host:port
        if addr:match("^[%w%.%-]+://[%w%.%-:@/]+$") then return true end
        if addr:match("^[%w%.%-]+:%d+$") then return true end
        return false
    end
    return addr:match("^https?://[%w%.%-/_:]+$") ~= nil
end

-- 预置镜像白名单（与 install.sh PROXY_LIST、dashboard.js proxyBuiltins 三处同步）。
-- 删除操作只接受这份白名单里的字面量，因此写入 hidden 文件的内容是常量，无注入面。
-- Built-in mirror whitelist (kept in sync with install.sh PROXY_LIST and dashboard.js
-- proxyBuiltins). The delete action only accepts these literals, so the hidden file only
-- ever receives constants — no injection surface.
local PROXY_BUILTIN_MIRRORS = {
    "mirror|https://ghfast.top/",
    "mirror|https://gh-proxy.com/"
}

-- 读取被删除的预置镜像集合（返回 array；只保留白名单内的行，忽略空行与外来内容）。
-- Read the removed-mirror list (array; only whitelist lines are kept, blank/foreign lines ignored).
local function get_hidden_builtins()
    local out = {}
    if not fs.access(PROXY_HIDDEN) then return out end
    local content = fs.readfile(PROXY_HIDDEN) or ""
    for raw in content:gmatch("([^\n]+)") do
        local line = raw:gsub("%s+$", ""):gsub("^%s+", "")
        for _, b in ipairs(PROXY_BUILTIN_MIRRORS) do
            if line == b then
                out[#out + 1] = line
                break
            end
        end
    end
    return out
end

local function get_persisted_proxy()
    if fs.access(PROXY_CONF) then
        local content = fs.readfile(PROXY_CONF) or ""
        -- 规格里可能含 "|"，故取到行尾再裁掉尾部空白 / the spec may contain "|": grab to EOL, then trim
        local saved = content:match("proxy%s*=%s*([^\n]*)")
        if saved then
            saved = saved:gsub("%s+$", "")
            -- 持久化值同样必须过 is_safe_spec：请求参数（resolve_proxy / set_proxy /
            -- proxy_test）都校验过了，唯独这条读取路径没有，而读到的值会被拼进生成的
            -- shell 脚本头部（PRIMARY_PROXY='...'）与 curl -x 参数。文件权限 644，
            -- 任何拿到写权限的东西都能塞进一个单引号闭合字面量。
            -- The persisted value must pass is_safe_spec too: request parameters are
            -- validated (resolve_proxy / set_proxy / proxy_test) but this read path was not,
            -- and the value is interpolated into the generated shell script header
            -- (PRIMARY_PROXY='...') and into curl -x. The file is mode 644, so anything with
            -- write access could plant a single quote and close the literal.
            if not is_safe_spec(saved) then
                log_line("  [warn] persisted proxy spec rejected: " .. tostring(saved):gsub("[\r\n]", " "))
                return ""
            end
            return saved
        end
    end
    return ""
end

-- 设置当前生效规格（同时刷新 mode/addr 与候选列表）
-- Set the effective spec and refresh mode/addr plus the candidate list.
local function set_primary_spec(spec)
    PRIMARY_PROXY = spec or ""
    PRIMARY_MODE, PRIMARY_ADDR = parse_proxy_spec(PRIMARY_PROXY)
    PROXY_LIST = {}
    if PRIMARY_PROXY ~= "" then PROXY_LIST[1] = PRIMARY_PROXY end
end

local function load_proxies()
    -- 严格遵守 UI / 安装时的选择：只使用持久化的规格，不再无条件追加内置镜像。
    --   - 直连(空)   → 仅直连，不使用任何代理
    --   - 指定规格   → 仅该规格（升级脚本另含直连兜底），不使用其它未选代理
    -- Strictly honor the persisted spec: no silent fallback to other proxies.
    set_primary_spec(get_persisted_proxy())
end

-- 解析本次请求实际使用的代理：优先采用 UI 实时选择（请求携带的 proxy 参数），
-- 否则回退到持久化规格（install.sh 或面板写入 /etc/adguardhome-dashboard.proxy）。
-- Resolve the effective proxy for THIS request: prefer the UI selection carried in the
-- request, else fall back to the persisted spec. Honors "切换代理实时生效".
local function resolve_proxy()
    local p = http.formvalue("proxy")
    if p ~= nil and is_safe_spec(p) then
        set_primary_spec(p)
        return
    end
    load_proxies()
end

-- 当指向一个文件路径时，try_with_proxies 会把每次探测尝试写入该日志（仅 check 端点使用，
-- 用于在前端日志查看器里展示"测试过程"）。/ When set to a file path, try_with_proxies logs
-- each attempt to it (used only by check endpoints, to show the test process in the log viewer).
local TRY_LOG = nil

-- 把镜像前缀规范化为「以 / 结尾」，避免用户漏写结尾斜杠导致拼接出非法 URL
-- （如 https://ghfast.tophttps://...）。仅用于 mirror 类型。
-- Normalize a MIRROR prefix to end with '/', so a missing trailing slash can't produce
-- an invalid concatenated URL. Used by mirror specs only.
local function proxify(p, url)
    if p == nil or p == "" then return url end
    if p:sub(-1) == "/" then return p .. url end
    return p .. "/" .. url
end

-- 依据规格构造一次 curl 调用，返回 (curl_url, curl_prefix_args, display_text)：
--   mirror → 拼接后的 URL；proxy → 原 URL + "-x '<addr>' "；direct → 原 URL
-- Build one curl invocation for a spec. Returns (url, prefix_args, display_text).
local function curl_conn(spec, url)
    local mode, addr = parse_proxy_spec(spec)
    if mode == "proxy" and addr ~= "" then
        return url, "-x '" .. addr .. "' ", url .. " (proxy " .. addr .. ")"
    end
    if mode == "mirror" and addr ~= "" then
        local t = proxify(addr, url)
        return t, "", t
    end
    return url, "", url
end

local function try_with_proxies(url, expect_json)
    local expect = expect_json or false   -- true = 必须是合法 JSON（非 HTML/404 页）
    local function attempt(target_url, timeout)
        -- 按当前规格构造真实请求：镜像 = 前缀拼接，全量代理 = -x，直连 = 原样
        -- Build the real invocation for the current spec (mirror prefix / -x / direct).
        local tgt, pre, disp = curl_conn(PRIMARY_PROXY, target_url)
        if TRY_LOG then
            log_line("  trying: " .. disp)
        end
        local out = util.exec("curl -m " .. timeout .. " -fsSL " .. pre .. "'" .. tgt .. "' 2>/dev/null")
        if not out or #out < 10 then return nil end
        -- 过滤掉 GitHub 返回的 403/404 HTML 错误页（curl -f 应该拦截但某些代理会篡改响应码） / Drop 403/404 HTML error pages returned by GitHub (curl -f should block these, but some proxies tamper with the status code)
        if out:find("^<!DOCTYPE HTML", 1, true)
            or out:find("^<!doctype html", 1, true)
            or out:find("^<html", 1, true)
            or out:find("<title>403</title>", 1, true)
            or out:find("<title>404</title>", 1, true) then
            return nil
        end
        if expect then
            -- JSON 健壮性：以 { 或 [ 开头，至少包含一个 "key" : 形式或纯数组内容 / JSON robustness: must start with { or [ and contain at least one "key": pair or be a pure array
            local s = out:gsub("^%s+", ""):gsub("%s+$", "")
            if not (s:sub(1, 1) == '{' or s:sub(1, 1) == '[') then return nil end
        end
        return out
    end
    -- 严格使用用户选定的代理：选中某代理则只走该代理，选中直连(direct/空)则只走直连，
    -- 不再静默回退到直连或其它代理（避免“已选定的 proxy 自己跳”）。
    -- 失败时返回空串，由调用方（check/upgrade 端点）明确报错，用户可改选代理重试。
    if PRIMARY_ADDR ~= "" then
        local r = attempt(url, 10)
        if r then return r end
        return ""
    end
    local r = attempt(url, 5)
    if r then return r end
    return ""
end

-- 核心二进制有效性：必须可执行，且 `--version` 能返回合法 semver。
-- 只查可读会把 0 字节、截断或损坏的文件判成「✔ 已下载」，而「核心版本」却是「未知」，
-- 两行自相矛盾；校验失败时前端应显示「✖ 未安装 + 下载安装」，让重装/升级修复它。
-- Valid core: executable AND able to report a semver via --version.
local function binary_version(path)
    if not path or path == "" then return "" end
    local out = util.exec(path .. " --version 2>&1") or ""
    local v = out:match("version%s+v?([%d]+%.[%d]+%.[%d]+[%w%.%+%-]*)")
        or out:match("v?([%d]+%.[%d]+%.[%d]+[%w%.%+%-]*)")
    if v and safe_version(v) ~= "" then return v end
    return ""
end

local function is_valid_binary(path)
    if not path or path == "" then return nil end
    if not fs.access(path, 'x') then return nil end
    if binary_version(path) == "" then return nil end
    return path
end

local function find_binary()
    for _, p in ipairs(BIN_PATHS) do
        if is_valid_binary(p) then
            return p
        end
    end
    local which_out = util.exec("which AdGuardHome 2>/dev/null")
    which_out = which_out and which_out:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if is_valid_binary(which_out) then
        return which_out
    end
    return nil
end

-- 精确判定核心进程：pidof 按进程名（comm）匹配，不会像 `pgrep -f 'AdGuardHome'`
-- 那样误命中父 shell 的 `-c "pgrep -f 'AdGuardHome'"` 命令行。
-- 返回 PID；-1 表示 init script 确认运行中但拿不到 PID；未运行返回 nil。
local function get_core_pid(bin_path, init_script)
    local out = util.exec("pidof AdGuardHome 2>/dev/null") or ""
    local pid = out:match("(%d+)")
    if pid then return tonumber(pid) end
    if init_script then
        local svc = util.exec(init_script .. " status 2>&1") or ""
        if svc:match("[Rr]unning") then
            local p = svc:match("[Pp]id%s*[:=]?%s*(%d+)") or svc:match("(%d+)")
            return p and tonumber(p) or -1
        end
    end
    return nil
end

local function find_init_script()
    for _, p in ipairs(INIT_SCRIPTS) do
        if fs.access(p) then
            return p
        end
    end
    return nil
end

-- Boot autostart is decided by an /etc/rc.d/S??<name> symlink, NOT by `<init> enabled` alone.
-- Source-verified: OpenWrt rc.common's enabled() checks only S${START}$name / K${STOP}$name,
-- while AdGuardHome's official -s install (kardianos/service v1.2.4, procd branch) writes
-- START=21 / STOP=89 into /etc/init.d/AdGuardHome but creates S50AdGuardHome / K02AdGuardHome
-- symlinks. Calling `enabled` on such an install falsely reports disabled.
-- 开机自启由 /etc/rc.d/S??<name> 软链决定，不能只信 `<init> enabled`：
-- 源码核实 OpenWrt rc.common 的 enabled() 只查 S${START}$name / K${STOP}$name，而
-- AdGuardHome 官方 -s install（kardianos/service v1.2.4 procd 分支）在脚本里写
-- START=21 / STOP=89、却建 S50AdGuardHome / K02AdGuardHome 软链，enabled 会误报未启用。
local function autostart_name(init_script)
    local name = init_script and init_script:match("([^/]+)$") or ""
    if name == "" or name == "." or name == ".." or not name:match("^[%w_.-]+$") then
        return nil
    end
    return name
end

local function get_autostart_state(init_script)
    local name = autostart_name(init_script)
    if not name then return false, "" end
    local pat_name = name:gsub("([%.%-])", "%%%1")
    local out = util.exec("ls -l /etc/rc.d/S??" .. name .. " 2>/dev/null") or ""
    for line in out:gmatch("([^\n]+)") do
        -- BusyBox ls -l prints just the basename; GNU/macOS prints the full path.
        -- BusyBox 只打印文件名，GNU/macOS 打印完整路径，两者都要兼容。
        local link = line:match("(S%d%d" .. pat_name .. ")%s+->%s+%S*init%.d/" .. pat_name .. "%s*$")
        if link then return true, "/etc/rc.d/" .. link end
    end
    return false, ""
end

local function set_autostart_state(init_script, enable)
    local name = autostart_name(init_script)
    if not name then return false, "", "invalid init script name" end
    -- Clear ALL S??/K?? links first: AGH's installer creates S50/K02 while the script
    -- declares START=21/STOP=89, so a bare `enable` would leave duplicate boot links.
    -- 先清理全部 S??/K?? 链：AGH 安装器建 S50/K02 而脚本声明 START=21/STOP=89，
    -- 直接 enable 会同时留下两条开机链、导致开机启动两次。
    local clean = "rm -f /etc/rc.d/S??" .. name .. " /etc/rc.d/K??" .. name .. " 2>/dev/null"
    local out = ""
    if enable then
        util.exec(clean)
        out = util.exec(init_script .. " enable 2>&1") or ""
        local ok, link = get_autostart_state(init_script)
        if not ok then
            -- Fallback if rc.common's enable produced no S link (e.g. START unset)
            -- 若 rc.common 的 enable 未建出 S 链（例如脚本未设 START）则兜底建链
            util.exec("ln -sf \"../init.d/" .. name .. "\" \"/etc/rc.d/S50" .. name .. "\" 2>/dev/null")
            util.exec("ln -sf \"../init.d/" .. name .. "\" \"/etc/rc.d/K02" .. name .. "\" 2>/dev/null")
            out = out .. "\n(fallback: created S50" .. name .. " symlink)"
        end
        ok, link = get_autostart_state(init_script)
        return ok, link, out
    else
        out = util.exec(init_script .. " disable 2>&1") or ""
        util.exec(clean)
        local enabled = get_autostart_state(init_script)
        return (not enabled), "", out
    end
end

function index()
    -- ⚠ 全部路由一律用 call()，不要用 post()。
    --   根因（已用真实源码核实）：本视图 'require request' 解析到的是 luci.js 的 Request 类
    --   （classes.request = Request，luci.js:2218），其 post() 实现是
    --     post: function(url, data, options) { return this.request(url, {method:'POST', content:data}) }
    --   （luci.js:869）→ data 是普通对象 → 被 JSON.stringify 并置 Content-Type: application/json
    --   （luci.js:772-777）。它既不发 X-CSRF-Token 头，也不把 token 放进表单体——整个 luci.js
    --   里没有任何 csrf / X-CSRF 字样（带 token 的 poll()、post(url,args,cb) 属于 LuCI 类的
    --   废弃别名，本视图并未使用）。
    --   而 dispatcher 的 post() 目标在 target.post==true 时触发 test_post_security()，它只认
    --   表单体 token：http.formvalue("token") ~= context.authtoken → 恒 403、handler 永不执行
    --   （判定 dispatcher.lua:516-530，调用点 dispatcher.lua:939）。
    --   v2.6.4 误将写操作全改成 post()，造成全量 403 回归（升级/核心升级/备份与恢复/删除/
    --   代理/clear_log/action 全失效）；v2.6.2/2.6.3 用 call() 时一切正常。v2.6.9 已还原。
    --   call() 分支直接 util.copcall(func, unpack(argv)) 调用 handler、不过 post 校验
    --   （dispatcher.lua:993-1017），argv 与 http.formvalue 均可正常读到参数。
    --   ⚠ 安全边界（如实记录，勿夸大）：call() 路由不做 CSRF token 校验，合法性依赖 LuCI 会话
    --   cookie + ACL 鉴权（dispatcher.lua:941-963），而非 token 校验。这是 LuCI 视图层惯例；
    --   若将来要真正启用 token 校验，须同时让前端改用带 token 的表单提交。
    -- WARNING: use call() for every route, never post(). Verified against real sources: the
    --   view's 'require request' is the Request class (luci.js:2218) whose post() JSON-encodes
    --   the payload and sends no CSRF token at all (luci.js:869, 772-777); dispatcher's post()
    --   target demands the form-body token (dispatcher.lua:516-530, 939) -> permanent 403, which
    --   is what broke every write route in v2.6.4. Restored to call() in v2.6.9.
    entry({"admin", "services", "adguardhome", "status"}, call("get_status"), nil, nil)
    entry({"admin", "services", "adguardhome", "action"}, call("do_action"), nil, nil)
    entry({"admin", "services", "adguardhome", "set_autostart"}, call("do_set_autostart"), nil, nil)
    entry({"admin", "services", "adguardhome", "set_proxy"}, call("set_proxy"), nil, nil)
    entry({"admin", "services", "adguardhome", "del_proxy_builtin"}, call("del_proxy_builtin"), nil, nil)
    entry({"admin", "services", "adguardhome", "restore_proxy_builtins"}, call("restore_proxy_builtins"), nil, nil)
    entry({"admin", "services", "adguardhome", "proxy_test"}, call("proxy_test"), nil, nil)
    entry({"admin", "services", "adguardhome", "geo_probe"}, call("geo_probe"), nil, nil)
    entry({"admin", "services", "adguardhome", "check_update"}, call("check_update"), nil, nil)
    entry({"admin", "services", "adguardhome", "upgrade"}, call("do_upgrade"), nil, nil)
    entry({"admin", "services", "adguardhome", "check_dashboard_update"}, call("check_dashboard_update"), nil, nil)
    entry({"admin", "services", "adguardhome", "upgrade_dashboard"}, call("do_upgrade_dashboard"), nil, nil)
    entry({"admin", "services", "adguardhome", "backups"}, call("list_backups"), nil, nil)
    entry({"admin", "services", "adguardhome", "restore_backup"}, call("restore_backup"), nil, nil)
    entry({"admin", "services", "adguardhome", "delete_backup"}, call("delete_backup"), nil, nil)
    entry({"admin", "services", "adguardhome", "log"}, call("get_log"), nil, nil)
    entry({"admin", "services", "adguardhome", "clear_log"}, call("clear_log"), nil, nil)
end

function get_status()
    local status = {
        installed = false,
        service_installed = false,
        running = false,
        pid = nil,
        version = "",
        port = 3000,
        bin_path = "",
        init_script = "",
        autostart = false,
        autostart_link = "",
        proxy = "",
        dashboard_version = get_installed_version()
    }

    status.proxy = get_persisted_proxy()
    -- 被用户删除的预置镜像清单，前端据此过滤内置镜像行 / Built-in mirrors removed by the user; the frontend filters its rows with this
    status.proxy_hidden = get_hidden_builtins()

    local bin_path = find_binary()
    local init_script = find_init_script()

    status.installed = bin_path ~= nil
    status.service_installed = init_script ~= nil
    status.bin_path = bin_path or ""
    status.init_script = init_script or ""
    status.autostart, status.autostart_link = get_autostart_state(init_script)

    local pid = get_core_pid(bin_path, init_script)
    if pid then
        status.running = true
        if pid > 0 then status.pid = pid end
    end

    if bin_path then
        local v = binary_version(bin_path)
        if v ~= "" then status.version = "v" .. v end
    end

    for _, p in ipairs(CONFIG_PATHS) do
        if fs.access(p) then
            local content = fs.readfile(p)
            if content then
                local port = content:match("bind_port:%s*(%d+)")
                if not port then
                    -- 匹配 IPv4 + 端口 (0.0.0.0:3000 / 127.0.0.1:3000) / Match IPv4 + port (0.0.0.0:3000 / 127.0.0.1:3000)
                    port = content:match("http:.-address:%s*[%d%.]+:(%d+)")
                end
                if not port then
                    -- 匹配 IPv6 + 端口 ([::]:3000 / [::1]:3000 / [fd00::1]:3000) / Match IPv6 + port ([::]:3000 / [::1]:3000 / [fd00::1]:3000)
                    port = content:match("http:.-address:%s*%[[%x:]-%]:(%d+)")
                end
                if not port then
                    -- 匹配无 IP，只写端口的情况 (:3000) / Match the no-IP, port-only case (:3000)
                    port = content:match("http:.-address:%s*:(%d+)")
                end
                if port then
                    status.port = tonumber(port)
                    break
                end
            end
        end
    end

    http.prepare_content("application/json")
    http.write_json(status)
end

local function post_value(key)
    local val = http.formvalue(key)
    if val and val ~= "" then return val end
    local content_type = http.getenv("CONTENT_TYPE") or ""
    if content_type:match("json") then
        local body = http.content()
        if body then
            local v = body:match('"' .. key .. '"%s*:%s*"(.-)"')
            if v then return v end
            v = body:match('"' .. key .. '"%s*:%s*(%d+)')
            if v then return v end
        end
    end
    return nil
end

function do_action()
    local action = post_value("action")

    if action ~= "start" and action ~= "stop" and action ~= "restart" and action ~= "install_service" and action ~= "install_core" then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "invalid action" })
        return
    end

    if action == "install_core" then
        load_proxies()
        -- 同 do_upgrade：runner 写入失败必须如实上报 / Same as do_upgrade: a failed runner
        -- write must be reported honestly instead of always claiming success.
        local ok = launch_core_upgrade(true)
        http.prepare_content("application/json")
        http.write_json({ success = ok, error = (not ok) and "failed to write the upgrade runner script" or nil })
        return
    end

    local bin_path = find_binary()
    local init_script = find_init_script()
    local cmd

    if action == "install_service" then
        if bin_path then
            cmd = bin_path .. " -s install"
        else
            http.prepare_content("application/json")
            http.write_json({ success = false, error = "binary not found" })
            return
        end
    else
        if init_script then
            cmd = init_script .. " " .. action
        elseif bin_path then
            cmd = bin_path .. " -s " .. action
        else
            http.prepare_content("application/json")
            http.write_json({ success = false, error = "no init script or binary found" })
            return
        end
    end

    local time_str = os.date("%Y-%m-%d %H:%M:%S")
    -- 单次同步动作重置清空日志文件（>），并将运行标准输出重定向回日志 / Single sync action truncates the log file (>) and redirects stdout back into the log
    log_start("[" .. time_str .. "] Executing action: " .. action)
    local result = util.exec(cmd .. " 2>&1 | tee -a " .. EXEC_LOG)
    
    http.prepare_content("application/json")
    http.write_json({ success = true, output = result })
end

-- Toggle boot autostart for the detected init script. Only accepts "1" or "0";
-- the script name comes from the fixed INIT_SCRIPTS whitelist via autostart_name().
-- 切换已探测到的 init 脚本的开机自启。仅接受 "1"/"0"，脚本名来自固定白名单并通过
-- autostart_name() 白名单校验，无注入面。
function do_set_autostart()
    local enabled = post_value("enabled")
    if enabled ~= "1" and enabled ~= "0" then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "invalid enabled value" })
        return
    end
    local init_script = find_init_script()
    if not init_script then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "init script not found" })
        return
    end

    local want = (enabled == "1")
    log_start("[" .. os.date("%Y-%m-%d %H:%M:%S") .. "] " ..
        (want and "Enabling" or "Disabling") .. " boot autostart: " .. init_script)
    local ok, _, out = set_autostart_state(init_script, want)
    local state, link = get_autostart_state(init_script)
    if out and out ~= "" then log_line(out) end
    log_line("  autostart = " .. tostring(state) .. (link ~= "" and (" (" .. link .. ")") or ""))

    http.prepare_content("application/json")
    http.write_json({ success = ok, autostart = state, autostart_link = link, output = out })
end

-- 从 AGH 的 CHANGELOG.md（raw.githubusercontent.com 上的同一 host，与面板版本检查一致）
-- 解析最新「已发布」版本号。跳过 [Unreleased] 与 HTML 注释块（注释里放的是未来预发布版本）。
-- Parse the latest *released* version from AGH's CHANGELOG.md (same host as the dashboard
-- check, so it works on the same connections). Skips [Unreleased] and HTML comment blocks
-- (which hold future/unreleased version headings).
local function parse_agh_version_from_changelog(text)
    if not text or #text == 0 then return "" end
    local in_comment = false
    for line in text:gmatch("([^\n]*)\n?") do
        if in_comment then
            if line:find("-->", 1, true) then in_comment = false end
        else
            if line:find("<!--", 1, true) then
                -- 同行业关闭则不算进入注释块 / if it also closes on the same line, stay out
                if not line:find("-->", 1, true) then in_comment = true end
            else
                local v = line:match("^##%s*%[(v?[%d]+%.[%d]+%.[%d]+)%]")
                if v then return v end
            end
        end
    end
    return ""
end

-- 从 AdGuard 官方更新索引解析版本（AdGuard Team 自家 CDN，国内通常比 GitHub 更可达）
-- Parse version from AdGuard's own update index (AdGuard Team's CDN; often more reachable than GitHub in CN)
local function parse_adtidy_version(text)
    if not text or #text == 0 then return "" end
    return text:match('"version"%s*:%s*"([^"]+)"') or ""
end

function check_update()
    resolve_proxy()
    local time_str = os.date("%Y-%m-%d %H:%M:%S")
    local pinfo = (PRIMARY_PROXY ~= "") and PRIMARY_PROXY or "direct"
    TRY_LOG = EXEC_LOG
    log_start("[" .. time_str .. "] Check AdGuardHome update (proxy=" .. pinfo .. ")")

    local latest = ""

    -- 优先：GitHub API（结构化、准确；适用于 api.github.com 可达的网络）
    -- Primary: GitHub API (structured, accurate; for networks where api.github.com is reachable)
    local out_api = try_with_proxies("https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/latest", true)
    if out_api and #out_api > 0 then
        -- safe_version 白名单：远端版本串随后会进日志与 JSON，不是 semver 形状就丢弃
        -- （也顺带挡掉篡改过的响应）/ safe_version whitelist: the remote version string later
        -- reaches both the log and the JSON response, so drop anything that isn't semver-shaped
        latest = safe_version(out_api:match('"tag_name"%s*:%s*"(.-)"') or "")
    end

    -- 回退：raw.githubusercontent.com 上的 CHANGELOG.md（适用于 api.github.com 被墙、但 raw 可达的网络，
    -- 与面板版本检查走同一 host，体验一致）/ Fallback: CHANGELOG.md on raw.githubusercontent.com
    -- (for networks where api.github.com is blocked but raw is reachable, same host as the dashboard check)
    if latest == "" then
        local out_cl = try_with_proxies("https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/CHANGELOG.md", false)
        if out_cl and #out_cl > 0 then
            latest = safe_version(parse_agh_version_from_changelog(out_cl))
        end
    end

    -- 第三条兜底：static.adtidy.org 官方更新索引（AdGuard Team 自家 CDN，适用于 GitHub 两条路都不可达的网络）
    -- Third fallback: static.adtidy.org update index (AdGuard Team's own CDN; for networks where both GitHub paths fail)
    if latest == "" then
        local idx = try_with_proxies("https://static.adtidy.org/adguardhome/release/version.json", true)
        local v = safe_version(parse_adtidy_version(idx))
        if v ~= "" then latest = v end
    end

    TRY_LOG = nil
    if latest == "" then
        log_line("  result: fetch failed (no reachable connection returned valid version)")
    else
        log_line("  result: latest = " .. latest)
    end
    log_line("=== check done ===")
    http.prepare_content("application/json")
    http.write_json({ latest_version = latest })
end

-- 唯一 runner 路径（PID + 时间戳 + 进程内序号）：连点或并发两次升级绝不会互相覆盖正在执行的脚本。
-- v2.6.3 曾把路径改成固定并假设「单用户无并发」，该假设随后只能靠前端互斥锁去 enforce；
-- 路径唯一化后竞态从根上消失，锁也就不再需要。
-- Unique runner path (PID + timestamp + in-process sequence): a repeated or concurrent click can
-- never overwrite a script that is still executing. v2.6.3 made the path fixed and assumed
-- "single user, no concurrency" — an assumption that then had to be enforced by a front-end mutex.
-- With unique paths the race disappears at its root and the mutex is no longer needed.
local runner_seq = 0
local function unique_runner_path(base)
    runner_seq = runner_seq + 1
    local pid = 0
    if nixio and nixio.getpid then
        local ok, v = pcall(nixio.getpid)
        if ok and type(v) == "number" then pid = v end
    end
    if pid == 0 then
        -- 取不到 PID 时的兜底：CPU 时钟微秒数，避免同秒两次点击撞名 /
        -- Fallback when the PID is unavailable: microsecond CPU clock, so two clicks within the
        -- same second cannot collide.
        pid = math.floor((os.clock() or 0) * 1000000)
    end
    -- 最后一道保险：名字必须指向一个尚不存在的文件。这样即使 PID 与时钟都撞了，
    -- 也绝不会覆盖任何一个仍在执行的 runner 脚本。
    -- Final safeguard: the name must point at a file that does not exist yet. Even if both the PID
    -- and the clock collide, an existing (possibly still executing) runner is never overwritten.
    local p
    for _ = 1, 100 do
        p = string.format("%s_%d_%d_%d.sh", base, pid, os.time(), runner_seq)
        if not fs.access(p) then return p end
        runner_seq = runner_seq + 1
    end
    return p
end

function launch_core_upgrade(force)
    local bin_path = find_binary()
    local ts = os.date("%Y%m%d_%H%M%S") or ("t" .. os.time())
    local backup_dir = "/root/agh_backup_core_" .. ts
    local candidates_str = table.concat(PROXY_LIST, " ")
    local init_scripts_str = table.concat(INIT_SCRIPTS, " ")
    local bin_paths_str = table.concat(BIN_PATHS, " ")
    local install_base = "https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/scripts/install.sh"

    local L = {}
    local function add(line) L[#L + 1] = line end

    add("#!/bin/sh")
    add("TS=" .. ts)
    add("BACKUP_DIR='" .. backup_dir .. "'")
    add("LOG='" .. EXEC_LOG .. "'")
    add("BIN_PATH='" .. (bin_path or "") .. "'")
    add("FORCE='" .. (force and "1" or "0") .. "'")
    add("PRIMARY_PROXY='" .. PRIMARY_PROXY .. "'")
    add("PROXY_MODE='" .. PRIMARY_MODE .. "'")
    add("PROXY_ADDR='" .. PRIMARY_ADDR .. "'")
    add("PROXY_CANDIDATES='" .. candidates_str .. "'")
    add("INIT_SCRIPTS='" .. init_scripts_str .. "'")
    add("BIN_PATHS='" .. bin_paths_str .. "'")
    add("INSTALL_BASE='" .. install_base .. "'")
    add("")
    add([==[
# ── 统一网络出口：mirror=前缀拼接 / proxy=curl -x / direct=原样 ──
# URL 必须是第 1 个参数，其余参数原样转给 curl（与 install.sh 的 gh_curl 语义一致）。
# Unified curl wrapper: URL first, remaining args pass through. Mirrors install.sh's gh_curl.
norm_mirror() { case "$1" in */) printf '%s' "$1" ;; *) printf '%s/' "$1" ;; esac; }

dl_curl() {
  dc_spec="$1"; dc_url="$2"; shift 2
  case "$dc_spec" in
    ""|direct)  curl "$@" "$dc_url" ;;
    proxy\|*)   curl -x "${dc_spec#proxy|}" "$@" "$dc_url" ;;
    mirror\|*)  curl "$@" "$(norm_mirror "${dc_spec#mirror|}")$dc_url" ;;
    *)          curl "$@" "$(norm_mirror "$dc_spec")$dc_url" ;;
  esac
}

# 人类可读的目标（写日志用，不泄露给用户以外的地方）
dl_disp() {
  case "$1" in
    ""|direct)  printf '%s' "$2" ;;
    proxy\|*)   printf '%s (proxy %s)' "$2" "${1#proxy|}" ;;
    mirror\|*)  printf '%s' "$(norm_mirror "${1#mirror|}")$2" ;;
    *)          printf '%s' "$(norm_mirror "$1")$2" ;;
  esac
}
]==])
    add("")
    add("cleanup() { rm -f /tmp/agh_install_${TS}.sh 2>/dev/null; }")
    add("trap 'cleanup' EXIT INT TERM")
    add("")
    add("get_version() {")
    add("  [ -x \"$1\" ] || return 1")
    add("  \"$1\" --version 2>/dev/null | grep -oE 'v?[0-9]+\\.[0-9]+\\.[0-9]+' | head -n1")
    add("}")
    add("")
    add("svc() {")
    add("  for s_i in $INIT_SCRIPTS; do")
    add("    [ -f \"$s_i\" ] && \"$s_i\" \"$1\" 2>/dev/null && return 0")
    add("  done")
    add("  return 1")
    add("}")
    add("")
    add("fetch_installer() {")
    add("  fi_out=\"$1\"")
    add("  fi_seen='__init__'")
    add("  for fi_p in \"$PRIMARY_PROXY\" \"\" $PROXY_CANDIDATES; do")
    add("    [ \"$fi_p\" = \"$fi_seen\" ] && continue")
    add("    fi_seen=\"$fi_p\"")
    add("    echo \"   try: $(dl_disp \"$fi_p\" \"$INSTALL_BASE\")\" >> \"$LOG\"")
    add("    if dl_curl \"$fi_p\" \"$INSTALL_BASE\" -m 30 -fsSL -o \"$fi_out\" 2>>\"$LOG\"; then")
    add("      [ -s \"$fi_out\" ] && return 0")
    add("    fi")
    add("  done")
    add("  return 1")
    add("}")
    add("")
    -- 代理感知的「完整安装包」兜底升级：当 AdGuardHome --update（直连 static.adtidy.org）失败时使用。
    -- 包改从 GitHub Releases 拉取（该域名可被所选 GitHub 代理代理），日志明确写出用了哪个代理/直连。
    add([==[
detect_pkg_suffix() {
  local os cpu
  case "$(uname -s)" in
    Linux) os=linux ;;
    Darwin) os=darwin ;;
    FreeBSD) os=freebsd ;;
    OpenBSD) os=openbsd ;;
    *) os=linux ;;
  esac
  case "$(uname -m)" in
    x86_64|x86-64|x64|amd64) cpu=amd64 ;;
    i386|i486|i686|i786|x86) cpu=386 ;;
    armv5l) cpu=armv5 ;;
    armv6l) cpu=armv6 ;;
    armv7l|armv8l) cpu=armv7 ;;
    aarch64|arm64) cpu=arm64 ;;
    mips|mips64)
      cpu="mips"
      if printf 'I' | hexdump -o 2>/dev/null | awk 'NR==1{print substr($2,6,1); exit}' | grep -q '1'; then
        cpu="mipsle"
      fi
      cpu="${cpu}_softfloat"
      ;;
    riscv64) cpu=riscv64 ;;
    *) cpu=amd64 ;;
  esac
  echo "${os}_${cpu}"
}

get_latest_agh_version() {
  local seen='__init__' out v
  for p in "$PRIMARY_PROXY" "" $PROXY_CANDIDATES; do
    [ "$p" = "$seen" ] && continue
    seen="$p"
    out=$(dl_curl "$p" "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/latest" -m 10 -fsSL 2>/dev/null) || out=""
    if [ -n "$out" ]; then
      v=$(printf '%s' "$out" | grep -m1 '"tag_name"' | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
      [ -n "$v" ] && { printf '%s' "$v"; return 0; }
    fi
  done
  local seen2='__init__'
  for p in "$PRIMARY_PROXY" "" $PROXY_CANDIDATES; do
    [ "$p" = "$seen2" ] && continue
    seen2="$p"
    out=$(dl_curl "$p" "https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/CHANGELOG.md" -m 15 -fsSL 2>/dev/null) || out=""
    if [ -n "$out" ]; then
      v=$(printf '%s' "$out" | awk 'BEGIN{incom=0} /<!--/{if($0 !~ /-->/) incom=1; next} /-->/{incom=0; next} !incom && /^##[[:space:]]*\[v?[0-9]+\.[0-9]+\.[0-9]+\]/{match($0,/v?[0-9]+\.[0-9]+\.[0-9]+/); print substr($0,RSTART,RLENGTH); exit}')
      [ -n "$v" ] && { printf '%s' "$v"; return 0; }
    fi
  done
  return 1
}

download_pkg_via_proxy() {
  local out="$1" ver="$2" os_cpu="$3"
  local base="https://github.com/AdguardTeam/AdGuardHome/releases/download/${ver}/AdGuardHome_${os_cpu}.tar.gz"
  local seen='__init__'
  for p in "$PRIMARY_PROXY" "" $PROXY_CANDIDATES; do
    [ "$p" = "$seen" ] && continue
    seen="$p"
    echo "   [fallback] try: $(dl_disp "$p" "$base")" >> "$LOG"
    if dl_curl "$p" "$base" -m 60 -fsSL -o "$out" 2>>"$LOG"; then
      [ -s "$out" ] && return 0
    fi
  done
  return 1
}

fallback_upgrade_via_proxy() {
  local dst="${1:-$BIN_PATH}"
  [ -z "$dst" ] && dst="${BIN_PATHS%% *}"
  local ver os_cpu tmp newbin
  ver=$(get_latest_agh_version)
  if [ -z "$ver" ]; then
    echo '   [fallback] cannot determine latest AGH version via proxy' >> "$LOG"
    return 1
  fi
  os_cpu=$(detect_pkg_suffix)
  echo "   [fallback] target version=$ver pkg=AdGuardHome_${os_cpu}.tar.gz" >> "$LOG"
  tmp=$(mktemp -d 2>/dev/null)
  [ -z "$tmp" ] && { echo '   [fallback] cannot create temp dir' >> "$LOG"; return 1; }
  if download_pkg_via_proxy "$tmp/pkg.tar.gz" "$ver" "$os_cpu"; then
    if tar -xzf "$tmp/pkg.tar.gz" -C "$tmp" 2>>"$LOG"; then
      newbin=$(find "$tmp" -type f -name AdGuardHome 2>/dev/null | head -n1)
      if [ -n "$newbin" ]; then
        svc stop >> "$LOG" 2>&1 || pkill -f AdGuardHome 2>/dev/null
        sleep 2
        mkdir -p "$(dirname "$dst")"
        cp -f "$newbin" "$dst" 2>>"$LOG" && chmod 755 "$dst" 2>/dev/null
        echo "   [fallback] replaced binary at $dst (-> $ver)" >> "$LOG"
        rm -rf "$tmp"
        return 0
      else
        echo '   [fallback] AdGuardHome binary not found in archive' >> "$LOG"
      fi
    else
      echo '   [fallback] extract failed' >> "$LOG"
    fi
  else
    echo '   [fallback] package download failed via all proxies/direct' >> "$LOG"
  fi
  rm -rf "$tmp"
  return 1
}
]==])
    add("")
    add("echo '=== AdGuardHome core upgrade task started ===' > \"$LOG\"")
    add("")
    add("echo '>> Phase 1: backup current binary' >> \"$LOG\"")
    add("OLD_VERSION=''")
    add("if [ -n \"$BIN_PATH\" ] && [ -f \"$BIN_PATH\" ]; then")
    add("  mkdir -p \"$BACKUP_DIR\"")
    add("  cp -a \"$BIN_PATH\" \"$BACKUP_DIR/AdGuardHome\" 2>/dev/null || cp \"$BIN_PATH\" \"$BACKUP_DIR/AdGuardHome\"")
    add("  chmod 755 \"$BACKUP_DIR/AdGuardHome\" 2>/dev/null")
    -- 核心备份同样生成 restore.sh。此前核心备份目录里只有一个二进制，没有 restore.sh，
    -- 而 restore_backup 要求 dir/restore.sh 存在 —— 于是列表里「含核心」为真，
    -- 「恢复」却永远报「该备份不支持一键恢复」。
    -- Core backups also get a restore.sh. They used to hold only the binary, while
    -- restore_backup requires dir/restore.sh to exist — so a row showed "includes core"
    -- yet Restore always answered "this backup does not support one-click restore".
    local core_restore_lines = {
        "#!/bin/sh",
        "# 一键恢复 AdGuardHome 核心到本次升级前的版本",
        "# 备份目录: " .. backup_dir,
        "# 仅恢复核心二进制，不涉及面板文件",
        "set -u",
        "BACKUP_DIR='" .. backup_dir .. "'",
        "BIN='" .. (bin_path or "") .. "'",
        "",
        "if [ ! -f \"$BACKUP_DIR/AdGuardHome\" ]; then",
        "  echo '  (error) no backed-up binary found'",
        "  exit 1",
        "fi",
        "echo \"=== Restore AdGuardHome core from $BACKUP_DIR ===\"",
        "for s in /etc/init.d/AdGuardHome /etc/init.d/adguardhome; do",
        "  if [ -x \"$s\" ]; then \"$s\" stop 2>/dev/null; break; fi",
        "done",
        "mkdir -p \"$(dirname \"$BIN\")\"",
        "cp -a \"$BACKUP_DIR/AdGuardHome\" \"$BIN\" 2>/dev/null || cp \"$BACKUP_DIR/AdGuardHome\" \"$BIN\"",
        "chmod 755 \"$BIN\" 2>/dev/null",
        "echo \"  restored: $BIN\"",
        "for s in /etc/init.d/AdGuardHome /etc/init.d/adguardhome; do",
        "  if [ -x \"$s\" ]; then \"$s\" restart 2>/dev/null; break; fi",
        "done",
        "echo '=== 核心恢复完成（仅核心二进制，面板文件未受影响）==='"
    }
    add("  cat > \"$BACKUP_DIR/restore.sh\" <<'AGH_CORE_RESTORE_EOF'")
    add(table.concat(core_restore_lines, "\n"))
    add("AGH_CORE_RESTORE_EOF")
    add("  chmod 755 \"$BACKUP_DIR/restore.sh\" 2>/dev/null")
    add("  OLD_VERSION=$(get_version \"$BIN_PATH\")")
    add("  echo \"   backed up: $BIN_PATH (v${OLD_VERSION:-unknown})\" >> \"$LOG\"")
    add("else")
    add("  echo '   no existing binary to backup (fresh install)' >> \"$LOG\"")
    add("fi")
    add("")
    add("echo '>> Phase 2: execute upgrade' >> \"$LOG\"")
    add("UPGRADE_RC=1")
    add("TMP_INST=\"/tmp/agh_install_${TS}.sh\"")
    add("if [ \"$FORCE\" = \"1\" ]; then")
    add("  echo '   mode: force reinstall (install script -r)' >> \"$LOG\"")
    add("  if fetch_installer \"$TMP_INST\"; then")
    add("    svc stop >> \"$LOG\" 2>&1 || pkill -f AdGuardHome 2>/dev/null")
    add("    sleep 2")
    add("    if [ \"$PROXY_MODE\" = \"proxy\" ] && [ -n \"$PROXY_ADDR\" ]; then")
    add("      echo '   install.sh -r: proxy applied via HTTPS_PROXY/HTTP_PROXY' >> \"$LOG\"")
    add("      HTTPS_PROXY=\"$PROXY_ADDR\" HTTP_PROXY=\"$PROXY_ADDR\" sh \"$TMP_INST\" -r >> \"$LOG\" 2>&1")
    add("    else")
    add("      sh \"$TMP_INST\" -r >> \"$LOG\" 2>&1")
    add("    fi")
    add("    UPGRADE_RC=$?")
    add("    if [ \"$UPGRADE_RC\" != \"0\" ]; then")
    add("      echo '   [fallback] install.sh -r failed (rc='\"$UPGRADE_RC\"'); trying proxy-aware package download + overwrite' >> \"$LOG\"")
    add("      if fallback_upgrade_via_proxy \"$BIN_PATH\"; then UPGRADE_RC=0; else UPGRADE_RC=1; fi")
    add("    fi")
    add("  else")
    add("    echo '   [download failed] install.sh' >> \"$LOG\"")
    add("    UPGRADE_RC=1")
    add("  fi")
    add("elif [ -n \"$BIN_PATH\" ]; then")
    add("  if [ \"$PROXY_MODE\" = \"proxy\" ] && [ -n \"$PROXY_ADDR\" ]; then")
    add("    echo '   mode: AdGuardHome --update (full proxy applied via HTTPS_PROXY; mirror type cannot proxy this step)' >> \"$LOG\"")
    add("    HTTPS_PROXY=\"$PROXY_ADDR\" HTTP_PROXY=\"$PROXY_ADDR\" \"$BIN_PATH\" --update >> \"$LOG\" 2>&1")
    add("  else")
    add("    echo '   mode: AdGuardHome --update (proxy NOT applied; package fetched DIRECT from static.adtidy.org)' >> \"$LOG\"")
    add("    \"$BIN_PATH\" --update >> \"$LOG\" 2>&1")
    add("  fi")
    add("  UPGRADE_RC=$?")
    add("  if [ \"$UPGRADE_RC\" != \"0\" ]; then")
    add("    echo '   [fallback] AdGuardHome --update failed (rc='\"$UPGRADE_RC\"'); trying proxy-aware package download + overwrite' >> \"$LOG\"")
    add("    if fallback_upgrade_via_proxy; then UPGRADE_RC=0; else UPGRADE_RC=1; fi")
    add("  fi")
    add("else")
    add("  echo '   mode: install script (no existing binary)' >> \"$LOG\"")
    add("  if fetch_installer \"$TMP_INST\"; then")
    add("    if [ \"$PROXY_MODE\" = \"proxy\" ] && [ -n \"$PROXY_ADDR\" ]; then")
    add("      echo '   install.sh: proxy applied via HTTPS_PROXY/HTTP_PROXY' >> \"$LOG\"")
    add("      HTTPS_PROXY=\"$PROXY_ADDR\" HTTP_PROXY=\"$PROXY_ADDR\" sh \"$TMP_INST\" >> \"$LOG\" 2>&1")
    add("    else")
    add("      sh \"$TMP_INST\" >> \"$LOG\" 2>&1")
    add("    fi")
    add("    UPGRADE_RC=$?")
    add("    if [ \"$UPGRADE_RC\" != \"0\" ]; then")
    add("      echo '   [fallback] install.sh failed (rc='\"$UPGRADE_RC\"'); trying proxy-aware package download' >> \"$LOG\"")
    add("      if fallback_upgrade_via_proxy \"${BIN_PATHS%% *}\"; then UPGRADE_RC=0; else UPGRADE_RC=1; fi")
    add("    fi")
    add("  else")
    add("    echo '   [download failed] install.sh' >> \"$LOG\"")
    add("    UPGRADE_RC=1")
    add("  fi")
    add("fi")
    add("rm -f \"$TMP_INST\" 2>/dev/null")
    add("echo \"   upgrade exit code: $UPGRADE_RC\" >> \"$LOG\"")
    add("")
    add("echo '>> Phase 3: verify new binary' >> \"$LOG\"")
    add("NEW_BIN=''")
    add("for v_p in $BIN_PATHS \"$BIN_PATH\"; do")
    add("  [ -z \"$v_p\" ] && continue")
    add("  if [ -f \"$v_p\" ]; then NEW_BIN=\"$v_p\"; break; fi")
    add("done")
    add("if [ -z \"$NEW_BIN\" ]; then")
    add("  v_w=$(which AdGuardHome 2>/dev/null | tr -d '[:space:]')")
    add("  [ -n \"$v_w\" ] && [ -f \"$v_w\" ] && NEW_BIN=\"$v_w\"")
    add("fi")
    add("VERIFY_OK=1")
    add("if [ -z \"$NEW_BIN\" ] || [ ! -f \"$NEW_BIN\" ]; then")
    add("  echo '   [verify] binary not found after upgrade' >> \"$LOG\"")
    add("  VERIFY_OK=0")
    add("else")
    add("  [ -x \"$NEW_BIN\" ] || chmod 755 \"$NEW_BIN\" 2>/dev/null")
    add("  if [ ! -x \"$NEW_BIN\" ]; then")
    add("    echo \"   [verify] binary not executable: $NEW_BIN\" >> \"$LOG\"")
    add("    VERIFY_OK=0")
    add("  fi")
    add("fi")
    add("NEW_VERSION=''")
    add("if [ \"$VERIFY_OK\" = \"1\" ]; then")
    add("  if \"$NEW_BIN\" --version 2>/dev/null | grep -q '.'; then")
    add("    NEW_VERSION=$(get_version \"$NEW_BIN\")")
    add("    [ -z \"$NEW_VERSION\" ] && NEW_VERSION='unknown'")
    add("    echo \"   new binary: $NEW_BIN ($NEW_VERSION)\" >> \"$LOG\"")
    add("  else")
    add("    echo \"   [verify] binary cannot run: $NEW_BIN\" >> \"$LOG\"")
    add("    VERIFY_OK=0")
    add("  fi")
    add("fi")
    add("")
    -- 失败判据必须同时看 UPGRADE_RC：只校验 VERIFY_OK 时，升级命令失败但旧二进制仍可执行
    -- 的情况会被判为成功 —— 跳过回滚、重启旧版本，却照样打印 "core upgrade done"，
    -- 前端据此提示用户「升级完成」。/ The failure test must include UPGRADE_RC: checking
    -- VERIFY_OK alone lets a failed upgrade survive as "success" whenever the old binary
    -- still runs — the rollback is skipped, the old build is restarted, and
    -- "core upgrade done" is still printed, so the UI reports a completed upgrade.
    add("if [ \"$VERIFY_OK\" != \"1\" ] || [ \"$UPGRADE_RC\" != \"0\" ]; then")
    add("  echo '>> Phase 4: rollback (verify failed)' >> \"$LOG\"")
    add("  if [ -n \"$BIN_PATH\" ] && [ -f \"$BACKUP_DIR/AdGuardHome\" ]; then")
    add("    svc stop >> \"$LOG\" 2>&1 || pkill -f AdGuardHome 2>/dev/null")
    add("    sleep 1")
    add("    mkdir -p \"$(dirname \"$BIN_PATH\")\"")
    add("    cp -a \"$BACKUP_DIR/AdGuardHome\" \"$BIN_PATH\" 2>/dev/null || cp \"$BACKUP_DIR/AdGuardHome\" \"$BIN_PATH\"")
    add("    chmod 755 \"$BIN_PATH\" 2>/dev/null")
    add("    echo \"   restored old binary: $BIN_PATH\" >> \"$LOG\"")
    add("    svc start >> \"$LOG\" 2>&1")
    add("    echo '   service restarted with old binary' >> \"$LOG\"")
    add("  else")
    add("    echo '   no backup to restore (was fresh install)' >> \"$LOG\"")
    add("  fi")
    add("  echo \"=== core upgrade FAILED: verify=$VERIFY_OK upgrade_rc=$UPGRADE_RC ===\" >> \"$LOG\"")
    add("  exit 2")
    add("fi")
    add("")
    add("echo '>> Phase 5: restart service' >> \"$LOG\"")
    add("svc restart >> \"$LOG\" 2>&1 || { svc stop >> \"$LOG\" 2>&1; sleep 1; svc start >> \"$LOG\" 2>&1; }")
    add("echo \"=== core upgrade done (v${OLD_VERSION:-none} -> v${NEW_VERSION:-?}) ===\" >> \"$LOG\"")

    -- 唯一路径（PID+时间戳+序号）：连点/并发不会覆盖正在执行的脚本；成功后脚本自删。
    -- unlink 后 sh 仍能读完自身，故自删安全。
    -- Unique path (PID+timestamp+seq): repeated/concurrent clicks cannot overwrite a running script;
    -- the script removes itself on success (an unlinked file stays readable by the sh holding it).
    local scrpath = unique_runner_path("/tmp/agh_core_upgrade_runner")

    -- 成功后删掉自身，避免 /tmp 里堆积历史 runner（失败时保留，便于排障）。
    -- 注意：scrpath 必须先声明再引用——Lua 的 local 从声明处才生效，写在前面会取到 nil 的全局。
    -- Remove itself on success so /tmp does not accumulate runners (kept on failure for diagnosis).
    -- Note: scrpath must be declared before use — a Lua local only takes effect at its declaration,
    -- so referencing it earlier reads the nil global instead.
    add("rm -f '" .. scrpath .. "' 2>/dev/null")

    local f = io.open(scrpath, "w")
    if not f then return false end
    f:write(table.concat(L, "\n"))
    f:close()
    os.execute("chmod 755 " .. scrpath)
    -- 注意：ShellRunner 脚本执行前清写 EXEC_LOG 由 shell 头部定义 / Note: the pre-exec EXEC_LOG truncation for ShellRunner is defined in the shell header
    -- stderr 必须并入 EXEC_LOG：否则脚本的解析/启动错误随 HTTP 连接丢弃，日志毫无痕迹（v2.5.6 norm_proxy case 语法错误的教训）
    -- stderr must land in EXEC_LOG: otherwise parse/startup errors vanish with the HTTP connection (v2.5.6 norm_proxy case-syntax lesson)
    os.execute("sh " .. scrpath .. " >> " .. EXEC_LOG .. " 2>&1 &")
    return true
end

function do_upgrade()
    resolve_proxy()
    local force = post_value("force")
    -- 必须把 runner 写入结果传出去：/tmp 满或只读时 launch_core_upgrade 返回 false，
    -- 早先无条件 success=true 会让前端弹「升级任务已启动」，随后日志轮询空转 300 秒
    -- 等一个永远不会出现的完成标记。/ The runner write result must be surfaced: when /tmp
    -- is full or read-only launch_core_upgrade returns false, and the old unconditional
    -- success=true made the UI claim the upgrade had started while the log poll spun for
    -- 300 s waiting for a completion marker that never arrives.
    local ok = launch_core_upgrade(force == "1")
    http.prepare_content("application/json")
    http.write_json({ success = ok, error = (not ok) and "failed to write the upgrade runner script" or nil })
end

function set_proxy()
    -- 接受复合规格：mirror|<prefix> / proxy|<addr> / ""（直连）；裸值按 mirror 兼容
    local proxy = post_value("proxy") or ""
    if not is_safe_spec(proxy) then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "invalid proxy" })
        return
    end
    local tmp = PROXY_CONF .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "write failed" })
        return
    end
    f:write("proxy=" .. proxy .. "\n")
    f:close()
    os.rename(tmp, PROXY_CONF)
    os.execute("chmod 644 " .. PROXY_CONF .. " 2>/dev/null")
    load_proxies()
    http.prepare_content("application/json")
    http.write_json({ success = true, proxy = PRIMARY_PROXY })
end

-- 删除（隐藏）一个预置镜像。value 必须与白名单字面量完全一致才落盘 —— 因此写入 hidden
-- 文件的内容永远是常量字符串，不存在通过该端点注入内容的可能。已持久化的代理规格若是
-- 被删除的那个，不受影响（仅从列表与候选中隐藏，等用户另选后自然失效）。
-- Remove (hide) a built-in mirror. The value must match a whitelist literal exactly before
-- anything is written, so the hidden file only ever receives constant strings — the endpoint
-- cannot be used to inject content. A persisted spec equal to the removed mirror keeps working;
-- it is merely hidden from the list/candidates until the user picks something else.
function del_proxy_builtin()
    local value = post_value("value") or ""
    local known = false
    for _, b in ipairs(PROXY_BUILTIN_MIRRORS) do
        if value == b then known = true break end
    end
    if not known then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "not a built-in mirror" })
        return
    end
    -- 已在清单中则幂等返回成功 / idempotent: already hidden -> report success
    for _, h in ipairs(get_hidden_builtins()) do
        if h == value then
            http.prepare_content("application/json")
            http.write_json({ success = true, hidden = get_hidden_builtins() })
            return
        end
    end
    local f = io.open(PROXY_HIDDEN, "a")
    if not f then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "write failed" })
        return
    end
    f:write(value .. "\n")
    f:close()
    os.execute("chmod 644 " .. PROXY_HIDDEN .. " 2>/dev/null")
    log_line("  [proxy] built-in mirror removed: " .. value)
    http.prepare_content("application/json")
    http.write_json({ success = true, hidden = get_hidden_builtins() })
end

-- 恢复全部预置镜像（删除 hidden 清单文件）。
-- Restore every built-in mirror (deletes the hidden list file).
function restore_proxy_builtins()
    if fs.access(PROXY_HIDDEN) then
        os.remove(PROXY_HIDDEN)
        log_line("  [proxy] built-in mirrors restored")
    end
    http.prepare_content("application/json")
    http.write_json({ success = true, hidden = {} })
end

function proxy_test()
    load_proxies()
    local proxy = post_value("proxy")
    if proxy == nil then proxy = PRIMARY_PROXY end
    if not is_safe_spec(proxy) then
        http.prepare_content("application/json")
        http.write_json({ ok = false, error = "invalid proxy" })
        return
    end
    local test_url = "https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/README.md"
    -- 按规格出命令：镜像=前缀拼接，全量代理=-x，直连=原样
    local target, pre = curl_conn(proxy, test_url)

    local cmd = "curl -m 8 -fsSL " .. pre .. "-o /dev/null -w 'TIME:%{time_total}' '" .. target .. "' 2>/dev/null; echo 'EXIT:'$?"
    local out = util.exec(cmd) or ""
    local latency_str = out:match("TIME:([%d%.]+)") or ""
    local exit_str = out:match("EXIT:(%d+)") or "1"
    local ok = (exit_str == "0")
    local latency = tonumber(latency_str)
    if latency then latency = math.floor(latency * 1000) end
    http.prepare_content("application/json")
    http.write_json({ ok = ok, latency = latency })
end

-- Extract the first scalar "key":"value" from a JSON blob (good enough for simple fields).
-- 从 JSON 中抽取第一个 "key":"value" 标量（适用于简单字段）。
local function _json_field(out, key)
    local pat = '"' .. key .. '"%s*:%s*"([^"]*)"'
    return out:match(pat)
end

-- Detect the router's egress public IP and region by querying several public geo-IP
-- services in order (each with a short timeout, retried once), stopping at the first that
-- replies. More endpoints + retries + a hard total-time cap make the probe robust when the
-- network is partially restricted (some geo-IP hosts blocked/unreachable).
-- is_cn: nil = unknown (all failed / no country), true = mainland CN, false = elsewhere.
-- 依次查询多个公开 geo-IP 服务（各自短超时、重试 1 次），取首个响应。端点更多 + 重试 + 总超时上限，
-- 使网络部分受限（部分 geo-IP 主机不可达）时仍更可能成功。is_cn：nil=未知，true=中国大陆，false=境外。
local GEO_APIS = {
    { url = "https://ip-api.com/json/?fields=status,message,country,countryCode,regionName,city,query", fmt = "ipapi" },
    { url = "https://ipinfo.io/json", fmt = "ipinfo" },
    { url = "https://api.ip.sb/geoip", fmt = "ipsb" },
    { url = "https://ipapi.co/json/", fmt = "ipapico" },
    { url = "https://api.myip.com", fmt = "myip" },
    { url = "https://extreme-ip-lookup.com/json", fmt = "extreme" },
    { url = "https://checkip.amazonaws.com", fmt = "iponly" },
    { url = "https://ifconfig.me/ip", fmt = "iponly" },
    { url = "https://icanhazip.com", fmt = "iponly" },
    { url = "https://api.ipify.org?format=json", fmt = "ipify" }
}

function geo_probe()
    local result = { ok = false, ip = "", country = "", country_code = "", region = "", city = "", is_cn = nil, source = "", tried = {}, errors = {}, curl = "yes" }
    -- util.exec 只回传 stdout：curl 不存在、SSL 失败、DNS 失败在界面上长得一模一样
    -- （都是「未能检测」），所以先把「有没有 curl」和「为什么失败」显式探一次并回传。
    -- util.exec returns stdout only, so "no curl", "SSL failure" and "DNS failure" all look
    -- identical in the UI ("could not detect"). Detect and report the real reason instead.
    local curl_path = util.exec("command -v curl 2>/dev/null") or ""
    curl_path = curl_path:gsub("%s+", "")
    if curl_path == "" then
        result.curl = "missing"
        table.insert(result.errors, "curl: command not found — install the 'curl' package")
        http.prepare_content("application/json")
        http.write_json(result)
        return
    end
    local start = os.time()
    for _, api in ipairs(GEO_APIS) do
        if os.difftime(os.time(), start) > 25 then break end
        local out = ""
        local rc = nil
        for _ = 1, 2 do
            -- 2>&1 + 追加 __RC__=<exit code>：stderr 里才是失败原因（SSL/DNS/HTTP 码），
            -- 退出码则区分「有输出但非 0」这类情况。两者一起回传给界面。
            -- Merge stderr and append the exit code; stderr carries the real reason (SSL/DNS/HTTP).
            local raw = util.exec("curl -fsSL --connect-timeout 4 --max-time 6 '" .. api.url .. "' 2>&1; printf '\\n__RC__=%s' \"$?\"") or ""
            rc = raw:match("__RC__=(%S+)")
            out = raw:gsub("%s*__RC__=%S+%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
            if #out >= 5 and rc == "0" then break end
        end
        local host = api.url:match("^https?://([^/]+)") or api.url
        table.insert(result.tried, host)
        if not (#out >= 5 and rc == "0") then
            local why = out
            if #why > 120 then why = why:sub(1, 120) end
            if #why > 0 then
                table.insert(result.errors, host .. ": rc=" .. (rc or "?") .. " " .. why)
            else
                table.insert(result.errors, host .. ": rc=" .. (rc or "?"))
            end
        end
        local ip
        if #out >= 5 and rc == "0" then
            local cc, country, region, city
            if api.fmt == "ipapi" then
                ip = _json_field(out, "query")
                country = _json_field(out, "country")
                cc = _json_field(out, "countryCode")
                region = _json_field(out, "regionName")
                city = _json_field(out, "city")
                if _json_field(out, "status") == "fail" then ip = nil end
            elseif api.fmt == "ipinfo" then
                ip = _json_field(out, "ip")
                cc = _json_field(out, "country")
                region = _json_field(out, "region")
                city = _json_field(out, "city")
            elseif api.fmt == "ipsb" then
                ip = _json_field(out, "ip")
                cc = _json_field(out, "country_code")
                country = _json_field(out, "country")
                region = _json_field(out, "region")
                city = _json_field(out, "city")
            elseif api.fmt == "ipapico" then
                ip = _json_field(out, "ip")
                cc = _json_field(out, "country_code")
                country = _json_field(out, "country_name") or _json_field(out, "country")
                region = _json_field(out, "region")
                city = _json_field(out, "city")
            elseif api.fmt == "myip" then
                ip = _json_field(out, "ip")
                cc = _json_field(out, "country_code")
                country = _json_field(out, "country")
            elseif api.fmt == "extreme" then
                ip = _json_field(out, "ip")
                cc = _json_field(out, "countryCode")
                country = _json_field(out, "country")
                region = _json_field(out, "region")
                city = _json_field(out, "city")
            elseif api.fmt == "iponly" then
                ip = out
            elseif api.fmt == "ipify" then
                ip = _json_field(out, "ip")
            end
            if ip and #ip > 0 then
                result.ip = ip
                result.country_code = cc or ""
                result.country = country or ""
                result.region = region or ""
                result.city = city or ""
                result.source = (api.url:match("^https?://([^/]+)") or "")
                result.ok = true
                local is_cn = nil
                if cc and cc:upper() == "CN" then
                    is_cn = true
                elseif (cc and #cc == 2) or (country and not (country:find("中国") or country:lower():find("china"))) then
                    is_cn = false
                end
                if country and (country:find("中国") or country:lower():find("china")) then
                    is_cn = true
                end
                result.is_cn = is_cn
                break
            end
        end
    end
    http.prepare_content("application/json")
    http.write_json(result)
end

function get_log()
    -- 1. 执行/升级日志 (EXEC_LOG)：面板各按钮后台动作 / 升级过程记录 / 1. Exec/upgrade log: backend actions of each dashboard button + upgrade process
    local exec_content = ""
    if fs.access(EXEC_LOG) then
        local data = fs.readfile(EXEC_LOG)
        if data and #data > 0 then
            exec_content = data
        end
    end

    -- 2. 系统/运行日志：优先 AdGuardHome 原生日志（截尾 100 行），否则从系统 logread 提取 / 2. System/runtime log: prefer AGH native log (last 100 lines), else system logread
    local run_log = ""
    local agh_logs = {
        "/opt/AdGuardHome/data/agh.log",
        "/var/log/AdGuardHome.log",
        "/tmp/AdGuardHome.log"
    }
    for _, lf in ipairs(agh_logs) do
        if fs.access(lf) then
            local data = fs.readfile(lf)
            if data and #data > 50 then
                run_log = util.exec("tail -n 100 '" .. lf .. "' 2>/dev/null") or data
                break
            end
        end
    end
    if run_log == "" then
        run_log = util.exec("logread -e 'AdGuardHome' 2>/dev/null | tail -n 50") or ""
        if run_log == "" then
            run_log = util.exec("logread 2>/dev/null | grep -i 'adguard' | tail -n 50") or ""
        end
    end

    -- 3. AdGuardHome 状态：版本 + 进程运行状态（前端「日志查看器」第一部分展示） / 3. AdGuardHome status: version + process state (shown in part 1 of the log viewer)
    local status = ""
    local bin_path = find_binary()
    if bin_path then
        local ver = util.exec(bin_path .. " --version 2>&1") or ""
        ver = ver:gsub("^%s+", ""):gsub("%s+$", "")
        status = ver
        local pid = get_core_pid(bin_path, find_init_script())
        if pid then
            status = status .. "\nPID: " .. (pid > 0 and tostring(pid) or "N/A") .. " (running)"
        else
            status = status .. "\nStatus: stopped"
        end
    end

    -- 分三段独立返回：前端各段固定位置渲染、互不干扰 / Return three separate fields so the frontend renders each in a fixed position, independently
    http.prepare_content("application/json")
    http.write_json({ status = status, exec_log = exec_content, system_log = run_log })
end

-- 清空中间层执行/升级日志（仅 EXEC_LOG）。 / Clear the middle-layer exec/upgrade log (EXEC_LOG only).
-- 注意：「系统/运行日志」（AGH 原生日志 + 系统 logread）属 AGH/系统自身，不在服务端删除； / Note: the "system/runtime log" (AGH native log + system logread) belongs to AGH/the system and is NOT deleted server-side;
-- 前端点击「清空日志」时只清视图显示，刷新后由 fetchLog 重新拉取继续显示。 / When the frontend clicks "Clear Log" it only clears the view; after refresh fetchLog re-pulls and the log shows again.
function clear_log()
    local f = io.open(EXEC_LOG, "w")
    if f then
        f:write("")
        f:close()
    end
    http.prepare_content("application/json")
    http.write_json({ success = true })
end

-- SemVer 解析/比较（正确排序预发布号，例如 2.6.0-beta.1 < 2.6.0）
-- SemVer parser & comparator (prerelease ordering correct, e.g. 2.6.0-beta.1 < 2.6.0)
-- 注意：Lua 模式匹配没有 ? 量词（那是 PCRE/Python 正则语法），必须用 Lua pattern。
-- NOTE: Lua patterns have NO `?` quantifier; use Lua pattern syntax.
local function parseSemVer(version)
    if not version then return nil end
    version = tostring(version):gsub("^v", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local major, minor, patch, rest = version:match("^(%d+)%.(%d+)%.(%d+)(.*)$")
    if not major then return nil end
    local pre = nil
    if rest and rest ~= "" then
        pre = rest:gsub("^%-", ""):gsub("%+.*$", "")
        if pre == "" then pre = nil end
    end
    return {
        major = tonumber(major) or 0,
        minor = tonumber(minor) or 0,
        patch = tonumber(patch) or 0,
        prerelease = pre
    }
end

local function split_prerelease(s)
    local parts = {}
    for part in (s or ""):gmatch("[^%.]+") do
        parts[#parts + 1] = part
    end
    return parts
end

-- SemVer 规则：逐段比较；数字段按数值比，非数字段按字典序；段数少者优先级更低。
-- SemVer rule: compare identifier by identifier; numeric by value, alphanumeric lexically;
-- a shorter set has lower precedence.
local function compare_prerelease(a, b)
    local pa, pb = split_prerelease(a), split_prerelease(b)
    local n = (#pa > #pb) and #pa or #pb
    for i = 1, n do
        local x, y = pa[i], pb[i]
        if x == nil then return -1 end
        if y == nil then return 1 end
        local nx, ny = tonumber(x), tonumber(y)
        if nx and ny then
            if nx ~= ny then return (nx < ny) and -1 or 1 end
        elseif x ~= y then
            return (x < y) and -1 or 1
        end
    end
    return 0
end

local function compareSemVer(a, b)
    local va, vb = parseSemVer(a), parseSemVer(b)
    if not va or not vb then return nil end
    if va.major ~= vb.major then return va.major < vb.major and -1 or 1 end
    if va.minor ~= vb.minor then return va.minor < vb.minor and -1 or 1 end
    if va.patch ~= vb.patch then return va.patch < vb.patch and -1 or 1 end
    if not va.prerelease and not vb.prerelease then return 0 end
    if not va.prerelease then return 1 end
    if not vb.prerelease then return -1 end
    return compare_prerelease(va.prerelease, vb.prerelease)
end
function check_dashboard_update()
    resolve_proxy()
    local time_str = os.date("%Y-%m-%d %H:%M:%S")
    local pinfo = (PRIMARY_PROXY ~= "") and PRIMARY_PROXY or "direct"
    local manifest_url = "https://raw.githubusercontent.com/" .. DASH_REPO .. "/" .. DASH_BRANCH .. "/manifest.json"
    TRY_LOG = EXEC_LOG
    log_start("[" .. time_str .. "] Check Dashboard update (proxy=" .. pinfo .. ")")
    local body = try_with_proxies(manifest_url, true)
    TRY_LOG = nil
    if not body or body == "" then
        log_line("  result: fetch failed")
        log_line("=== check done ===")
        http.prepare_content("application/json")
        http.write_json({
            current_version = get_installed_version(),
            latest_version = "",
            need_update = false,
            error = "fetch_failed"
        })
        return
    end
    -- 同上：版本号必须过白名单才继续（远端 manifest 可能被镜像/中间人篡改）
    -- As above: the version must pass the whitelist before it is used (a remote manifest
    -- can be tampered with by a mirror or a man-in-the-middle).
    local ver = safe_version(body:match('"version"%s*:%s*"([^"]+)"') or "")
    if ver == "" then
        log_line("  result: parse failed")
        log_line("=== check done ===")
        http.prepare_content("application/json")
        http.write_json({
            current_version = get_installed_version(),
            latest_version = "",
            need_update = false,
            error = "parse_failed"
        })
        return
    end
    log_line("  result: latest = " .. ver)
    log_line("=== check done ===")
    local cmp = compareSemVer(get_installed_version(), ver)
    local need = (cmp and cmp < 0) or false
    http.prepare_content("application/json")
    http.write_json({
        current_version = get_installed_version(),
        latest_version = ver,
        need_update = need
    })
end

function do_upgrade_dashboard()
    resolve_proxy()
    local ts = os.date("%Y%m%d_%H%M%S") or ("t" .. os.time())
    local backup_dir = "/root/agh_backup_dashboard_" .. ts
    local tmpdir = "/tmp/agh_dash_new_" .. ts
    local candidates_str = table.concat(PROXY_LIST, " ")
    -- 唯一路径：连点/并发不会覆盖正在执行的脚本（v2.6.3 的固定路径假设已废弃）
    -- Unique path: repeated/concurrent clicks cannot overwrite a running script (the v2.6.3
    -- fixed-path assumption is retired).
    local scrpath = unique_runner_path("/tmp/agh_dashboard_upgrade_runner")

    local L = {}
    local function add(line) L[#L + 1] = line end

    add("#!/bin/sh")
    add("TS=" .. ts)
    add("BACKUP_DIR='" .. backup_dir .. "'")
    add("TMPDIR='" .. tmpdir .. "'")
    add("BASE='https://raw.githubusercontent.com/" .. DASH_REPO .. "/" .. DASH_BRANCH .. "/'")
    add("PRIMARY_PROXY='" .. PRIMARY_PROXY .. "'")
    add("PROXY_MODE='" .. PRIMARY_MODE .. "'")
    add("PROXY_ADDR='" .. PRIMARY_ADDR .. "'")
    add("PROXY_CANDIDATES='" .. candidates_str .. "'")
    add("LOG='" .. EXEC_LOG .. "'")
    add("CHECKSUMS=\"$TMPDIR/checksums.sha256\"")
    add("")
    add([==[
# ── 统一网络出口：mirror=前缀拼接 / proxy=curl -x / direct=原样（URL 必须是第 1 个参数）──
norm_mirror() { case "$1" in */) printf '%s' "$1" ;; *) printf '%s/' "$1" ;; esac; }
dl_curl() {
  dc_spec="$1"; dc_url="$2"; shift 2
  case "$dc_spec" in
    ""|direct)  curl "$@" "$dc_url" ;;
    proxy\|*)   curl -x "${dc_spec#proxy|}" "$@" "$dc_url" ;;
    mirror\|*)  curl "$@" "$(norm_mirror "${dc_spec#mirror|}")$dc_url" ;;
    *)          curl "$@" "$(norm_mirror "$dc_spec")$dc_url" ;;
  esac
}
dl_disp() {
  case "$1" in
    ""|direct)  printf '%s' "$2" ;;
    proxy\|*)   printf '%s (proxy %s)' "$2" "${1#proxy|}" ;;
    mirror\|*)  printf '%s' "$(norm_mirror "${1#mirror|}")$2" ;;
    *)          printf '%s' "$(norm_mirror "$1")$2" ;;
  esac
}
]==])
    add("")
    add("mkdir -p \"$TMPDIR\"")
    add("cleanup() { rm -rf \"$TMPDIR\" 2>/dev/null; rm -f '" .. scrpath .. "' 2>/dev/null; }")
    add("trap 'cleanup' EXIT INT TERM")
    add("")
    add("verify_file() {")
    add("  v_path=\"$1\"; v_min=\"$2\"; v_kind=\"$3\"")
    add("  [ -f \"$v_path\" ] || { echo \"   [verify] not exist: $v_path\" >> \"$LOG\"; return 1; }")
    add("  [ -s \"$v_path\" ] || { echo \"   [verify] empty: $v_path\" >> \"$LOG\"; return 1; }")
    add("  v_sz=$(wc -c < \"$v_path\" 2>/dev/null | tr -d '[:space:]')")
    add("  [ -n \"$v_sz\" ] || v_sz=0")
    add("  [ \"$v_sz\" -ge \"$v_min\" ] 2>/dev/null || { echo \"   [verify] size $v_sz < $v_min: $v_path\" >> \"$LOG\"; return 1; }")
    add("  case \"$v_kind\" in")
    add("    lmo)")
    -- ⚠ 禁止用 od 做字节校验：OpenWrt 的 BusyBox 没有 od（install.sh 的端序判定注释
    --   早已写明「有 hexdump 而没有 od」），`2>/dev/null` 会把 "od: not found" 吞掉，
    --   v_hex 恒为空 → 任何合法 .lmo 都必然校验失败（v2.5.8/2.5.9 面板自升级 P0）。
    --   改用本脚本已强依赖的 sha256_of：对末 4 字节求摘要，与 "LMO\0" 的 sha256 比对。
    --   Never verify bytes with od here: OpenWrt's BusyBox ships no od (see the
    --   byte-order comment in install.sh), 2>/dev/null hides "od: not found", the
    --   digest stays empty and every valid .lmo fails. Hash the tail with sha256_of
    --   (already a hard dependency) and compare against the known digest of "LMO\0".
    add("      tail -c 4 \"$v_path\" > \"$v_path.mg\" 2>/dev/null")
    add("      v_magic=$(sha256_of \"$v_path.mg\")")
    add("      rm -f \"$v_path.mg\"")
    add("      [ \"$v_magic\" = \"a59288c31ccf3adb130ebef49d5815bd6c64e0ba6a93b6a17aeca9a9ba41432f\" ] || { echo \"   [verify] LMO magic bad: $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("    lua)")
    add("      grep -q 'function' \"$v_path\" 2>/dev/null || { echo \"   [verify] lua no 'function': $v_path\" >> \"$LOG\"; return 1; }")
    add("      grep -q 'list_backups' \"$v_path\" 2>/dev/null || { echo \"   [verify] lua 缺少备份 API (list_backups)，可能为代理缓存旧版: $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("    js)")
    add("      grep -q 'view.extend' \"$v_path\" 2>/dev/null || { echo \"   [verify] js no 'view.extend': $v_path\" >> \"$LOG\"; return 1; }")
    add("      grep -q 'fetchBackups' \"$v_path\" 2>/dev/null || { echo \"   [verify] js 缺少备份管理功能 (fetchBackups)，可能为代理缓存旧版: $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("    po)")
    add("      grep -q 'msgid' \"$v_path\" 2>/dev/null || { echo \"   [verify] po no 'msgid': $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("    json)")
    add("      grep -q '\"version\"' \"$v_path\" 2>/dev/null || { echo \"   [verify] json no 'version': $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("    menu)")
    add("      grep -q '\"view\"' \"$v_path\" 2>/dev/null || { echo \"   [verify] menu no 'view': $v_path\" >> \"$LOG\"; return 1; }")
    add("      grep -q 'adguardhome' \"$v_path\" 2>/dev/null || { echo \"   [verify] menu no 'adguardhome': $v_path\" >> \"$LOG\"; return 1; }")
    add("      ;;")
    add("  esac")
    add("  return 0")
    add("}")
    add("")
    add("sha256_of() {")
    add("  if command -v sha256sum >/dev/null 2>&1; then")
    add("    sha256sum \"$1\" 2>/dev/null | awk '{print $1}'")
    add("  elif command -v openssl >/dev/null 2>&1; then")
    add("    openssl sha256 \"$1\" 2>/dev/null | awk '{print $NF}'")
    add("  fi")
    add("}")
    add("check_sha() {")
    add("  c_src=\"$1\"; c_file=\"$2\"")
    add("  [ -f \"$CHECKSUMS\" ] || return 0")
    add("  c_exp=$(grep -F \" $c_src\" \"$CHECKSUMS\" 2>/dev/null | awk '{print $1}' | head -n1)")
    add("  [ -n \"$c_exp\" ] || return 0")
    add("  c_act=$(sha256_of \"$c_file\")")
    add("  [ -n \"$c_act\" ] || return 0")
    add("  if [ \"$c_exp\" != \"$c_act\" ]; then")
    add("    echo \"   [sha] 不匹配 $c_src (期望 $c_exp 实际 $c_act) — 可能代理缓存旧版\" >> \"$LOG\"")
    add("    return 1")
    add("  fi")
    add("  return 0")
    add("}")
    add("")
    add("")
    add("download_one() {")
    add("  d_src=\"$1\"; d_out=\"$2\"")
    add("  mkdir -p \"$(dirname \"$d_out\")\"")  -- 确保目标目录存在，避免 curl (23) write error / Ensure target dir exists to avoid curl (23) write error
    add("  d_rel=\"${BASE}${d_src}\"")
    add("  if [ -n \"$PROXY_ADDR\" ]; then")
    add("    echo \"   try: $(dl_disp \"$PRIMARY_PROXY\" \"$d_rel\")\" >> \"$LOG\"")
    add("    if dl_curl \"$PRIMARY_PROXY\" \"$d_rel\" -m 30 -fsSL -o \"$d_out\" 2>>\"$LOG\" && [ -s \"$d_out\" ]; then echo \"   ok: $d_src\" >> \"$LOG\"; return 0; fi")
    add("    echo \"   [download failed] selected connection ($PROXY_MODE $PROXY_ADDR) unreachable: $d_src\" >> \"$LOG\"")
    add("    return 1")
    add("  fi")
    add("  echo \"   try: $d_rel\" >> \"$LOG\"")
    add("  if dl_curl \"\" \"$d_rel\" -m 30 -fsSL -o \"$d_out\" 2>>\"$LOG\" && [ -s \"$d_out\" ]; then echo \"   ok: $d_src\" >> \"$LOG\"; return 0; fi")
    add("  echo \"   [download failed] direct unreachable: $d_src\" >> \"$LOG\"")
    add("  return 1")
    add("}")
    add("")
    add("DEPLOYED=''")
    add("rollback_all() {")
    add("  echo '>> auto rollback deployed files...' >> \"$LOG\"")
    add("  for r_f in $DEPLOYED; do")
    add("    r_b=\"$BACKUP_DIR$r_f\"")
    add("    if [ -f \"$r_b\" ]; then")
    add("      mkdir -p \"$(dirname \"$r_f\")\"")
    add("      cp -a \"$r_b\" \"$r_f\" 2>/dev/null || cp \"$r_b\" \"$r_f\"")
    add("      chmod 644 \"$r_f\" 2>/dev/null")
    add("      echo \"   restored: $r_f\" >> \"$LOG\"")
    add("    fi")
    add("  done")
    add("}")
    add("")
    add("deploy_one() {")
    add("  e_tmp=\"$1\"; e_dst=\"$2\"")
    add("  if [ -f \"$e_dst\" ]; then")
    add("    e_bdir=\"$BACKUP_DIR$(dirname \"$e_dst\")\"")
    add("    mkdir -p \"$e_bdir\"")
    add("    cp -a \"$e_dst\" \"$e_bdir/$(basename \"$e_dst\")\" 2>/dev/null || cp \"$e_dst\" \"$e_bdir/$(basename \"$e_dst\")\"")
    add("  fi")
    add("  mkdir -p \"$(dirname \"$e_dst\")\"")
    add("  if mv -f \"$e_tmp\" \"$e_dst\" 2>/dev/null; then")
    add("    chmod 644 \"$e_dst\" 2>/dev/null")
    add("    DEPLOYED=\"$DEPLOYED $e_dst\"")
    add("    echo \"   deployed: $e_dst\" >> \"$LOG\"")
    add("    return 0")
    add("  else")
    add("    echo \"   [mv failed]: $e_dst\" >> \"$LOG\"")
    add("    return 1")
    add("  fi")
    add("}")
    add("")
    add("fail_task() {")
    add("  f_reason=\"$1\"")
    add("  rollback_all")
    add("  echo \"=== dashboard upgrade FAILED: $f_reason ===\" >> \"$LOG\"")
    add("  if [ -d \"$BACKUP_DIR\" ] && [ -z \"$(ls -A \"$BACKUP_DIR\" 2>/dev/null)\" ]; then rm -rf \"$BACKUP_DIR\" 2>/dev/null; fi")
    add("  exit 2")
    add("}")
    add("")
    add("echo '=== Dashboard upgrade task started ===' > \"$LOG\"")
    add("echo '>> Phase 1: download & verify' >> \"$LOG\"")
    -- 拿不到指纹清单就必须中止，不能降级：清单缺失时 check_sha 会 return 0 直接放行，
    -- 只剩 grep 'fetchBackups' / 'list_backups' 这类弱语义指纹，伪造内容加一行即可通过。
    -- 宁可中止并回滚，也不能部署未经 sha256 比对的文件。
    -- A missing fingerprint manifest must abort, not degrade: check_sha returns 0 when the
    -- manifest is absent, leaving only weak grep fingerprints ('fetchBackups' /
    -- 'list_backups') that forged content can satisfy with a single extra line. Better to
    -- abort and roll back than to deploy files that were never sha256-compared.
    add("download_one 'checksums.sha256' \"$CHECKSUMS\" || fail_task 'download checksums.sha256 (refusing to deploy without sha256 verification)'")

    for i = 1, #DASH_FILES do
        local f = DASH_FILES[i]
        local tmp_path = tmpdir .. "/" .. f.base
        add("download_one '" .. f.src .. "' '" .. tmp_path .. "' || fail_task 'download " .. f.src .. "'")
        add("verify_file '" .. tmp_path .. "' " .. tostring(f.min_size) .. " " .. f.kind .. " || fail_task 'verify " .. f.src .. "'")
        add("check_sha '" .. f.src .. "' '" .. tmp_path .. "' || fail_task 'sha " .. f.src .. "'")
    end

    add("echo '>> Phase 2: backup & deploy' >> \"$LOG\"")
    -- 从已下载的 manifest.json 读版本号 → 视图 JS 部署为版本化文件名（禁点号，见 DASH_FILES 注释）。
    -- 读不到版本号则整体失败（宁可失败回滚，也不能落下一个与 menu.d 不配套的部署）。
    -- Read the version from the downloaded manifest.json -> the view JS deploys under a
    -- version-named file (no dots, see DASH_FILES). If the version cannot be read, fail the
    -- whole task: a deployment not paired with menu.d is worse than a failed upgrade.
    add([==[
NEW_VER_RAW=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$TMPDIR/manifest.json" 2>/dev/null | head -n1)
NEW_VER=$(printf '%s' "$NEW_VER_RAW" | sed 's/^v//; s/[^0-9A-Za-z._-]//g; s/\./_/g')
if [ -z "$NEW_VER" ]; then echo '   [error] cannot read version from the downloaded manifest' >> "$LOG"; exit 1; fi
NEW_DST_JS="/www/luci-static/resources/view/adguardhome/dashboard_v${NEW_VER}.js"
echo ">> target view file: $NEW_DST_JS" >> "$LOG"
]==])
    for i = 1, #DASH_FILES do
        local f = DASH_FILES[i]
        local tmp_path = tmpdir .. "/" .. f.base
        if f.kind == "js" then
            -- 视图 JS：部署为运行时计算的版本化路径 / View JS: deploy under the runtime-computed versioned path
            add("deploy_one '" .. tmp_path .. "' \"$NEW_DST_JS\" || fail_task 'deploy " .. f.src .. "'")
        else
            add("deploy_one '" .. tmp_path .. "' '" .. f.dst .. "' || fail_task 'deploy " .. f.src .. "'")
        end
    end

    -- menu.d 的视图路径改写为本次部署的版本化文件名（同时兼容两种历史形态：固定名
    -- "adguardhome/dashboard" 与旧版本化名 "adguardhome/dashboard_vX_Y_Z"），并清理旧版本 JS。
    -- Rewrite menu.d's view path to this deployment's versioned filename (both historical
    -- shapes accepted: the fixed name and a previous versioned name), then remove old view JS.
    add("sed -i \"s#\\\"adguardhome/dashboard[_a-zA-Z0-9]*\\\"#\\\"adguardhome/dashboard_v${NEW_VER}\\\"#\" /usr/share/luci/menu.d/luci-app-adguardhome-dashboard.json")
    add("grep -q \"adguardhome/dashboard_v${NEW_VER}\" /usr/share/luci/menu.d/luci-app-adguardhome-dashboard.json || fail_task 'rewrite menu.d view path'")
    add("for _oldjs in /www/luci-static/resources/view/adguardhome/dashboard*.js; do")
    add("  [ -f \"$_oldjs\" ] || continue")
    add("  [ \"$_oldjs\" = \"$NEW_DST_JS\" ] && continue")
    add("  rm -f \"$_oldjs\"")
    add("  echo \"   removed old view file: $_oldjs\" >> \"$LOG\"")
    add("done")

    -- 阶段2.5: 在备份目录生成 restore.sh（与 install.sh 的 restore 逻辑一致） / Phase 2.5: generate restore.sh in the backup dir (consistent with install.sh's restore logic)
    add("mkdir -p \"$BACKUP_DIR\"")
    add("echo '>> Phase 2.5: generate restore.sh in backup dir' >> \"$LOG\"")
    local restore_lines = {
        "#!/bin/sh",
        "# 一键恢复面板到本次升级前的状态",
        "# 备份目录: " .. backup_dir,
        "# 仅恢复 6 个面板文件，不涉及 AdGuardHome 核心",
        "set -u",
        "BACKUP_DIR='" .. backup_dir .. "'",
        "",
        "restore_one() {",
        "  r_rel=\"$1\"; r_dst=\"$2\"; r_src=\"$BACKUP_DIR/$r_rel\"",
        "  if [ -f \"$r_src\" ]; then",
        "    mkdir -p \"$(dirname \"$r_dst\")\"",
        "    cp -a \"$r_src\" \"$r_dst\" 2>/dev/null || cp \"$r_src\" \"$r_dst\"",
        "    chmod 644 \"$r_dst\" 2>/dev/null",
        "    echo \"  restored: $r_dst\"",
        "  else",
        "    echo \"  (skip) no backup: $r_rel\"",
        "  fi",
        "}",
        "",
        "echo \"=== Restore dashboard from $BACKUP_DIR ===\"",
        "echo '>> 恢复面板文件...'",
    }
    -- 按 DASH_FILES 的 dst -> 相对 BACKUP_DIR 的 rel 映射 / Build the dst -> relative-to-BACKUP_DIR rel mapping from DASH_FILES
    for i = #DASH_FILES, 1, -1 do
        local f = DASH_FILES[i]
        -- dst 形如 /usr/lib/lua/luci/controller/adguardhome.lua / dst looks like /usr/lib/lua/luci/controller/adguardhome.lua
        -- rel 是 BACKUP_DIR 下相对路径（deploy_one 已按原 dst 完整路径备份） / rel is the relative path under BACKUP_DIR (deploy_one already backed up by the full original dst path)
        local rel = f.dst  -- deploy_one 备份时用 "$BACKUP_DIR$e_dst" 作目标，所以 rel = e_dst
        if f.kind == "js" then
            -- 视图 JS 的实际 dst 在运行时才知道（版本化文件名）→ 先写占位符，
            -- restore.sh 落盘后由运行中的 runner 用 $NEW_DST_JS 替换（见下方 sed）。
            -- The view JS's actual dst is only known at runtime (version-named file) -> emit a
            -- placeholder and let the running runner replace it with $NEW_DST_JS (sed below).
            table.insert(restore_lines, "restore_one '__AGH_JS_DST__' '__AGH_JS_DST__'")
        else
            table.insert(restore_lines, string.format("restore_one '%s' '%s'", rel, f.dst))
        end
    end
    table.insert(restore_lines, "")
    table.insert(restore_lines, "echo '>> 清理缓存并重启服务...'")
    table.insert(restore_lines, "rm -rf /tmp/luci-* 2>/dev/null")
    table.insert(restore_lines, "rm -f /tmp/luci-indexcache.* /tmp/luci-modulecache.* 2>/dev/null")
    table.insert(restore_lines, "find /tmp -name '*.luac' -delete 2>/dev/null")
    table.insert(restore_lines, "/etc/init.d/rpcd restart 2>/dev/null")
    table.insert(restore_lines, "/etc/init.d/uhttpd restart 2>/dev/null")
    table.insert(restore_lines, "echo '=== 恢复完成（仅面板文件，AGH 核心未受影响）==='")
    table.insert(restore_lines, "echo '请刷新浏览器查看效果。'")
    local restore_body = table.concat(restore_lines, "\n")
    -- 用 cat <<'EOF' 避免变量被 shell 解析（restore_body 内含 $ 需原样写入） / Use cat <<'EOF' to prevent shell variable expansion (restore_body contains $ that must be written verbatim)
    add("cat > \"$BACKUP_DIR/restore.sh\" <<'AGH_RESTORE_EOF'")
    add(restore_body)
    add("AGH_RESTORE_EOF")
    add("chmod 755 \"$BACKUP_DIR/restore.sh\" 2>/dev/null")
    -- 把视图 JS 占位符替换成本次部署的版本化路径（restore.sh 里单引号包裹，路径无单引号字符）
    -- Replace the view JS placeholder with this deployment's versioned path (single-quoted in
    -- restore.sh; the path cannot contain a single quote).
    add("sed -i \"s#__AGH_JS_DST__#$NEW_DST_JS#g\" \"$BACKUP_DIR/restore.sh\"")
    add("grep -q \"$NEW_DST_JS\" \"$BACKUP_DIR/restore.sh\" || echo '   [warn] restore.sh JS placeholder not replaced' >> \"$LOG\"")
    add("echo \"   restore.sh generated: $BACKUP_DIR/restore.sh\" >> \"$LOG\"")

    add("echo '>> Phase 3: clear cache & restart services' >> \"$LOG\"")
    add("rm -rf /tmp/luci-* 2>/dev/null || true")
    add("rm -f /tmp/luci-indexcache.* /tmp/luci-modulecache.* 2>/dev/null || true")
    add("find /tmp -name '*.luac' -delete 2>/dev/null || true")
    add("/etc/init.d/rpcd restart 2>/dev/null >> \"$LOG\" 2>&1 || true")
    add("/etc/init.d/uhttpd restart 2>/dev/null >> \"$LOG\" 2>&1 || true")
    add("echo '=== dashboard upgrade done (v" .. get_installed_version() .. " -> upstream) ===' >> \"$LOG\"")
    local f = io.open(scrpath, "w")
    if not f then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "script write failed" })
        return
    end
    f:write(table.concat(L, "\n"))
    f:close()
    os.execute("chmod 755 " .. scrpath)
    -- stderr 必须并入 EXEC_LOG，否则解析/启动错误随 HTTP 连接丢弃（同 launch_core_upgrade）
    -- stderr must land in EXEC_LOG so parse/startup errors are visible (same as launch_core_upgrade)
    os.execute("sh " .. scrpath .. " >> " .. EXEC_LOG .. " 2>&1 &")
    http.prepare_content("application/json")
    http.write_json({ success = true })
end

-- 备份根目录 / Backup root directory
local BACKUP_ROOT = "/root"
local BACKUP_PREFIX = "agh_backup_"

-- 列出所有 /root/agh_backup_* 备份目录（install / core / dashboard） / List all /root/agh_backup_* backup dirs (install / core / dashboard)
function list_backups()
    local backups = {}
    local handle = io.popen("ls -d " .. BACKUP_ROOT .. "/" .. BACKUP_PREFIX .. "* 2>/dev/null")
    if not handle then
        http.prepare_content("application/json")
        http.write_json({ backups = {} })
        return
    end
    for line in handle:lines() do
        local name = line:match("^.+/" .. BACKUP_PREFIX .. "(.+)$") or ""
        local btype = name:match("^([a-z]+)_") or "unknown"
        -- 兼容历史命名：install.sh 只在「已存在旧面板文件」时才创建备份目录（全新安装只打印
        -- "Fresh install detected"，不会产生任何备份），因此历史上所有 agh_backup_install_*
        -- 本质都是面板升级，统一按面板升级展示。目录名保持原样，restore.sh / 删除 / 恢复均不受影响。
        -- Legacy naming: install.sh only ever creates a backup dir when panel files already exist
        -- (a fresh install just logs "Fresh install detected" and writes no backup), so every
        -- historical agh_backup_install_* is in fact a panel upgrade — report it as one. The
        -- directory name is left untouched; restore.sh / delete / restore are unaffected.
        if btype == "install" then btype = "dashboard" end
        -- 时间戳在 <type>_ 前缀之后（如 install_20260826_123501），精确匹配 YYYYMMDD_HHMMSS，并去掉可能带入的前导分隔符 / The timestamp sits after the <type>_ prefix (e.g. install_20260826_123501); match YYYYMMDD_HHMMSS precisely and strip any leading separator
        local ts_raw = name:match("(%d%d%d%d%d%d%d%d_%d%d%d%d%d%d)$")
            or name:match("([0-9_%-]+)$") or ""
        ts_raw = ts_raw:gsub("^[_%-]+", "")
        local ts = ts_raw
        -- 把 20260826_123501 格式化为人读形式 2026-08-26 12:35:01 / format 20260826_123501 -> 2026-08-26 12:35:01
        if ts_raw:match("^%d%d%d%d%d%d%d%d_%d%d%d%d%d%d$") then
            ts = string.sub(ts_raw, 1, 4) .. "-" .. string.sub(ts_raw, 5, 6) .. "-" .. string.sub(ts_raw, 7, 8)
               .. " " .. string.sub(ts_raw, 10, 11) .. ":" .. string.sub(ts_raw, 12, 13) .. ":" .. string.sub(ts_raw, 14, 15)
        end
        local restore = line .. "/restore.sh"
        local has_restore = fs.access(restore) and true or false
        -- 核心备份的实际布局是 $BACKUP_DIR/AdGuardHome（见 launch_core_upgrade 的
        -- cp -a "$BIN_PATH" "$BACKUP_DIR/AdGuardHome"），没有 core/ 子目录；早先查
        -- dir/core/AdGuardHome 导致「含核心」列恒为否。两种布局都认，兼容历史目录。
        -- Core backups actually lay out as $BACKUP_DIR/AdGuardHome (see the
        -- cp -a "$BIN_PATH" "$BACKUP_DIR/AdGuardHome" in launch_core_upgrade) — there is no
        -- core/ subdirectory; querying dir/core/AdGuardHome made the "includes core" column
        -- always false. Both layouts are accepted, so historical dirs stay compatible.
        local has_core = (fs.access(line .. "/AdGuardHome") or fs.access(line .. "/core/AdGuardHome")) and true or false
        -- 备份内容的版本号：历史备份目录里没有版本标记文件，只能从内容反解——面板备份读
        -- manifest.json（两种布局：面板按钮升级按完整 dst 路径存，install.sh 按短相对路径存），
        -- 读不到再从 dashboard.js 解析 DASHBOARD_VIEW_VERSION；核心备份执行备份副本的
        -- --version（与 install.sh 安装自检同一信任级别，--version 不碰配置、瞬间返回）。
        -- 这样不引入任何新备份格式，老的既有备份也能直接显示版本。
        -- Backup content version: historical backup dirs carry no version marker file, so the
        -- version is recovered from the content itself — panel backups read manifest.json (two
        -- layouts: the panel-button runner stores full dst paths, install.sh stores short
        -- relative paths), falling back to parsing DASHBOARD_VIEW_VERSION out of dashboard.js;
        -- core backups run --version on the backed-up copy (same trust level as install.sh's
        -- self-check; --version touches no config and returns instantly). No new backup format
        -- is introduced, and pre-existing backups show their version too.
        local bver = ""
        local manifest_paths = {
            line .. "/usr/share/adguardhome-dashboard/manifest.json",
            line .. "/adguardhome-dashboard/manifest.json",
            line .. "/manifest.json"
        }
        for mi = 1, #manifest_paths do
            if bver == "" and fs.access(manifest_paths[mi]) then
                local mc = util.exec("cat '" .. manifest_paths[mi] .. "' 2>/dev/null") or ""
                bver = mc:match('"version"%s*:%s*"([^"]+)"') or ""
            end
        end
        if bver == "" then
            -- v2.8.0 起视图 JS 按版本命名（dashboard_vX_Y_Z.js）→ 两种布局都用 glob 匹配全部
            -- dashboard*.js，逐个尝试解析；目录里可能有多个（历史遗留），任一解析成功即用。
            -- Since v2.8.0 the view JS is version-named (dashboard_vX_Y_Z.js) -> glob every
            -- dashboard*.js under both layouts and try each; multiple files may exist in
            -- historical dirs, the first successful parse wins.
            local js_dirs = {
                line .. "/www/luci-static/resources/view/adguardhome",
                line .. "/view/adguardhome"
            }
            for ji = 1, #js_dirs do
                if bver == "" and fs.access(js_dirs[ji]) then
                    local gl = io.popen("ls '" .. js_dirs[ji] .. "/dashboard'*.js 2>/dev/null")
                    if gl then
                        for jline in gl:lines() do
                            local jc = util.exec("cat '" .. jline .. "' 2>/dev/null") or ""
                            bver = jc:match('DASHBOARD_VIEW_VERSION%s*=%s*"([^"]+)"') or ""
                            if bver ~= "" then break end
                        end
                        gl:close()
                    end
                end
            end
        end
        if bver == "" and fs.access(line .. "/AdGuardHome") then
            local cv = util.exec("'" .. line .. "/AdGuardHome' --version 2>/dev/null") or ""
            bver = cv:match("(v%d[%w.%-]*)") or ""
        end
        -- 统计文件数和总大小 / Count files and total size
        local count_out = util.exec("find '" .. line .. "' -type f 2>/dev/null | wc -l") or "0"
        local file_count = tonumber(count_out:match("(%d+)")) or 0
        local size_out = util.exec("du -sh '" .. line .. "' 2>/dev/null | awk '{print $1}'") or "?"
        local size = size_out:gsub("%s+", "")
        table.insert(backups, {
            dir = line,
            name = name,
            type = btype,
            version = bver,
            timestamp = ts,
            file_count = file_count,
            size = size,
            has_restore = has_restore,
            has_core = has_core
        })
    end
    handle:close()
    table.sort(backups, function(a, b) return a.dir > b.dir end)
    http.prepare_content("application/json")
    http.write_json({ backups = backups })
end

-- 从指定备份目录恢复（优先执行备份目录内的 restore.sh，没有则报错） / Restore from the given backup dir (prefer the backup's own restore.sh; error if absent)
function restore_backup()
    local dir = post_value("dir") or ""
    -- 安全检查：必须在 /root/agh_backup_* 下，禁止路径穿越 / Security check: must be under /root/agh_backup_*; forbid path traversal
    if not dir:match("^/root/agh_backup_[%w_-]+$") then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "invalid backup directory" })
        return
    end
    if not fs.access(dir) then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "backup directory not found" })
        return
    end
    local restore_script = dir .. "/restore.sh"
    if not fs.access(restore_script) then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "no restore.sh in this backup (可能是面板/核心升级的备份，仅 install 备份支持一键恢复)" })
        return
    end
    -- 后台执行恢复脚本，输出写入执行日志（EXEC_LOG），前端 startLogPolling 轮询检测 / Run the restore script in the background; output goes to EXEC_LOG; the frontend startLogPolling polls for completion
    -- 注意：必须与前端 confirmRestore 的完成判定一致（检测 '=== Restore from /root/agh_backup'） / Note: must match the frontend confirmRestore completion check (detects '=== Restore from /root/agh_backup')
    -- v2.8.0 起视图 JS 按版本命名且 menu.d 的 path 指向它；旧格式备份（v2.8.0 之前生成）只含
    -- 固定名 dashboard.js、没有 menu.d —— 恢复后 menu.d 仍指向版本化文件名，与新面板内容不配。
    -- 这里用包装脚本统一兜底：备份里含固定名 JS（旧格式）或 menu.d 目标缺失时，把 path 改回
    -- 固定名并重启 uhttpd；新格式备份（含 menu.d + 版本化 JS 成对）自动跳过。
    -- Since v2.8.0 the view JS is version-named and menu.d points at it, while legacy backups
    -- (generated before v2.8.0) only carry the fixed-name dashboard.js and no menu.d — after
    -- such a restore menu.d would still name the versioned file, mismatching the restored
    -- content. A wrapper realigns uniformly: if the backup contains a fixed-name JS (legacy
    -- layout) or menu.d's target is missing, the path is rewritten back to the fixed name and
    -- uhttpd restarted; new-format backups (paired menu.d + versioned JS) are skipped.
    local wrap = "/tmp/agh_restore_wrap.sh"
    local wf = io.open(wrap, "w")
    if not wf then
        -- 包装脚本写不出来时降级为直接执行（对齐是尽力而为，恢复本身不能因此失败）
        -- If the wrapper cannot be written, degrade to running the bare script (alignment is
        -- best-effort; the restore itself must not fail because of it).
        log_start("=== Restore from " .. dir .. " ===")
        os.execute("sh " .. restore_script .. " >> " .. EXEC_LOG .. " 2>&1 &")
        http.prepare_content("application/json")
        http.write_json({ success = true })
        return
    end
    wf:write("#!/bin/sh\n")
    wf:write("sh " .. restore_script .. "\n")
    -- ⚠ 下面的 shell 片段不能用 Lua 长括号 [[...]]：sed 模式里的 [[:space:]] 含 "]]"，
    --   会在长括号里提前终止字符串（luac 报 unexpected symbol）。改用普通转义字符串。
    --   The shell snippet below must NOT use a Lua long bracket [[...]]: the sed pattern's
    --   [[:space:]] contains "]]", which would terminate the long string early (luac:
    --   unexpected symbol). Normal escaped strings instead.
    wf:write("_bdir='" .. dir .. "'\n")
    wf:write("_md='/usr/share/luci/menu.d/luci-app-adguardhome-dashboard.json'\n")
    wf:write("_jdir='/www/luci-static/resources/view/adguardhome'\n")
    wf:write("_oldfix=''\n")
    wf:write("[ -f \"$_bdir/www/luci-static/resources/view/adguardhome/dashboard.js\" ] && _oldfix='legacy'\n")
    wf:write("[ -z \"$_oldfix\" ] && [ -f \"$_bdir/view/adguardhome/dashboard.js\" ] && _oldfix='legacy'\n")
    wf:write("if [ -f \"$_md\" ]; then\n")
    wf:write("  _cur=$(sed -n 's#.*\"path\"[[:space:]]*:[[:space:]]*\"\\(adguardhome/dashboard[^\"]*\\)\".*#\\1#p' \"$_md\" | head -n1)\n")
    wf:write("  _tgt=\"$_jdir/${_cur#adguardhome/}.js\"\n")
    wf:write("  if [ -n \"$_cur\" ] && { [ \"$_oldfix\" = 'legacy' ] || [ ! -f \"$_tgt\" ]; }; then\n")
    wf:write("    case \"$_cur\" in\n")
    wf:write("      adguardhome/dashboard) : ;;\n")
    wf:write("      *)\n")
    wf:write("        if [ -f \"$_jdir/dashboard.js\" ]; then\n")
    wf:write("          sed -i \"s#\\\"$_cur\\\"#\\\"adguardhome/dashboard\\\"#\" \"$_md\"\n")
    wf:write("          echo '>> realigned menu.d view path to the restored dashboard.js'\n")
    wf:write("          rm -f /tmp/luci-indexcache.* /tmp/luci-modulecache.* 2>/dev/null\n")
    wf:write("          /etc/init.d/uhttpd restart 2>/dev/null\n")
    wf:write("        fi\n")
    wf:write("        ;;\n")
    wf:write("    esac\n")
    wf:write("  fi\n")
    wf:write("fi\n")
    wf:close()
    log_start("=== Restore from " .. dir .. " ===")
    os.execute("sh " .. wrap .. " >> " .. EXEC_LOG .. " 2>&1 &")
    http.prepare_content("application/json")
    http.write_json({ success = true })
end

-- 删除指定备份目录 / Delete the specified backup directory
function delete_backup()
    local dir = post_value("dir") or ""
    if not dir:match("^/root/agh_backup_[%w_-]+$") then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "invalid backup directory" })
        return
    end
    if not fs.access(dir) then
        http.prepare_content("application/json")
        http.write_json({ success = false, error = "backup directory not found" })
        return
    end
    util.exec("rm -rf '" .. dir .. "' 2>&1")
    -- 判据就是「删完还在不在」。早先写成 fs.access(dir) and false or true，
    -- 这是恒真的：(x and false) 得到 false，(false or true) 又得到 true，
    -- 于是 rm 失败也报成功；同理 ok and nil or X 恒为 X，成功时也会带上 error。
    -- The test is simply "does it still exist". The old fs.access(dir) and false or true
    -- was always true — (x and false) is false and (false or true) is true — so a failed
    -- rm still reported success, and ok and nil or X always yielded the error string too.
    local ok = not fs.access(dir)
    http.prepare_content("application/json")
    http.write_json({ success = ok, error = (not ok) and "delete failed" or nil })
end
