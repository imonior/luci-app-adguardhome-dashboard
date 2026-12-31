'use strict';
'require view';
'require ui';
'require request';

/* 本视图 JS 的版本（与发布版本保持一致；升级时需随 manifest.json 同步 bump）。
 * 用于「防旧视图」自修复：若服务端版本与此不一致，说明浏览器在跑缓存的旧 JS，自动清缓存硬重载。
 * Version of THIS view JS (keep in sync with the release version / manifest.json when bumping).
 * Drives the anti-stale-view self-heal: a server version mismatch means a cached old JS is running. */
var DASHBOARD_VIEW_VERSION = "2.8.2";
/* 本视图 JS 的部署路径（自修复时用于绕过 HTTP 缓存重新拉取自己）
 * Deployed path of this view JS (used by the self-heal to re-fetch itself past the HTTP cache). */

/* ── Client-side translation fallback ── */
var _EN = {
    'AdGuard Home 控制中心': 'AdGuard Home Control Center',
    '实时状态监控 · 服务控制 · 日志查看 · 一键升级': 'Status Monitoring · Service Control · Log Viewer · One-click Upgrade',
    '实时仪表盘': 'Live Dashboard',
    '核心部署': 'Core Deployment',
    '核心版本': 'Core Version',
    '服务状态': 'Service Status',
    '运行状态': 'Running Status',
    'Web 端口': 'Web Port',
    '管理入口': 'Management URL',
    '服务控制台': 'Service Console',
    'AdGuardHome 版本': 'AdGuardHome Version',
    '日志查看器': 'Log Viewer',
    'AdGuardHome 状态': 'AdGuardHome Status',
    '执行 / 升级日志': 'Exec / Upgrade Log',
    '系统 / 运行日志': 'System / Runtime Log',
    '无状态信息': 'No status info',
    '启动服务': 'Start Service',
    '重启服务': 'Restart Service',
    '停止服务': 'Stop Service',
    '注册系统服务': 'Register System Service',
    '检查 AdGuardHome 更新': 'Check AdGuardHome Update',
    '检查 AdGuardHome 更新中...': 'Checking AdGuardHome Update...',
    '检查失败': 'Check failed',
    '升级 AdGuardHome': 'Upgrade AdGuardHome',
    '强制重装核心': 'Force Reinstall Core',
    '刷新日志': 'Refresh Log',
    '执行中...': 'Processing...',
    '操作执行成功': 'Operation succeeded',
    '操作失败: ': 'Operation failed: ',
    '未知错误': 'Unknown error',
    '执行异常: ': 'Execution error: ',
    '确认升级': 'Confirm Upgrade',
    '确认强制重装': 'Confirm Force Reinstall',
    '将下载并安装最新版本的 AdGuard Home 核心。升级期间服务可能短暂中断。': 'Will download and install the latest AdGuard Home core. Service may be briefly interrupted.',
    '将强制下载在线最新版本并覆盖安装当前版本。升级期间服务将中断。': 'Will force download and reinstall the latest version. Service will be interrupted.',
    '取消': 'Cancel',
    '升级任务已启动，请在下方日志查看器中查看进度': 'Upgrade started, check progress in the log viewer below',
    '强制重装任务已启动，请在下方日志查看器中查看进度': 'Force reinstall started, check progress in the log viewer below',
    '升级任务启动失败': 'Upgrade failed to start',
    '升级完成，正在刷新页面...': 'Upgrade completed, reloading page...',
    '未检查': 'Not checked',
    '暂无日志': 'No logs available',
    '获取日志失败': 'Failed to get logs',
    '未知': 'Unknown',
    '服务未启动': 'Service not started',
    '暂无状态': 'No status',
    '当前控制模式：': 'Control mode: ',
    'Init.d 系统服务级调用': 'Init.d System Service',
    'AdGuardHome 二进制直接控制（命令保底）': 'Binary Direct Control (Fallback)',
    '当前 AdGuardHome 版本：': 'Current AdGuardHome Version: ',
    'AdGuardHome 最新版本：': 'AdGuardHome Latest Version: ',
    '仅支持稳定版（stable）渠道升级；不会切换到 beta/edge 渠道。': 'Stable (release) channel upgrade only — this panel does not switch to or pull from beta/edge channels.',
    '✔ 已下载': '✔ Installed',
    '✖ 未安装': '✖ Not installed',
    '下载安装': 'Download & Install',
    '下载安装 AdGuard Home': 'Download & Install AdGuard Home',
    '将从 GitHub 官方脚本下载安装 AdGuard Home 核心。安装期间请保持网络连接。': 'Will download and install AdGuard Home core from the official GitHub script. Please keep network connection stable.',
    '确认安装': 'Confirm Install',
    '安装任务已启动，请在下方日志查看器中查看进度': 'Install task started, check progress in the log viewer below',
    '安装任务启动失败': 'Install task failed to start',
    '✔ 已安装系统服务': '✔ System service installed',
    '开机自启': 'Boot autostart',
    '—（未注册服务）': '— (service not registered)',
    '✔ 已启用开机自启': '✔ Boot autostart enabled',
    '✖ 未启用开机自启': '✖ Boot autostart disabled',
    '启用开机自启动': 'Enable boot autostart',
    '已启用开机自启': 'Boot autostart enabled',
    '已关闭开机自启': 'Boot autostart disabled',
    '● 正在运行': '● Running',
    '■ 已停止': '■ Stopped',
    'AdGuardHome 已是最新版本': 'AdGuardHome is up to date',
    '网络代理': 'Network Proxy',
    '直连 (Direct)': 'Direct',
    '测试': 'Test',
    '测试所有': 'Test All',
    '测试中...': 'Testing...',
    '可用': 'Available',
    '不可用': 'Unavailable',
    '测试失败': 'Test failed',
    '地址不能为空': 'URL cannot be empty',
    '毫秒': 'ms',
    '面板版本': 'Dashboard Version',
    '检查面板更新': 'Check Dashboard',
    '检查面板更新中...': 'Checking Dashboard Update...',
    '升级面板': 'Upgrade Dashboard',
    '面板最新版本：': 'Latest: ',
    '当前面板版本：': 'Current: ',
    '面板已是最新版本': 'Dashboard is up to date',
    '升级面板任务已启动，请在下方日志查看器中查看进度': 'Dashboard upgrade started, check progress in the log viewer below',
    '确认升级面板': 'Confirm Dashboard Upgrade',
    '将从 GitHub 下载并部署最新版面板文件。期间 LuCI 会短暂重启。': 'Will download and deploy the latest dashboard files from GitHub. LuCI will briefly restart.',
    '面板升级任务启动失败': 'Dashboard upgrade failed to start',
    '升级失败，已自动回滚；请检查日志与代理设置': 'Upgrade failed and auto-rolled back; please check logs and proxy settings',
    '备份管理': 'Backup Management',
    '刷新备份': 'Refresh Backups',
    '列出 /root/agh_backup_* 备份目录，可恢复或删除': 'List /root/agh_backup_* backup directories, can restore or delete',
    '点击「刷新备份」加载列表': 'Click "Refresh Backups" to load list',
    '加载中...': 'Loading...',
    '加载失败': 'Load failed',
    '暂无备份目录（/root/agh_backup_*）': 'No backup directories (/root/agh_backup_*)',
    '类型': 'Type',
    '时间戳': 'Timestamp',
    '文件数': 'Files',
    '大小': 'Size',
    '含核心': 'Has Core',
    '版本': 'Version',
    '删除预置镜像': 'Delete built-in mirror',
    '确定删除该预置镜像吗？删除后不再出现在列表与安装脚本的候选中，可随时用「恢复默认镜像」找回。': 'Delete this built-in mirror? It will disappear from this list and from the installer candidate list; you can bring it back anytime with "Restore default mirrors".',
    '预置镜像已删除，可用「恢复默认镜像」找回': 'Built-in mirror removed; bring it back anytime with "Restore default mirrors"',
    '恢复默认镜像': 'Restore default mirrors',
    '操作': 'Actions',
    '清空日志': 'Clear Log',
    '自动刷新': 'Auto Refresh',
    '清空失败': 'Clear Failed',
    '⚠️ 未注册服务': '⚠ Not Registered',
    '安装': 'Install',
    '核心升级': 'Core Upgrade',
    '面板升级': 'Dashboard Upgrade',
    '恢复': 'Restore',
    '命令': 'Cmd',
    '删除': 'Delete',
    '是': 'Yes',
    '否': 'No',
    '恢复命令（在路由器 SSH 执行）：': 'Restore command (run on router via SSH):',
    '提示：也可点击「恢复」让面板自动后台执行': 'Tip: Or click "Restore" to let dashboard run it in background',
    '确定从备份恢复吗？当前文件将被覆盖，恢复后页面会自动刷新。': 'Confirm restore from backup? Current files will be overwritten, page will refresh after restore.',
    '恢复中，请稍候...': 'Restoring, please wait...',
    '恢复失败': 'Restore failed',
    '确定删除此备份吗？此操作不可撤销。': 'Confirm delete this backup? This action cannot be undone.',
    '删除失败': 'Delete failed',
    '确认恢复备份': 'Confirm Restore from Backup',
    '确认删除备份': 'Confirm Delete Backup',
    '操作进行中，请稍候；若长时间无响应请刷新页面': 'An operation is in progress - please wait; refresh the page if there is no response for a long time',
    '操作超时，已自动解除锁定，请重试': 'Operation timed out - the lock was released automatically, please retry',
    '网络错误': 'Network error',
    '网络出口检测': 'Network Egress Detection',
    '检测中...': 'Detecting...',
    '重新检测': 'Re-detect',
    '中国': 'China',
    '境外': 'Outside CN',
    '地区未知': 'region unknown',
    '网络出口：': 'Network egress: ',
    '未能检测网络出口 IP（可能网络受限）': 'Could not detect network egress IP (network may be restricted)',
    '检测到位于中国大陆，直连 GitHub 可能受限，建议使用代理节点': 'Detected in mainland China — direct GitHub may be blocked; a proxy node is recommended',
    '检测到位于境外，直连通常可用，代理为可选项': 'Detected outside mainland China — direct connection usually works; proxy is optional',
    '未能确定地区，如直连失败请手动选择代理': 'Region undetermined — pick a proxy manually if direct fails',
    '预置镜像（仅中国大陆）已隐藏；如需代理请在下方自定义项填写': 'Preset mirrors (mainland China only) hidden; use the custom fields below if you need a proxy',
    '适用于中国大陆': 'Mainland China only',
    '自定义镜像源': 'Custom mirror',
    '自定义代理服务器': 'Custom proxy server',
    '已自动回退到「直连」：原先选中的镜像仅在中国大陆有效': 'Automatically fell back to Direct: the selected mirror only works in mainland China',
    '自定义的镜像源同样通常仅在中国大陆有效': 'Custom mirrors are likewise usually mainland-China only',
    '请求失败或超时（服务端未返回结果）': 'Request failed or timed out (the server returned no result)',
    '浏览器已加载：': 'Loaded in browser: ',
    '清缓存并重载': 'Clear Cache & Reload',
    '浏览器正在执行的视图版本，与服务端一致': 'The view version currently executing; matches the server',
    '浏览器缓存了旧视图，界面可能仍是升级前的样子 —— 点击右侧「清缓存并重载」': 'The browser cached an old view, so the UI may still look pre-upgrade - click "Clear Cache & Reload" on the right',
    '处理中...': 'Working...',
    '代理设置保存失败': 'Failed to save the proxy setting',
    '已切换到最新面板视图': 'Switched to the latest dashboard view',
    '需要手动禁用浏览器缓存': 'Manual browser-cache disable required',
    '当前页面运行的版本与服务端实际安装的版本不一致，正因如此才需要这一步。': 'The version running in this page differs from the one actually installed on the server - that is exactly why this step is needed.',
    '浏览器缓存了旧版视图文件，网页无法自行关闭浏览器缓存（这是浏览器安全限制），请按下面步骤手动禁用缓存后刷新：': 'The browser cached the old view file. A web page cannot turn off the browser cache itself (a browser security restriction) - please disable the cache manually as below, then reload:',
    '禁用缓存只对这一次刷新生效；面板显示为最新版本后，重新加载一次即可恢复正常缓存。': 'The cache disable only applies to this reload; once the dashboard shows the latest version, reload once more to restore normal caching.',
    '我已禁用缓存，刷新页面': 'I have disabled the cache - reload',
    '需要手动禁用浏览器缓存：Chrome/Edge/Firefox 请在开发者工具 Network 面板勾选 Disable cache；Safari 请用 开发 → 停用缓存。然后刷新本页。': 'Manual browser-cache disable required: in Chrome/Edge/Firefox tick Disable cache in the DevTools Network panel; in Safari use Develop -> Disable Caches. Then reload this page.',
    '关闭': 'Close',
    '镜像前缀（mirror|）与全量代理（proxy|）作用不同，按连接类型选择': 'Mirror prefix (mirror|) and full proxy (proxy|) have different scopes — pick by connection type',
    '镜像前缀：仅拼接 GitHub URL，用于面板升级、版本检查与核心升级的 GitHub 兜底下载；核心主升级直连 static.adtidy.org，不受影响': 'Mirror prefix: prepended to GitHub URLs only (panel upgrades, version checks, core upgrade GitHub fallback); the core primary upgrade goes direct to static.adtidy.org and is unaffected',
    '全量代理：curl -x 转发，URL 不变（任意地区可用）；仅用于本项目 GitHub 下载链路，不注入系统或核心进程环境变量': 'Full proxy: curl -x relay, URL unchanged (any region); applies only to this project\'s GitHub downloads, never injected into system or core process env',
};

var _ZH_CACHE = null;  // _isChinese 结果缓存，页面生命周期内不用重复检测 / cache _isChinese result; no re-detect within page lifetime
function _isChinese() {
    if (_ZH_CACHE !== null) return _ZH_CACHE;
    var isZh = true;
    try {
        var lang = (L.env && (L.env.locale || L.env.language)) || '';
        if (lang) { isZh = (lang.indexOf('zh') !== -1); _ZH_CACHE = isZh; return isZh; }
    } catch(e) {}
    try {
        var h = document.documentElement.lang || navigator.language || '';
        isZh = (h.indexOf('zh') !== -1);
    } catch(e) {}
    _ZH_CACHE = isZh;
    return isZh;
}

function T(s) {
    if (_isChinese()) return s;
    var t = _EN[s];
    return t !== undefined ? t : s;
}

function _isDark() {
    try {
        var html = document.documentElement;
        var cls = (html.className || '') + ' ' + (document.body ? document.body.className || '' : '');
        if (cls.match(/dark|material|argon/i)) return true;
        var bg = getComputedStyle(document.body || html).backgroundColor || '';
        var m = bg.match(/\d+/g);
        if (m && m.length >= 3) {
            var lum = (parseInt(m[0]) * 299 + parseInt(m[1]) * 587 + parseInt(m[2]) * 114) / 1000;
            return lum < 128;
        }
    } catch(e) {}
    return false;
}

function _themeStyles() {
    var dark = _isDark();
    return {
        panelBg: dark ? 'rgba(255,255,255,0.05)' : '#f9f9f9',
        panelBorder: dark ? 'rgba(255,255,255,0.12)' : '#ddd',
        logBg: dark ? '#0d1117' : '#1e1e1e',
        logColor: '#d4d4d4',
        tableStripe: dark ? 'rgba(255,255,255,0.03)' : 'transparent',
        linkColor: dark ? '#58a6ff' : '#007bff',
        mutedColor: dark ? 'rgba(255,255,255,0.55)' : '#888'
    };
}

return view.extend({
    statusData: null,
    pollInterval: null,
    logPollInterval: null,
    rootNode: null,

    versionEl: null,
    runningEl: null,
    portEl: null,
    urlEl: null,
    latestVersionEl: null,
    upgradeBtn: null,
    forceBtn: null,
    checkUpdateBtn: null,
    statusLogEl: null,   /* 第一部分：AdGuardHome 状态（直接清除重载） / part 1: AGH status (clear + reload) */
    execLogEl: null,     /* 第二部分：执行/升级日志（滚动追加） / part 2: exec/upgrade log (scroll-append) */
    sysLogEl: null,      /* 第三部分：系统/运行日志（滚动追加） / part 3: system/runtime log (scroll-append) */
    execAccum: '',       /* 第二部分累计缓冲区（同名段增量合并，避免重复） / part 2 accumulator (incremental merge, no dup) */
    execLast: '',        /* 第二部分上一次服务端原文（用于增量合并判定） / part 2 last raw pulled from server */
    sysAccum: '',        /* 第三部分累计缓冲区 / part 3 accumulator */
    sysLast: '',         /* 第三部分上一次服务端原文 / part 3 last raw from server */
    MAX_LOG_LINES: 400,  /* 各段最多展示的行数（滚动窗口） / max lines per part (scrolling window) */

    /* ── Proxy component ── */
    proxyGroup: 'agh_proxy_' + (Math.floor(Math.random() * 1e9)),
    proxyLatencyEls: null,
    proxyRadioEls: null,
    proxyCustomMirrorInput: null,
    proxyCustomMirrorRadio: null,
    proxyCustomProxyInput: null,
    proxyCustomProxyRadio: null,
    proxyGlobalTestBtn: null,
    proxyBusy: false,

    /* ── Panel upgrade component ── */
    dashCurrVerEl: null,
    dashLatestVerEl: null,
    dashCheckBtn: null,
    dashUpgradeBtn: null,

    /* ── Backup management component ── */
    backupsListEl: null,

    fetchBackups: function() {
        var self = this;
        if (this.backupsListEl) {
            this.backupsListEl.innerHTML = '';
            this.backupsListEl.appendChild(E('div', { style: 'color:' + (this.theme ? this.theme.mutedColor : '#888') }, T('加载中...')));
        }
        return request.get(L.url('admin/services/adguardhome/backups')).then(function(res) {
            return res.json();
        }).then(function(d) {
            self.renderBackups((d && d.backups) || []);
        }).catch(function() {
            if (self.backupsListEl) self.backupsListEl.textContent = T('加载失败');
        });
    },

    renderBackups: function(backups) {
        var self = this;
        var el = this.backupsListEl;
        if (!el) return;
        el.innerHTML = '';
        if (!backups || !backups.length) {
            el.appendChild(E('div', { style: 'padding:10px;color:#888' }, T('暂无备份目录（/root/agh_backup_*）')));
            return;
        }
        var table = E('table', { class: 'table cbi-section-table', style: 'width:100%;font-size:12px' }, [
            E('tr', { class: 'tr' }, [
                E('th', { class: 'th', style: 'width:12%' }, T('类型')),
                E('th', { class: 'th', style: 'width:10%' }, T('版本')),
                E('th', { class: 'th', style: 'width:17%' }, T('时间戳')),
                E('th', { class: 'th', style: 'width:8%' }, T('文件数')),
                E('th', { class: 'th', style: 'width:9%' }, T('大小')),
                E('th', { class: 'th', style: 'width:8%' }, T('含核心')),
                E('th', { class: 'th', style: 'width:36%' }, T('操作'))
            ])
        ]);
        backups.forEach(function(b) {
            var typeMap = { install: T('安装'), core: T('核心升级'), dashboard: T('面板升级'), unknown: T('未知') };
            var tr = E('tr', { class: 'tr' }, [
                /* 悬停显示原始备份目录名（面板按钮与命令行升级同属「面板升级」，目录名仍可区分） / Hover shows the raw backup dir name (both the panel button and install.sh are panel upgrades; the dir name still tells them apart) */
                E('td', { class: 'td', title: b.name }, typeMap[b.type] || b.type),
                /* 备份内容自身携带的版本：面板备份来自 manifest.json/dashboard.js，核心备份来自二进制 --version / The version carried by the backup content itself: panel backups from manifest.json/dashboard.js, core backups from the binary's --version */
                E('td', { class: 'td', style: 'font-family:monospace' }, b.version || '—'),
                E('td', { class: 'td', style: 'font-family:monospace' }, b.timestamp || '—'),
                E('td', { class: 'td' }, String(b.file_count || 0)),
                E('td', { class: 'td' }, b.size || '?'),
                E('td', { class: 'td' }, b.has_core ? T('是') : T('否')),
                E('td', { class: 'td' }, (function() {
                    var td = E('td', { class: 'td' });
                    if (b.has_restore) {
                        td.appendChild(E('button', {
                            class: 'btn cbi-button cbi-button-action',
                            style: 'margin-right:5px',
                            click: function() { self.confirmRestore(b.dir, b.name); }
                        }, T('恢复')));
                    }
                    td.appendChild(E('button', {
                        class: 'btn cbi-button cbi-button-neutral',
                        style: 'margin-right:5px',
                        click: function() { self.showRestoreCmd(b.dir); }
                    }, T('命令')));
                    td.appendChild(E('button', {
                        class: 'btn cbi-button cbi-button-negative',
                        click: function() { self.confirmDelete(b.dir, b.name); }
                    }, T('删除')));
                    return td;
                })())
            ]);
            table.appendChild(tr);
        });
        el.appendChild(table);
    },

    showRestoreCmd: function(dir) {
        var cmd = 'sh ' + dir + '/restore.sh';
        var box = E('div', { style: 'padding:10px;background:#f5f5f5;border:1px solid #ddd;border-radius:4px;font-family:monospace;word-break:break-all;margin-top:8px' }, [
            E('strong', {}, T('恢复命令（在路由器 SSH 执行）：')),
            E('pre', { style: 'margin:5px 0;white-space:pre-wrap' }, cmd),
            E('div', { style: 'font-size:11px;color:#888;margin-top:5px' }, T('提示：也可点击「恢复」让面板自动后台执行'))
        ]);
        if (this.backupsListEl) {
            var prev = this.backupsListEl.querySelector('.restore-cmd-box');
            if (prev) prev.remove();
            box.classList.add('restore-cmd-box');
            this.backupsListEl.appendChild(box);
        }
    },

    confirmRestore: function(dir, name) {
        var self = this;
        /* 用 LuCI 的 ui.showModal 取代 window.confirm：原生对话框会被浏览器屏蔽
           （勾选「阻止此页面创建更多对话框」后 confirm 直接返回 false），点了却毫无反应，
           且与面板其它确认（升级面板）风格不一致。
           Use LuCI's ui.showModal instead of window.confirm: browsers can suppress native
           dialogs (once "prevent this page from creating additional dialogs" is ticked,
           confirm just returns false), which looks like a dead button, and it is inconsistent
           with the other confirmation in the panel (dashboard upgrade). */
        var title = T('确认恢复备份');
        var btn = E('button', { class: 'btn cbi-button cbi-button-apply', style: 'margin-left:10px' }, T('恢复'));
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            ui.hideModal();
            request.post(L.url('admin/services/adguardhome/restore_backup'), { dir: dir }).then(function(res) {
                return res.json();
            }).then(function(d) {
                if (d && d.success) {
                    if (self.backupsListEl) self.backupsListEl.appendChild(E('div', { style: 'padding:8px;color:#2dca73' }, T('恢复中，请稍候...')));
                    /* startLogPolling 统一处理恢复完成检测（=== Restore from /root/agh_backup / 恢复完成）+ 页面刷新 / startLogPolling uniformly handles restore-completion detection (=== Restore from /root/agh_backup / 恢复完成) + page refresh */
                    self.startLogPolling();
                } else {
                    ui.addNotification(null, (d && d.error) || T('恢复失败'), 'error');
                }
            }).catch(function() {
                ui.addNotification(null, T('网络错误'), 'error');
            });
        });
        ui.showModal(E('h4', {}, title), [
            E('p', {}, T('确定从备份恢复吗？当前文件将被覆盖，恢复后页面会自动刷新。')),
            E('p', { style: 'font-family:monospace;word-break:break-all;font-size:12px' }, dir),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    confirmDelete: function(dir, name) {
        var self = this;
        /* 同 confirmRestore：改用 ui.showModal，避免原生对话框被屏蔽后点击毫无反应。
           Same as confirmRestore: use ui.showModal so a suppressed native dialog cannot make
           the click look dead. */
        var title = T('确认删除备份');
        var btn = E('button', { class: 'btn cbi-button cbi-button-negative', style: 'margin-left:10px' }, T('删除'));
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            ui.hideModal();
            request.post(L.url('admin/services/adguardhome/delete_backup'), { dir: dir }).then(function(res) {
                return res.json();
            }).then(function(d) {
                /* 后端现在会如实回报（此前 ok 恒为 true，删除失败也显示成功）。
                   The backend now reports honestly (ok used to be always true, so a failed delete
                   still showed as a success). */
                if (d && d.success) {
                    self.fetchBackups();
                } else {
                    ui.addNotification(null, (d && d.error) || T('删除失败'), 'error');
                }
            }).catch(function() {
                ui.addNotification(null, T('网络错误'), 'error');
            });
        });
        ui.showModal(E('h4', {}, title), [
            E('p', {}, T('确定删除此备份吗？此操作不可撤销。')),
            E('p', { style: 'font-family:monospace;word-break:break-all;font-size:12px' }, dir),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    /* v2.8.0: 删除（隐藏）一个预置镜像。走确认弹窗（与 confirmDelete 一致，避免原生对话框
     * 被浏览器插件/设置屏蔽后点击毫无反应）；成功后把该行从列表移除并显示恢复入口。
     * v2.8.0: remove (hide) a built-in mirror. Uses a modal confirm (same as confirmDelete,
     * so a suppressed native dialog cannot make the click look dead); on success the row is
     * dropped from the list and the restore entry is revealed. */
    confirmDeleteBuiltin: function(value, row) {
        var self = this;
        var title = T('删除预置镜像');
        var btn = E('button', { class: 'btn cbi-button cbi-button-negative', style: 'margin-left:10px' }, T('删除'));
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            request.post(L.url('admin/services/adguardhome/del_proxy_builtin'), { value: value }).then(function(res) {
                return res.json();
            }).then(function(d) {
                ui.hideModal();
                if (d && d.success) {
                    if (row && row.parentNode) { row.parentNode.removeChild(row); }
                    var els = self.proxyRadioEls || [];
                    for (var i = els.length - 1; i >= 0; i--) { if (els[i].proxy === value) { els.splice(i, 1); } }
                    var rows = self.proxyMirrorRows || [];
                    for (var j = rows.length - 1; j >= 0; j--) { if (rows[j] === row) { rows.splice(j, 1); } }
                    if (self._proxyRevealRestore) { self._proxyRevealRestore(); }
                    ui.addNotification(null, T('预置镜像已删除，可用「恢复默认镜像」找回'), 'info');
                } else {
                    ui.addNotification(null, (d && d.error) || T('删除失败'), 'error');
                }
            }).catch(function() {
                ui.hideModal();
                ui.addNotification(null, T('网络错误'), 'error');
            });
        });
        ui.showModal(E('h4', {}, title), [
            E('p', {}, T('确定删除该预置镜像吗？删除后不再出现在列表与安装脚本的候选中，可随时用「恢复默认镜像」找回。')),
            E('p', { style: 'font-family:monospace;word-break:break-all;font-size:12px' }, value),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    fetchStatus: function() {
        return request.get(L.url('admin/services/adguardhome/status')).then(function(res) {
            return res.json();
        });
    },

    sendAction: function(action) {
        var url = L.url('admin/services/adguardhome/action');
        return request.post(url, { action: action }).then(function(res) {
            return res.json();
        });
    },

    sendAutostart: function(enabled) {
        var url = L.url('admin/services/adguardhome/set_autostart');
        return request.post(url, { enabled: enabled ? '1' : '0' }).then(function(res) {
            return res.json();
        });
    },

    fetchUpdate: function() {
        var proxy = this.getSelectedProxy();
        var url = L.url('admin/services/adguardhome/check_update');
        return request.get(url, { proxy: proxy }).then(function(res) {
            return res.json();
        });
    },

    sendUpgrade: function(force) {
        var proxy = this.getSelectedProxy();
        var url = L.url('admin/services/adguardhome/upgrade');
        return request.post(url, { force: force ? '1' : '0', proxy: proxy }).then(function(res) {
            return res.json();
        });
    },

    sendProxyTest: function(proxy) {
        var url = L.url('admin/services/adguardhome/proxy_test');
        return request.post(url, { proxy: proxy == null ? '' : proxy }).then(function(res) {
            return res.json();
        });
    },

    fetchDashboardUpdate: function() {
        var proxy = this.getSelectedProxy();
        var url = L.url('admin/services/adguardhome/check_dashboard_update');
        return request.get(url, { proxy: proxy }).then(function(res) {
            return res.json();
        });
    },

    sendDashboardUpgrade: function() {
        var proxy = this.getSelectedProxy();
        var url = L.url('admin/services/adguardhome/upgrade_dashboard');
        return request.post(url, { proxy: proxy }).then(function(res) {
            return res.json();
        });
    },

    sendSetProxy: function(proxy) {
        var url = L.url('admin/services/adguardhome/set_proxy');
        return request.post(url, { proxy: proxy == null ? '' : proxy }).then(function(res) {
            return res.json();
        });
    },

    /* 统一代理持久化入口：必须校验业务成功标志 —— HTTP 200 ≠ 业务成功。
     * 后端写 /etc/adguardhome-dashboard.proxy 失败时会返回 {success:false, error:'write failed'}；
     * 早先几处调用只 .catch() 不看 success，界面于是显示"已切换"而实际配置没变，
     * 之后的 check / upgrade 仍走旧代理，且没有任何提示。
     * Unified proxy persistence entry point: the business success flag must be checked.
     * A failed backend write returns {success:false,error:'write failed'}; the old call sites
     * only .catch()'d and never inspected success, so the UI showed "switched" while the
     * config was untouched and later check/upgrade calls kept using the old proxy silently. */
    _persistProxy: function(v) {
        var self = this;
        var spec = (v == null) ? '' : v;
        return this.sendSetProxy(spec).then(function(d) {
            if (d && d.success) {
                if (self.statusData) self.statusData.proxy = spec;
                return true;
            }
            ui.addNotification(null, T('代理设置保存失败') + (d && d.error ? ': ' + d.error : ''), 'error');
            return false;
        }).catch(function() {
            ui.addNotification(null, T('网络错误'), 'error');
            return false;
        });
    },

    fetchLog: function() {
        return request.get(L.url('admin/services/adguardhome/log')).then(function(res) {
            return res.json();
        });
    },

    load: function() {
        var self = this;
        return Promise.all([
            self.fetchStatus().catch(function() {
                return { installed: false, service_installed: false, running: false, version: T('未知'), port: 3000 };
            }),
            self.fetchLog().catch(function() {
                return { status: '', exec_log: '', system_log: '' };
            })
        ]);
    },

    showCacheGuide: function() {
        var self = this;
        /* Build nodes with document.createElement, NOT LuCI's E(): this method runs on the
         * stale-view path, which means the module scope's injected helpers (E, dom, ...) may be
         * stale or unavailable — and if E throws here, the guide never appears and the user is back
         * to a silent no-op button. Deliberately plain DOM here, so the guide survives the very
         * failure it is meant to explain.
         * 用原生 document.createElement 构造节点，**不用** LuCI 的 E()：本方法运行在「视图仍旧」的
         * 失败路径上，而热替换失败恰恰可能意味着模块作用域注入的辅助函数（E、dom…）已失效或不可用；
         * 若 E 在此抛异常，引导框就弹不出来，用户又回到「点了没反应」的死胡同。
         * 这里刻意只用最朴素的 DOM，保证引导能在它所要解释的那个失败场景下依然显示出来。 */
        function mk(tag, style, text) {
            var n = document.createElement(tag);
            if (style) n.setAttribute('style', style);
            if (text != null) n.textContent = text;
            return n;
        }

        function p(style, text) { return mk('p', style, text); }

        var body = [
            p('margin:0 0 10px', T('浏览器缓存了旧版视图文件，网页无法自行关闭浏览器缓存（这是浏览器安全限制），请按下面步骤手动禁用缓存后刷新：')),
            p('margin:0 0 10px;color:#8a8a8a;font-size:12px', T('当前页面运行的版本与服务端实际安装的版本不一致，正因如此才需要这一步。')),
            p('margin:0 0 6px;font-weight:bold', 'Chrome / Edge：'),
            p('margin:0 0 10px;padding-left:12px', '1) 按 F12 打开开发者工具 → 切到 Network（网络）面板 → 勾选 Disable cache（禁用缓存）→ 保持面板打开，刷新本页。'),
            p('margin:0 0 6px;font-weight:bold', 'Firefox：'),
            p('margin:0 0 10px;padding-left:12px', '1) 按 F12 → Network（网络）面板 → 勾选 Disable Cache（禁用缓存）→ 刷新本页。'),
            p('margin:0 0 6px;font-weight:bold', 'Safari：'),
            p('margin:0 0 10px;padding-left:12px', '1) 菜单 开发 → 停用缓存（Disable Caches）→ 刷新本页。注意：Cmd+Shift+R 在 Safari 不是硬刷新。'),
            p('margin:0;color:#8a8a8a;font-size:12px', T('禁用缓存只对这一次刷新生效；面板显示为最新版本后，重新加载一次即可恢复正常缓存。'))
        ];

        var reloadBtn = mk('button', 'margin-left:10px', T('我已禁用缓存，刷新页面'));
        reloadBtn.className = 'btn cbi-button cbi-button-apply';
        reloadBtn.addEventListener('click', function() {
            /* the user has (hopefully) enabled Disable cache — reload now while it is active
             * 用户应已启用「禁用缓存」——趁其生效立即刷新 */
            try { if (ui && ui.hideModal) ui.hideModal(); } catch (e) {}
            try { location.reload(); } catch (e) {}
        });

        var closeBtn = mk('button', '', T('关闭'));
        closeBtn.className = 'btn cbi-button';
        closeBtn.addEventListener('click', function() {
            try { if (ui && ui.hideModal) ui.hideModal(); } catch (e) {}
        });

        var footer = mk('div', 'text-align:right;margin-top:15px');
        footer.appendChild(closeBtn);
        footer.appendChild(reloadBtn);
        body.push(footer);

        var title = mk('h4', '', T('需要手动禁用浏览器缓存'));

        try {
            if (ui && ui.showModal) {
                ui.showModal(title, body);
            } else if (ui && ui.addNotification) {
                /* last resort: no modal available → at least surface the instructions
                 * 最后手段：没有弹窗能力 → 至少把指引以通知形式给出，别静默失败 */
                ui.addNotification(null,
                    T('需要手动禁用浏览器缓存：Chrome/Edge/Firefox 请在开发者工具 Network 面板勾选 Disable cache；Safari 请用 开发 → 停用缓存。然后刷新本页。'),
                    'error', 0);
                try { location.reload(); } catch (e) {}
            } else {
                try { location.reload(); } catch (e) {}
            }
        } catch (e) { try { location.reload(); } catch (e2) {} }
    },

    render: function(data) {
        var status = data[0];
        var logData = data[1];
        this.statusData = status;

        /* Stale-view detection: the version reported by the server differs from the version of the
         * JS currently executing, i.e. the browser is running a cached older view. A page cannot
         * turn off the browser's HTTP cache itself (verified — see showCacheGuide), so no automatic
         * hot-swap is attempted any more: it failed in three real-world rounds (v2.6.5/2.6.7/2.6.11)
         * and has been removed. Guide the user straight to the manual cache-disable steps instead.
         * Guarded once per page load so the guide does not re-pop on repeated renders of the
         * same page (see the v2.7.2 note below).
         * 旧视图检测：服务端版本与正在执行的 JS 版本不一致 ⇒ 浏览器在跑缓存的旧视图。
         * 网页无法自行关闭浏览器 HTTP 缓存（已核实，见 showCacheGuide），因此不再尝试自动热替换
         * ——它经三轮实测（v2.6.5/2.6.7/2.6.11）均无效，已删除——而是直接引导用户手动禁用缓存。
         * 每次页面加载只提示一次，避免同一页面多次 render 重复弹框（见下方 v2.7.2 说明）。 */
        /* v2.8.0: guard per page load, NOT per tab session. sessionStorage survived reloads, so
         * once a user dismissed the guide, no reload in that tab ever showed it again while the
         * stale copy kept running — reported in the field after v2.7.1. render() runs once per
         * page load, so an instance flag is enough to avoid repeat modals within one page, and
         * every reload pops the guide again until the stale copy is actually replaced.
         * v2.8.0: 改为按「页面加载」提示一次，不再按标签页会话记忆。sessionStorage 在刷新后
         * 仍然保留，用户关掉一次引导框后，同一个标签页里无论再怎么刷新都不会再弹，而旧副本
         * 仍在运行——v2.7.1 后实测反馈的问题。render() 每次页面加载只执行一次，实例级标记即可
         * 防止同页重复弹框；只要版本不一致，每次刷新都会重新弹出，直到旧副本真正被替换。 */
        if (status.dashboard_version && status.dashboard_version !== DASHBOARD_VIEW_VERSION) {
            if (this._guideShownVer !== status.dashboard_version) {
                this._guideShownVer = status.dashboard_version;
                this.showCacheGuide();
            }
        }

        this.registerServiceBtn = null;
        var isBinInstalled = !!status.installed;
        var isServiceInstalled = !!status.service_installed;
        var isRunning = !!status.running;
        var pid = status.pid || '—';
        var versionStr = status.version || T('未知');
        var port = status.port || 3000;
        var targetUrl = isRunning
            ? window.location.protocol + '//' + window.location.hostname + ':' + port
            : '#';

        var self = this;
        var theme = _themeStyles();

        var versionCode = E('code', {}, versionStr);
        this.versionEl = versionCode;

        var runningSpan = E('span', {
            style: isRunning ? 'color:#2dca73;font-weight:bold' : 'color:#e74c3c;font-weight:bold'
        }, isRunning ? T('● 正在运行') + (pid !== '—' ? ' (PID ' + pid + ')' : '') : T('■ 已停止'));
        this.runningEl = runningSpan;

        var portSpan = E('span', {}, String(port));
        this.portEl = portSpan;

        var urlContainer = E('span', {}, isRunning
            ? [E('a', { href: targetUrl, target: '_blank', style: 'font-weight:bold;color:' + theme.linkColor }, targetUrl)]
            : T('服务未启动')
        );
        this.urlEl = urlContainer;

        var latestVersionCode = E('code', { style: 'margin-right:20px' }, T('未检查'));
        this.latestVersionEl = latestVersionCode;

        var checkUpdateBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            style: 'margin-right:10px',
            click: function() { self.checkUpdate(); }
        }, T('检查 AdGuardHome 更新'));
        this.checkUpdateBtn = checkUpdateBtn;

        var upgradeBtn = E('button', {
            class: 'btn cbi-button cbi-button-apply',
            style: 'display:none;margin-right:10px',
            click: function() { self.doUpgrade(false); }
        }, T('升级 AdGuardHome'));
        this.upgradeBtn = upgradeBtn;

        var forceBtn = E('button', {
            class: 'btn cbi-button cbi-button-reset',
            style: 'margin-right:10px',
            click: function() { self.doUpgrade(true); }
        }, T('强制重装核心'));
        this.forceBtn = forceBtn;

        /* ── Network proxy control ──
         * 两种手动输入，语义完全不同，必须分开（无法靠猜）：
         *   mirror|<prefix>  镜像源：把 GitHub 地址拼到前缀之后（**仅中国大陆通常有效**）
         *   proxy|<addr>     全量代理服务器：curl -x，URL 不变（类似系统代理，任意地区可用）
         * 把代理地址当镜像前缀用会拼出 http://127.0.0.1:7890/https://... 这种必然失败的 URL。
         * Two distinct manual inputs — a mirror is a URL PREFIX, a full proxy is a curl -x target.
         * They are not interchangeable: passing a proxy address as a prefix yields an invalid URL. */
        var proxyBuiltins = [
            { value: '',                             label: T('直连 (Direct)'), short: 'Direct' },
            { value: 'mirror|https://gh-proxy.com/', label: 'gh-proxy.com',     short: 'gh-proxy.com', cnOnly: true },
            { value: 'mirror|https://ghfast.top/',   label: 'ghfast.top',       short: 'ghfast.top',   cnOnly: true }
        ];
        var proxyRadioEls = [];
        var proxyLatencyEls = {};
        var proxyMirrorRows = [];
        var groupName = this.proxyGroup;

        function makeProxyRow(item, customKind) {
            var key = customKind ? ('__custom_' + customKind + '__') : item.value;
            var radioEl = E('input', { type: 'radio', name: groupName, value: key, 'data-proxy': key, 'data-custom': customKind ? '1' : '0' });
            var latencyEl = E('span', { style: 'font-size:12px; font-weight:bold; margin-left:8px; white-space:nowrap' }, '');
            var testBtn = E('button', {
                class: 'btn cbi-button cbi-button-action',
                style: 'margin-left:8px; padding:2px 8px; font-size:12px'
            }, T('测试'));
            var row;
            if (customKind) {
                var placeholder = (customKind === 'proxy') ? 'http://127.0.0.1:7890' : 'https://your-mirror.example.com/';
                var customInput = E('input', {
                    type: 'text',
                    class: 'cbi-input-text',
                    placeholder: placeholder,
                    style: 'margin-left:8px; min-width:260px; vertical-align:middle'
                });
                radioEl.id = groupName + '_custom_' + customKind;
                row = E('div', { style: 'display:flex; flex-wrap:wrap; align-items:center; padding:4px 0;' }, [
                    radioEl,
                    E('label', { 'for': radioEl.id, style: 'margin-left:4px; margin-right:0; min-width:150px; display:inline-block' },
                        (customKind === 'proxy') ? T('自定义代理服务器') : T('自定义镜像源')),
                    customInput, testBtn, latencyEl
                ]);
                radioEl._customInput = customInput;
                customInput._radioEl = radioEl;
                proxyRadioEls.push({ proxy: key, radioEl: radioEl, testBtn: testBtn, latencyEl: latencyEl, customInput: customInput, customKind: customKind, row: row });
                proxyLatencyEls[key] = latencyEl;
                if (customKind === 'proxy') {
                    self.proxyCustomProxyInput = customInput;
                    self.proxyCustomProxyRadio = radioEl;
                } else {
                    self.proxyCustomMirrorInput = customInput;
                    self.proxyCustomMirrorRadio = radioEl;
                }
            } else {
                var cells = [
                    radioEl,
                    E('label', { style: 'margin-left:4px; margin-right:0; min-width:150px; display:inline-block' }, item.label)
                ];
                /* 预置镜像只在中国大陆有效 → 显式标注，避免境外用户误选 / preset mirrors are CN-only: label them */
                if (item.cnOnly) {
                    cells.push(E('span', {
                        style: 'font-size:11px; padding:1px 6px; margin-right:6px; border-radius:3px; background:rgba(231,76,60,0.12); color:#e74c3c; white-space:nowrap; vertical-align:middle'
                    }, T('适用于中国大陆')));
                }
                cells.push(testBtn);
                cells.push(latencyEl);
                /* v2.8.0: 预置镜像可删除（隐藏）。删除会持久化到服务端
                 * (/etc/adguardhome-dashboard.proxy_hidden)，安装脚本的候选列表同步排除；
                 * 可随时用「恢复默认镜像」找回。直连行不可删除。
                 * v2.8.0: built-in mirrors are deletable (hidden). The removal is persisted
                 * server-side (/etc/adguardhome-dashboard.proxy_hidden) and the installer's
                 * candidate list excludes it too; "Restore default mirrors" brings it back.
                 * The Direct row cannot be removed. */
                if (item.cnOnly) {
                    var delBtn = E('button', {
                        class: 'btn cbi-button cbi-button-negative',
                        style: 'margin-left:6px; padding:2px 8px; font-size:12px',
                        click: function() { self.confirmDeleteBuiltin(item.value, row); }
                    }, T('删除'));
                    cells.push(delBtn);
                }
                row = E('div', { style: 'display:flex; flex-wrap:wrap; align-items:center; padding:4px 0;' }, cells);
                row._proxyValue = item.value;
                proxyRadioEls.push({ proxy: item.value, radioEl: radioEl, testBtn: testBtn, latencyEl: latencyEl, row: row });
                proxyLatencyEls[item.value] = latencyEl;
                /* 预置镜像行（非直连）：境外由地区策略收起，但两个「自定义」输入框始终保留
                 * Preset mirror rows: collapsed outside CN, while both custom inputs always stay. */
                if (item.cnOnly) { proxyMirrorRows.push(row); }
            }
            return row;
        }

        var proxyRows = [];
        /* v2.8.0: 服务端返回的已删除预置镜像清单 → 构建行时直接跳过；
         * 有被删除的镜像时显示「恢复默认镜像」按钮。
         * v2.8.0: the server-reported list of removed built-in mirrors -> skip those rows while
         * building; show the "Restore default mirrors" button when anything was removed. */
        var proxyHiddenSet = {};
        var proxyAnyHidden = false;
        var proxyHiddenList = (status && status.proxy_hidden) || [];
        for (var ph = 0; ph < proxyHiddenList.length; ph++) { proxyHiddenSet[proxyHiddenList[ph]] = true; }
        for (var i = 0; i < proxyBuiltins.length; i++) {
            if (proxyBuiltins[i].cnOnly && proxyHiddenSet[proxyBuiltins[i].value]) { proxyAnyHidden = true; continue; }
            proxyRows.push(makeProxyRow(proxyBuiltins[i], null));
        }
        proxyRows.push(makeProxyRow({ value: '' }, 'mirror'));
        proxyRows.push(makeProxyRow({ value: '' }, 'proxy'));
        this.proxyRadioEls = proxyRadioEls;
        this.proxyLatencyEls = proxyLatencyEls;
        this.proxyMirrorRows = proxyMirrorRows;

        var proxyGlobalTestBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            style: 'margin-top:8px'
        }, T('测试所有'));
        this.proxyGlobalTestBtn = proxyGlobalTestBtn;

        var geoReBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            style: 'margin-top:8px; margin-left:8px'
        }, T('重新检测'));
        this.geoReBtn = geoReBtn;

        /* v2.8.0: 恢复默认镜像——清空服务端的删除清单并整页刷新（重新拉取菜单与状态）。
         * v2.8.0: restore the default mirrors — clears the server-side removal list and
         * reloads the page (fresh menu + status). */
        var proxyRestoreBtn = E('button', {
            class: 'btn cbi-button',
            style: 'margin-top:8px; margin-left:8px; display:none'
        }, T('恢复默认镜像'));
        this.proxyRestoreBtn = proxyRestoreBtn;
        if (proxyAnyHidden) { proxyRestoreBtn.style.display = ''; }
        proxyRestoreBtn.addEventListener('click', function() {
            if (proxyRestoreBtn.disabled) return;
            proxyRestoreBtn.disabled = true;
            proxyRestoreBtn.textContent = T('处理中...');
            request.post(L.url('admin/services/adguardhome/restore_proxy_builtins'), {}).then(function(res) {
                return res.json();
            }).then(function(d) {
                if (d && d.success) {
                    location.reload();
                } else {
                    proxyRestoreBtn.disabled = false;
                    proxyRestoreBtn.textContent = T('恢复默认镜像');
                    ui.addNotification(null, (d && d.error) || T('网络错误'), 'error');
                }
            }).catch(function() {
                proxyRestoreBtn.disabled = false;
                proxyRestoreBtn.textContent = T('恢复默认镜像');
                ui.addNotification(null, T('网络错误'), 'error');
            });
        });
        /* 供删除成功后即时显示恢复入口 / used to reveal the restore entry right after a removal */
        this._proxyRevealRestore = function() { proxyRestoreBtn.style.display = ''; };

        /* 两种连接类型的作用范围不同：镜像前缀只拼在 GitHub URL 前，无法帮到
         * static.adtidy.org；全量代理走 curl -x，但本项目同样只把它用于 GitHub
         * 下载链路，不注入系统/核心进程环境变量。核心主升级 AdGuardHome --update
         * 始终直连 static.adtidy.org，核心兜底下载才走这里的代理。
         * The two connection types have different scopes: a mirror prefix is only
         * prepended to GitHub URLs and cannot help static.adtidy.org; a full proxy
         * uses curl -x but is likewise only applied to this project's GitHub
         * downloads, never exported to system/core processes. Primary core upgrade
         * (AdGuardHome --update) always goes direct; only the fallback uses this proxy. */
        var proxyHeader = E('div', { style: 'margin-bottom:10px; font-size:12px; color:#888' }, [
            E('div', {}, T('镜像前缀（mirror|）与全量代理（proxy|）作用不同，按连接类型选择')),
            E('div', { style: 'margin-top:3px' }, T('镜像前缀：仅拼接 GitHub URL，用于面板升级、版本检查与核心升级的 GitHub 兜底下载；核心主升级直连 static.adtidy.org，不受影响')),
            E('div', { style: 'margin-top:3px' }, T('全量代理：curl -x 转发，URL 不变（任意地区可用）；仅用于本项目 GitHub 下载链路，不注入系统或核心进程环境变量'))
        ]);

        /* ── Network egress / region detection banner ── */
        var geoBannerEl = E('div', {
            id: 'agh-geo-banner',
            style: 'margin-bottom:14px; padding:10px 12px; border-radius:4px; font-size:13px; line-height:1.7; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder
        }, T('检测中...'));
        this.geoBannerEl = geoBannerEl;

        var geoSectionLabel = E('div', { style: 'font-weight:bold; font-size:13px; margin-bottom:6px' }, T('网络出口检测'));

        var proxyContainer = E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [geoSectionLabel, geoBannerEl, proxyHeader]);
        for (var pr = 0; pr < proxyRows.length; pr++) {
            proxyContainer.appendChild(proxyRows[pr]);
        }
        proxyContainer.appendChild(proxyGlobalTestBtn);
        proxyContainer.appendChild(geoReBtn);
        proxyContainer.appendChild(proxyRestoreBtn);

        /* ── Panel self-upgrade UI ── */
        var dashCurrVer = status.dashboard_version || T('未知');
        var dashCurrCode = E('code', { style: 'margin-right:20px' }, dashCurrVer);
        this.dashCurrVerEl = dashCurrCode;
        var dashLatestCode = E('code', { style: 'margin-right:20px' }, T('未检查'));
        this.dashLatestVerEl = dashLatestCode;

        var dashCheckBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            style: 'margin-right:10px',
            click: function() { self.checkDashboardUpdate(); }
        }, T('检查面板更新'));
        this.dashCheckBtn = dashCheckBtn;

        var dashUpgradeBtn = E('button', {
            class: 'btn cbi-button cbi-button-apply',
            style: 'display:none;margin-right:10px',
            click: function() { self.doDashboardUpgrade(); }
        }, T('升级面板'));
        this.dashUpgradeBtn = dashUpgradeBtn;

        /* 浏览器已加载版本：DASHBOARD_VIEW_VERSION 写死在这份 JS 里，所以它是"浏览器此刻执行的
         * 是哪一版"的唯一可信来源。中间那个 dashboard_version 来自服务端 manifest，升级后立刻就变，
         * 但它反映不了浏览器是否还在跑 HTTP 缓存里的旧 JS——两者不一致即为典型的缓存残留。
         * The version compiled into this JS file: the only trustworthy answer to "which code is
         * the browser actually running". status.dashboard_version comes from the server manifest
         * and cannot tell whether the browser is still executing a cached older view. */
        var dashLoadedStale = !!(status.dashboard_version && status.dashboard_version !== DASHBOARD_VIEW_VERSION);
        var dashLoadedCode = E('code', {
            style: dashLoadedStale
                ? 'color:#e74c3c; font-weight:bold; cursor:help'
                : 'color:' + theme.mutedColor,
            title: dashLoadedStale
                ? T('浏览器缓存了旧视图，界面可能仍是升级前的样子 —— 点击右侧「清缓存并重载」')
                : T('浏览器正在执行的视图版本，与服务端一致')
        }, 'v' + DASHBOARD_VIEW_VERSION);
        this.dashLoadedVerEl = dashLoadedCode;

        /* 常驻而非仅在不一致时出现：浏览器跑的是旧 JS 时，新代码根本没机会执行，
         * 也就显示不出红色提示——真正卡住的人恰恰看不到它。任何时候点都会打开手动禁用缓存的引导。
         * Always visible: when the browser runs a stale JS, new code never executes, so a
         * conditional warning would be invisible to exactly the people who need it. */
        var dashReloadBtn = E('button', {
            class: 'btn cbi-button',
            style: 'margin-right:10px',
            click: function() {
                /* 网页无法自行关闭浏览器的 HTTP 缓存（已核实），所以不再尝试任何自动刷新：
                 * 直接弹出「手动禁用缓存」的操作引导。
                 * A page cannot turn off the browser's HTTP cache itself (verified), so no
                 * automatic refresh is attempted: open the manual cache-disable guide directly. */
                self.showCacheGuide();
            }
        }, T('清缓存并重载'));

        var logPreStyle = 'max-height:240px;overflow-y:auto;padding:10px;background:' + theme.logBg + ';color:' + theme.logColor + ';font-size:12px;line-height:1.4;border-radius:4px;white-space:pre-wrap;word-break:break-all';
        var secStyle = 'margin:16px 0 6px;font-size:13px;font-weight:bold;color:' + theme.mutedColor + ';';

        /* 第一部分：AdGuardHome 状态（固定位置，每次刷新直接清除重载） / Part 1: AGH status (fixed position; cleared + reloaded on every refresh) */
        var statusPre = E('pre', { style: logPreStyle },
            (logData && logData.status && logData.status.trim()) || T('暂无状态'));
        this.statusLogEl = statusPre;

        /* 第二部分：执行/升级日志（固定位置，滚动追加、行数封顶） / Part 2: exec/upgrade log (fixed position; scroll-append, line-capped) */
        var execPre = E('pre', { style: logPreStyle }, (logData && logData.exec_log) || T('暂无日志'));
        this.execLogEl = execPre;
        this.execAccum = (logData && logData.exec_log) || '';
        this.execLast = this.execAccum;

        /* 第三部分：系统/运行日志（固定位置，滚动追加、行数封顶） / Part 3: system/runtime log (fixed position; scroll-append, line-capped) */
        var sysPre = E('pre', { style: logPreStyle }, (logData && logData.system_log) || T('暂无日志'));
        this.sysLogEl = sysPre;
        this.sysAccum = (logData && logData.system_log) || '';
        this.sysLast = this.sysAccum;

        var refreshLogBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            style: 'margin-bottom:10px',
            click: function() { self.refreshLog(); }
        }, T('刷新日志'));

        var clearLogBtn = E('button', {
            class: 'btn cbi-button cbi-button-neutral',
            style: 'margin:0 0 10px 8px',
            click: function() { self.clearLog(); }
        }, T('清空日志'));

        var autoRefreshLogLabel = E('label', { style: 'margin:0 0 10px 12px;font-size:12px;cursor:pointer;display:inline-flex;align-items:center;gap:4px' }, [
            E('input', { type: 'checkbox', click: function(ev) { self.toggleAutoRefreshLog(ev.target.checked); } }),
            T('自动刷新')
        ]);

        var backupsListEl = E('div', { style: 'font-size:12px;line-height:1.6;' }, T('点击「刷新备份」加载列表'));
        this.backupsListEl = backupsListEl;

        var refreshBackupsBtn = E('button', {
            class: 'btn cbi-button cbi-button-action',
            click: function() { self.fetchBackups(); }
        }, T('刷新备份'));

        var node = E('div', { class: 'cbi-map' }, [
            E('h2', {}, T('AdGuard Home 控制中心')),
            E('div', { class: 'cbi-map-descr' }, T('实时状态监控 · 服务控制 · 日志查看 · 一键升级')),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('实时仪表盘')),
                E('table', { class: 'table cbi-section-table', style: 'width:100%; max-width:650px;' }, [
                    /* 核心部署行由 updateStatusUI 每 5 秒同步：安装/损坏/重装后无需刷新页面 */
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'width:32%;font-weight:bold' }, T('核心部署')),
                        E('td', { class: 'td' }, [
                            (self.coreStatusEl = E('span', {
                                style: isBinInstalled ? 'color:#2dca73;font-weight:bold' : 'color:#e74c3c;font-weight:bold'
                            }, isBinInstalled
                                ? T('✔ 已下载') + ' (' + (status.bin_path || '/opt/AdGuardHome/AdGuardHome') + ')'
                                : T('✖ 未安装'))),
                            (self.installCoreBtn = E('button', {
                                class: 'btn cbi-button cbi-button-apply',
                                style: 'margin-left:8px' + (isBinInstalled ? ';display:none' : ''),
                                click: function() { self.doInstallCore(); }
                            }, T('下载安装')))
                        ])
                    ]),
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('核心版本')),
                        E('td', { class: 'td' }, [versionCode])
                    ]),
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('服务状态')),
                        E('td', { class: 'td' }, [
                            (self.serviceStatusEl = E('span', {
                                style: isServiceInstalled ? 'color:#2dca73' : 'color:#f39c12;font-weight:bold'
                            }, isServiceInstalled ? T('✔ 已安装系统服务') : T('⚠️ 未注册服务'))),
                            isServiceInstalled ? '' : (self.registerServiceBtn = E('button', {
                                class: 'btn cbi-button cbi-button-apply',
                                style: 'margin-left:8px;background-color:#9b59b6;color:#fff!important;text-shadow:0 -1px 0 rgba(0,0,0,0.3);font-weight:bold',
                                click: function() { self.execAction('install_service'); }
                            }, T('注册系统服务')))
                        ])
                    ]),
                    /* Autostart is read from the actual /etc/rc.d/S?? symlink, not hardcoded.
                       The button only ever enables it: once enabled, no disable button is shown.
                       开机自启读自真实的 /etc/rc.d/S?? 软链，不再写死；仅提供「启用」单向操作，
                       已启用时只显示状态、不显示关闭按钮。updateStatusUI 负责同步。 */
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('开机自启')),
                        E('td', { class: 'td' }, [
                            (self.autostartStatusEl = E('span', {}, '')),
                            (self.autostartBtnEl = E('button', {
                                class: 'btn cbi-button cbi-button-action',
                                style: 'margin-left:8px;padding:1px 8px;font-size:12px',
                                click: function() { self.setAutostart(true); }
                            }, T('启用开机自启动')))
                        ])
                    ]),
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('运行状态')),
                        E('td', { class: 'td' }, [runningSpan])
                    ]),
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('Web 端口')),
                        E('td', { class: 'td' }, [portSpan])
                    ]),
                    E('tr', { class: 'tr' }, [
                        E('td', { class: 'td', style: 'font-weight:bold' }, T('管理入口')),
                        E('td', { class: 'td' }, [urlContainer])
                    ])
                ])
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('服务控制台')),
                E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [
                    E('div', { style: 'margin-bottom:12px;' }, [
                        E('strong', {}, T('当前控制模式：')),
                        E('span', { style: isServiceInstalled ? 'color:#2dca73;font-weight:bold' : 'color:#f39c12;font-weight:bold' },
                            isServiceInstalled ? T('Init.d 系统服务级调用') : T('AdGuardHome 二进制直接控制（命令保底）'))
                    ]),
                    E('button', { class: 'btn cbi-button cbi-button-apply', style: 'margin-right:10px', click: function() { self.execAction('start'); } }, T('启动服务')),
                    E('button', { class: 'btn cbi-button cbi-button-action', style: 'margin-right:10px', click: function() { self.execAction('restart'); } }, T('重启服务')),
                    E('button', { class: 'btn cbi-button cbi-button-reset', style: 'margin-right:10px', click: function() { self.execAction('stop'); } }, T('停止服务')),
                    isServiceInstalled ? '' : E('button', { class: 'btn cbi-button cbi-button-apply', style: 'background-color:#9b59b6;color:#ffffff!important; text-shadow:0 -1px 0 rgba(0,0,0,0.3); font-weight:bold', click: function() { self.execAction('install_service'); } }, T('注册系统服务'))
                ])
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('网络代理')),
                proxyContainer
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('面板版本')),
                E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [
                    E('div', { style: 'margin-bottom:12px;' }, [
                        E('strong', {}, T('当前面板版本：')),
                        dashCurrCode,
                        E('strong', {}, T('面板最新版本：')),
                        dashLatestCode,
                        E('strong', {}, T('浏览器已加载：')),
                        dashLoadedCode
                    ]),
                    dashCheckBtn,
                    dashUpgradeBtn,
                    dashReloadBtn
                ])
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('备份管理')),
                E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [
                    E('div', { style: 'margin-bottom:12px;' }, [
                        refreshBackupsBtn,
                        E('span', { style: 'margin-left:10px; font-size:11px; color:' + theme.mutedColor }, T('列出 /root/agh_backup_* 备份目录，可恢复或删除'))
                    ]),
                    backupsListEl
                ])
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('AdGuardHome 版本')),
                E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [
                    E('div', { style: 'margin-bottom:12px;' }, [
                        E('strong', {}, T('当前 AdGuardHome 版本：')),
                        E('code', { style: 'margin-right:20px' }, versionStr),
                        E('strong', {}, T('AdGuardHome 最新版本：')),
                        latestVersionCode
                    ]),
                    checkUpdateBtn,
                    upgradeBtn,
                    forceBtn,
                    E('div', { style: 'margin-top:10px;font-size:11px;color:' + theme.mutedColor }, T('仅支持稳定版（stable）渠道升级；不会切换到 beta/edge 渠道。'))
                ])
            ]),

            E('div', { class: 'cbi-section' }, [
                E('h3', {}, T('日志查看器')),
                E('div', { style: 'padding:15px; background:' + theme.panelBg + '; border:1px solid ' + theme.panelBorder + '; border-radius:4px' }, [
                    refreshLogBtn,
                    clearLogBtn,
                    autoRefreshLogLabel,
                    E('div', { style: secStyle }, T('AdGuardHome 状态')),
                    statusPre,
                    E('div', { style: secStyle }, T('执行 / 升级日志')),
                    execPre,
                    E('div', { style: secStyle }, T('系统 / 运行日志')),
                    sysPre
                ])
            ])
        ]);

        this.rootNode = node;
        this.startPolling();

        /* 代理控件：预填 + 安全事件绑定 / Proxy control: prefill + safe event binding */
        this.prefillProxy(status.proxy || '');
        this.bindProxyEvents();

        // 自动触发核心与面板更新检查 + 加载备份列表 + 自动测试代理连通性（页面加载即测，让用户"心里有数"）
        // Auto-trigger core & panel update checks + load backup list + auto-test proxy connectivity (test on load so the user is informed)
        setTimeout(function() {
            self.checkUpdate();
            self.checkDashboardUpdate();
            self.fetchBackups();
            self.sendGeoProbe();
            self.testProxyAll();
        }, 1000);

        return node;
    },

    updateStatusUI: function(status) {
        this.statusData = status;
        var theme = _themeStyles();
        var isRunning = !!status.running;
        var pid = status.pid || '—';
        var versionStr = status.version || T('未知');
        var port = status.port || 3000;

        if (this.versionEl) {
            this.versionEl.textContent = versionStr;
        }

        if (this.coreStatusEl) {
            var hasCore = !!status.installed;
            this.coreStatusEl.textContent = hasCore
                ? T('✔ 已下载') + ' (' + (status.bin_path || '/opt/AdGuardHome/AdGuardHome') + ')'
                : T('✖ 未安装');
            this.coreStatusEl.style.color = hasCore ? '#2dca73' : '#e74c3c';
            this.coreStatusEl.style.fontWeight = 'bold';
            if (this.installCoreBtn) {
                this.installCoreBtn.style.display = hasCore ? 'none' : '';
            }
        }

        if (this.runningEl) {
            this.runningEl.textContent = isRunning
                ? T('● 正在运行') + (pid !== '—' ? ' (PID ' + pid + ')' : '')
                : T('■ 已停止');
            this.runningEl.style.color = isRunning ? '#2dca73' : '#e74c3c';
            this.runningEl.style.fontWeight = 'bold';
        }

        if (this.serviceStatusEl) {
            var hasService = !!status.service_installed;
            this.serviceStatusEl.textContent = hasService ? T('✔ 已安装系统服务') : T('⚠️ 未注册服务');
            this.serviceStatusEl.style.color = hasService ? '#2dca73' : '#f39c12';
            if (this.registerServiceBtn) {
                this.registerServiceBtn.style.display = hasService ? 'none' : '';
            }
        }

        if (this.autostartStatusEl && this.autostartBtnEl) {
            var hasService = !!status.service_installed;
            var auto = hasService && !!status.autostart;
            this.autostartStatusEl.textContent = !hasService ? T('—（未注册服务）')
                : (auto ? T('✔ 已启用开机自启') : T('✖ 未启用开机自启'));
            this.autostartStatusEl.style.color = !hasService ? theme.mutedColor : (auto ? '#2dca73' : '#e74c3c');
            this.autostartStatusEl.style.fontWeight = hasService ? 'bold' : 'normal';
            /* 仅未启用时显示「启用开机自启动」；已启用时隐藏按钮，不提供关闭入口 */
            this.autostartBtnEl.style.display = (hasService && !auto) ? '' : 'none';
            this.autostartBtnEl.textContent = T('启用开机自启动');
        }

        if (this.portEl) {
            this.portEl.textContent = String(port);
        }

        if (this.urlEl) {
            this.urlEl.innerHTML = '';
            if (isRunning) {
                var targetUrl = window.location.protocol + '//' + window.location.hostname + ':' + port;
                this.urlEl.appendChild(E('a', { href: targetUrl, target: '_blank', style: 'font-weight:bold;color:' + theme.linkColor }, targetUrl));
            } else {
                this.urlEl.textContent = T('服务未启动');
            }
        }
    },

    /* ── Proxy control logic ── */
    /* 预置镜像（默认 gh-proxy.com / 备选 ghfast.top）只在中国大陆有效：境外时收起这些行。
     * 「直连」与两个「自定义」输入框始终保留（手动输入永远可用）。
     * Built-in mirrors serve mainland CN only: collapse them outside CN. Direct and both custom
     * inputs always stay visible. */
    _setMirrorVisible: function(visible) {
        var rows = this.proxyMirrorRows || [];
        for (var i = 0; i < rows.length; i++) {
            rows[i].style.display = visible ? '' : 'none';
        }
    },

    /* 把输入框里的地址规范化为镜像前缀（补结尾 /）/ Normalize a typed mirror prefix (add trailing '/'). */
    normMirrorAddr: function(v) {
        v = (v || '').trim();
        if (!v) return '';
        return v.charAt(v.length - 1) === '/' ? v : v + '/';
    },

    /* UI 键 → wire 规格（'' = 直连）。预置项的键本身即规格。
     * UI key -> wire spec ('' = direct). Preset keys are already specs. */
    specOfKey: function(key) {
        if (key === '__custom_mirror__') {
            var mv = this.proxyCustomMirrorInput ? (this.proxyCustomMirrorInput.value || '').trim() : '';
            return mv ? ('mirror|' + this.normMirrorAddr(mv)) : '';
        }
        if (key === '__custom_proxy__') {
            var pv = this.proxyCustomProxyInput ? (this.proxyCustomProxyInput.value || '').trim() : '';
            return pv ? ('proxy|' + pv) : '';
        }
        return key;
    },

    /* 兼容旧名 / Backwards-compatible alias. */
    getProxyByKey: function(key) { return this.specOfKey(key); },

    /* 境外 + 当前选中的是「镜像」类型 → 自动回退到直连（并持久化），同时收起预置镜像行。
     * 返回 true 表示发生了回退（调用方据此在横幅上明示，而不是静默生效一个看不见的代理）。
     * Outside CN with a MIRROR selected: fall back to Direct (persisted) and collapse the preset
     * mirror rows. Returns true when a fallback happened, so the banner can say so explicitly. */
    _syncRegionPolicy: function() {
        var hide = !!(this.geoData && this.geoData.is_cn === false);
        this._setMirrorVisible(!hide);
        if (!hide) return false;
        var sel = this.getSelectedProxy();
        var m = sel.match(/^(mirror|proxy)\|(.*)$/);
        var isMirror = m ? (m[1] === 'mirror' && m[2] !== '') : (sel !== '');
        if (!isMirror) return false;
        for (var i = 0; i < (this.proxyRadioEls || []).length; i++) {
            if (this.proxyRadioEls[i].proxy === '') { this.proxyRadioEls[i].radioEl.checked = true; break; }
        }
        if (this.proxyCustomMirrorInput) { this.proxyCustomMirrorInput.value = ''; }
        /* 不再先乐观改本地状态：持久化失败时 statusData.proxy 会与实际配置永久不一致。
         * 成功与否由 _persistProxy 内部更新。/ No more optimistic local mutation: on a failed
         * persist statusData.proxy would diverge from the real config forever. _persistProxy
         * updates it only on success. */
        this._persistProxy('');
        return true;
    },

    prefillProxy: function(proxy) {
        if (!this.proxyRadioEls) return;
        var spec = (proxy === null || proxy === undefined) ? '' : String(proxy);
        var mode = 'mirror', addr = '';
        var m = spec.match(/^(mirror|proxy)\|(.*)$/);
        if (m) { mode = m[1]; addr = m[2]; }
        else { addr = spec; }   /* 旧版格式：裸值 = 镜像前缀 / legacy: a bare value is a mirror prefix */

        var candidates;
        if (addr === '') { candidates = ['']; }
        else if (mode === 'mirror') { candidates = ['mirror|' + addr, 'mirror|' + this.normMirrorAddr(addr), addr]; }
        else { candidates = ['proxy|' + addr, addr]; }

        var matched = null;
        for (var i = 0; i < this.proxyRadioEls.length && !matched; i++) {
            var r = this.proxyRadioEls[i];
            for (var k = 0; k < candidates.length; k++) {
                if (r.proxy === candidates[k]) { matched = r; break; }
            }
        }
        if (this.proxyCustomMirrorInput) { this.proxyCustomMirrorInput.value = ''; }
        if (this.proxyCustomProxyInput) { this.proxyCustomProxyInput.value = ''; }

        if (matched) {
            matched.radioEl.checked = true;
        } else if (addr !== '') {
            /* 自定义项：按类型回填到对应输入框 / custom: refill the input that matches the type */
            if (mode === 'proxy' && this.proxyCustomProxyInput) {
                this.proxyCustomProxyInput.value = addr;
                if (this.proxyCustomProxyRadio) { this.proxyCustomProxyRadio.checked = true; }
            } else if (this.proxyCustomMirrorInput) {
                this.proxyCustomMirrorInput.value = addr;
                if (this.proxyCustomMirrorRadio) { this.proxyCustomMirrorRadio.checked = true; }
            }
        } else {
            for (var q = 0; q < this.proxyRadioEls.length; q++) {
                if (this.proxyRadioEls[q].proxy === '') { this.proxyRadioEls[q].radioEl.checked = true; break; }
            }
        }
        /* 地区已探明时同步地区策略（prefill 可能晚于 geo 执行）/ Re-apply the region policy
         * in case prefill runs after the geo probe. */
        this._syncRegionPolicy();
    },

    getSelectedProxy: function() {
        if (!this.proxyRadioEls) return '';
        for (var i = 0; i < this.proxyRadioEls.length; i++) {
            var r = this.proxyRadioEls[i];
            if (r.radioEl && r.radioEl.checked) return this.specOfKey(r.proxy);
        }
        return '';
    },

    bindProxyEvents: function() {
        var self = this;
        var items = this.proxyRadioEls || [];
        
        for (var i = 0; i < items.length; i++) {
            (function(r) {
                if (r.testBtn) {
                    r.testBtn.addEventListener('click', function(e) {
                        e.preventDefault();
                        e.stopPropagation();
                        self.testProxyOne(r.proxy);
                    });
                }
                /* 切换代理即时持久化：让 check / upgrade 请求真正使用所选代理 / Persist proxy selection on change so check & upgrade requests actually use it */
                if (r.radioEl) {
                    r.radioEl.addEventListener('change', function() {
                        self._persistProxy(self.getProxyByKey(r.proxy));
                    });
                }
            })(items[i]);
        }

        /* 修复死循环点：改用 input 事件，且绝对不上锁/不触发 focus 递归级联 / Fix infinite-loop point: use the input event instead, and never lock / never trigger focus recursion cascade */
        var customInputs = [
            { input: this.proxyCustomMirrorInput, radio: this.proxyCustomMirrorRadio },
            { input: this.proxyCustomProxyInput,  radio: this.proxyCustomProxyRadio }
        ];
        for (var ci = 0; ci < customInputs.length; ci++) {
            (function(c) {
                var inp = c.input;
                if (!inp) return;
                inp.addEventListener('input', function() {
                    if (c.radio && !c.radio.checked) { c.radio.checked = true; }
                });
                /* 自定义项提交（失焦/回车）后即时持久化；注意写入的是带类型的完整规格
                 * （mirror|<prefix> / proxy|<addr>），不是裸地址 / Persist the full TYPED spec on
                 * commit (blur/Enter) — not the bare address. */
                inp.addEventListener('change', function() {
                    if (c.radio) c.radio.checked = true;
                    var v = self.specOfKey(c.radio ? c.radio.value : '');
                    self._persistProxy(v);
                });
                inp.addEventListener('keydown', function(e) {
                    if (e.key === 'Enter' || e.keyCode === 13) { inp.blur(); }
                });
            })(customInputs[ci]);
        }

        if (this.proxyGlobalTestBtn) {
            this.proxyGlobalTestBtn.addEventListener('click', function(e) {
                e.preventDefault();
                e.stopPropagation();
                self.testProxyAll();
            });
        }

        if (this.geoReBtn) {
            this.geoReBtn.addEventListener('click', function(e) {
                e.preventDefault();
                e.stopPropagation();
                self.sendGeoProbe();
            });
        }
    },

    _setLatency: function(key, text, color) {
        var el = this.proxyLatencyEls && this.proxyLatencyEls[key];
        if (el) { el.textContent = text; el.style.color = color || ''; }
    },

    testProxyOne: function(key) {
        var self = this;
        var proxy = this.specOfKey(key);
        var isCustom = (key === '__custom_mirror__' || key === '__custom_proxy__');

        if (isCustom && !proxy) {
            self._setLatency(key, T('地址不能为空'), '#e74c3c');
            return Promise.resolve();
        }

        this._setLatency(key, T('测试中...'), '#f39c12');
        return this.sendProxyTest(proxy).then(function(data) {
            if (data && data.ok) {
                var ms = (data.latency !== undefined && data.latency !== null) ? Math.round(data.latency) : '?';
                self._setLatency(key, T('可用') + ' (' + ms + T('毫秒') + ')', '#2dca73');
            } else {
                self._setLatency(key, T('不可用'), '#e74c3c');
            }
            return data;
        }).catch(function() {
            self._setLatency(key, T('测试失败'), '#e74c3c');
        });
    },

    testProxyAll: function() {
        var self = this;
        if (this.proxyBusy) return;
        this.proxyBusy = true;

        if (this.proxyGlobalTestBtn) {
            this.proxyGlobalTestBtn.disabled = true;
            this.proxyGlobalTestBtn.textContent = T('测试中...');
        }

        /* 跳过已收起的行：境外时预置镜像被收起，不再测试（省时也避免误报） / Skip collapsed rows */
        var items = (this.proxyRadioEls || []).filter(function(r) {
            return !r.row || r.row.style.display !== 'none';
        });
        /* 串行：对性能弱的路由器更友好（避免同时 5 个 curl 阻塞 Lua 进程） / Serial: friendlier to weak routers (avoid 5 concurrent curls blocking the Lua process) */
        (function run(i) {
            if (i >= items.length) {
                self.proxyBusy = false;
                if (self.proxyGlobalTestBtn) self.proxyGlobalTestBtn.disabled = false;
                if (self.proxyGlobalTestBtn) self.proxyGlobalTestBtn.textContent = T('测试所有');
                return;
            }
            self.testProxyOne(items[i].proxy).then(function() {
                run(i + 1);
            }).catch(function() {
                run(i + 1);
            });
        })(0);
    },

    /* ── Network egress / region detection ── */
    sendGeoProbe: function() {
        var self = this;
        if (this.geoBannerEl) { this.geoBannerEl.textContent = T('检测中...'); }
        var url = L.url('admin/services/adguardhome/geo_probe');
        return request.get(url).then(function(res) {
            /* LuCI 的 request.get() resolve 出来的是 Response 包装对象（status/headers/json()），
             * 必须先 res.json() 才是服务端载荷——漏掉这步会让 renderGeo 拿到包装对象，
             * data.ok 恒为 undefined，探测永远显示失败（服务端其实已成功）。
             * request.get() resolves to a Response wrapper; unwrap the JSON payload first,
             * otherwise renderGeo sees ok === undefined and always shows the failure branch. */
            return res.json();
        }).then(function(data) {
            self.renderGeo(data);
            self.geoData = data;
        }).catch(function() {
            self.renderGeo({ ok: false });
        });
    },

    renderGeo: function(data) {
        this.geoData = data || null;
        var el = this.geoBannerEl;
        if (!el) return;
        var theme = _themeStyles();
        var bg, border, color, main, hint;
        var diag = '';   /* 失败原因（curl 退出码 / stderr），原样展示，不翻译 / raw failure reason, untranslated */
        if (!data || !data.ok || !data.ip) {
            var _tried = (data && data.tried && data.tried.length) ? data.tried.join(', ') : '';
            var _errs = (data && data.errors && data.errors.length) ? data.errors : [];
            diag = _errs.length ? _errs[0] : (data ? (T('请求失败或超时（服务端未返回结果）')) : T('请求失败或超时（服务端未返回结果）'));
            main = T('未能检测网络出口 IP（可能网络受限）');
            hint = T('未能确定地区，如直连失败请手动选择代理') + (_tried ? ('（已尝试：' + _tried + '）') : '');
            bg = theme.panelBg; border = theme.panelBorder; color = theme.mutedColor;
        } else if (data.is_cn === true) {
            main = T('网络出口：') + T('中国') + ' · ' + (data.region || '') + ' ' + (data.city || '') + '（IP ' + data.ip + '）';
            hint = T('检测到位于中国大陆，直连 GitHub 可能受限，建议使用代理节点');
            bg = 'rgba(231,76,60,0.12)'; border = 'rgba(231,76,60,0.45)'; color = '#e74c3c';
        } else if (data.is_cn === false) {
            main = T('网络出口：') + (data.country || T('境外')) + ' / ' + (data.region || '') + ' ' + (data.city || '') + '（IP ' + data.ip + '）';
            hint = T('检测到位于境外，直连通常可用，代理为可选项');
            bg = 'rgba(45,202,115,0.12)'; border = 'rgba(45,202,115,0.45)'; color = '#2dca73';
        } else {
            main = T('网络出口：') + 'IP ' + data.ip + '（' + T('地区未知') + '）';
            hint = T('未能确定地区，如直连失败请手动选择代理');
            bg = theme.panelBg; border = theme.panelBorder; color = theme.mutedColor;
        }
        el.style.background = bg;
        el.style.border = '1px solid ' + border;
        el.style.color = color;

        /* 地区策略：境外 → 收起预置镜像行；若当前选中的是镜像类型则自动回退到直连（并持久化），
         * 回退是显式的（横幅写明），不会出现「看不见的代理仍在后台生效」。
         * Region policy: outside CN collapse the preset mirrors, and if a MIRROR spec is currently
         * selected fall back to Direct (persisted) — stated explicitly in the banner, never silent. */
        var fellBack = this._syncRegionPolicy();

        el.innerHTML = '';
        el.appendChild(E('div', { style: 'font-weight:bold' }, '🌏 ' + main));
        el.appendChild(E('div', { style: 'margin-top:4px; font-size:12px; opacity:0.92' }, hint));
        if (diag) {
            /* 失败原因直出（curl 退出码 + stderr / 缺 curl / 请求超时），诊断"为什么探测不到"
             * 全靠这一行——否则界面上一句"可能网络受限"根本分不清是缺命令、SSL、DNS 还是被墙。
             * Raw reason line: without it, "possibly network-restricted" cannot distinguish a
             * missing curl, an SSL error, a DNS failure, or a blocked host. */
            el.appendChild(E('div', {
                style: 'margin-top:5px; font-size:11px; opacity:0.8; font-family:monospace; word-break:break-all'
            }, '⚠ ' + diag));
        }
        if (fellBack) {
            el.appendChild(E('div', { style: 'margin-top:4px; font-size:12px; font-weight:bold' },
                T('已自动回退到「直连」：原先选中的镜像仅在中国大陆有效')
            ));
        } else if (data && data.is_cn === false) {
            el.appendChild(E('div', { style: 'margin-top:4px; font-size:12px; opacity:0.92' },
                T('预置镜像（仅中国大陆）已隐藏；如需代理请在下方自定义项填写')
            ));
            el.appendChild(E('div', { style: 'margin-top:2px; font-size:12px; opacity:0.92' },
                T('自定义的镜像源同样通常仅在中国大陆有效')
            ));
        }
    },

    /* ── Panel self-upgrade logic ── */
    checkDashboardUpdate: function() {
        var self = this;
        if (this.dashCheckBtn) {
            this.dashCheckBtn.disabled = true;
            this.dashCheckBtn.textContent = T('检查面板更新中...');
        }
        /* 检查过程/结果写入后端 EXEC_LOG，前端轮询日志查看器展示 / check process & result are written to EXEC_LOG; poll the log viewer to show them */
        this.startLogPolling();
        return this.fetchDashboardUpdate().then(function(res) {
            var curr = (res && res.current_version) || T('未知');
            var latest = (res && res.latest_version) || T('未知');
            if (self.dashCurrVerEl) self.dashCurrVerEl.textContent = curr;
            if (self.dashLatestVerEl) {
                if (res && res.need_update) {
                    self.dashLatestVerEl.textContent = latest;
                } else if (res && res.latest_version) {
                    self.dashLatestVerEl.textContent = latest + ' (' + T('面板已是最新版本') + ')';
                } else {
                    self.dashLatestVerEl.textContent = T('检查失败');
                }
            }
            if (self.dashUpgradeBtn && res && res.need_update) {
                self.dashUpgradeBtn.style.display = '';
            } else if (self.dashUpgradeBtn) {
                self.dashUpgradeBtn.style.display = 'none';
            }
        }).catch(function() {
            if (self.dashLatestVerEl) self.dashLatestVerEl.textContent = T('检查失败');
        }).then(function() {
            if (self.dashCheckBtn) {
                self.dashCheckBtn.disabled = false;
                self.dashCheckBtn.textContent = T('检查面板更新');
            }
        });
    },

    doDashboardUpgrade: function() {
        var self = this;
        var title = T('确认升级面板');
        var btn = E('button', { class: 'btn cbi-button cbi-button-apply', style: 'margin-left:10px' }, title);
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            ui.hideModal();
            var release = function() {
                btn.disabled = false;
                btn.textContent = title;
            };
            self.sendDashboardUpgrade().then(function(res) {
                /* 必须检查 success 字段：HTTP 200 不代表任务已启动（如 runner 写入失败返回 success:false）。
                   Must check the success field: HTTP 200 does not mean the task started (e.g. runner write failure returns success:false). */
                if (res && res.success) {
                    ui.addNotification(null, T('升级面板任务已启动，请在下方日志查看器中查看进度'), 'info');
                    self.startDashboardPolling();
                } else {
                    ui.addNotification(null, T('面板升级任务启动失败') + (res && res.error ? (': ' + res.error) : ''), 'error');
                    release();
                }
            }).catch(function() {
                ui.addNotification(null, T('面板升级任务启动失败'), 'error');
                release();
            });
        });

        ui.showModal(E('h4', {}, title), [
            E('p', {}, T('将从 GitHub 下载并部署最新版面板文件。期间 LuCI 会短暂重启。')),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    startDashboardPolling: function() {
        /* startLogPolling 已统一处理 === dashboard upgrade done / FAILED 检测 + 页面刷新 + _autoRefreshPaused 恢复 / startLogPolling already handles === dashboard upgrade done / FAILED detection + page refresh + _autoRefreshPaused restore */
        this.startLogPolling();
    },

    startPolling: function() {
        var self = this;
        if (this.pollInterval) clearInterval(this.pollInterval);
        this.pollInterval = setInterval(function() {
            if (!self.rootNode || !document.body.contains(self.rootNode)) {
                /* 视图已卸载：把三个定时器全部清掉。此前漏了 autoRefreshLogInterval，
                   用户开启「自动刷新日志」后切到别的 LuCI 页面，3 秒一次的 fetchLog
                   会一直跑下去，对已卸载的视图写 DOM 并持续占用 uhttpd。
                   View detached: clear all three timers. autoRefreshLogInterval used to be
                   missed, so with "auto refresh log" on, switching to another LuCI page left a
                   3 s fetchLog running forever against a detached view. */
                clearInterval(self.pollInterval);
                self.pollInterval = null;
                if (self.logPollInterval) {
                    clearInterval(self.logPollInterval);
                    self.logPollInterval = null;
                }
                if (self.autoRefreshLogInterval) {
                    clearInterval(self.autoRefreshLogInterval);
                    self.autoRefreshLogInterval = null;
                    self._autoRefreshPaused = false;
                }
                return;
            }
            self.fetchStatus().then(function(data) {
                self.updateStatusUI(data);
            }).catch(function() {});
        }, 5000);
    },

    /* 把服务端拉取的 EXEC_LOG 增量合并进累计缓冲区：跨多次检查不丢失历史（除非手动清空） / Merge the pulled EXEC_LOG into the accumulated buffer: history survives across checks (until manual clear) */
    /* 把服务端拉取的某段日志增量合并进该段累计缓冲区，返回 { acc, last }。
       同段内服务端在尾部追加 → 只并入新增；新一轮（服务端被清空重写）→ 整段作为新块追加，避免重复。
       Merge a server-pulled segment into that segment's accumulator; returns { acc, last }.
       Same run (server appends at tail) → merge only the new part; new run (server truncated then rewrote) → append whole block, avoid dupes. */
    _accumPart: function(acc, last, raw) {
        if (raw == null) return { acc: acc, last: last };
        if (raw.length === 0) return { acc: acc, last: raw };
        if (last.length === 0) {
            return { acc: raw, last: raw };
        }
        if (raw.length > last.length && raw.indexOf(last) === 0) {
            /* 同一次运行：服务端日志在末尾追加，只把新增部分并入累计 / same run: server log grew at the tail; merge only the new part */
            acc = acc + raw.slice(last.length);
        } else if (raw === last) {
            /* 无变化 / unchanged */
        } else {
            /* 新一轮（服务端被清空后重新写入）：整段作为新块并入，避免重复 / new run (server truncated then rewrote): append whole block as a new run, avoid duplicates */
            if (!(acc.length >= raw.length && acc.slice(-raw.length) === raw)) {
                acc = acc + "\n" + raw;
            }
        }
        return { acc: acc, last: raw };
    },

    /* 把三段日志分别渲染到固定位置：第一部位直接清除重载；第二、第三部分滚动追加 / Render the three log segments into fixed positions: part 1 clears+reloads; parts 2&3 scroll-append */
    _renderLog: function(data) {
        var self = this;
        if (!data) return;
        /* 第一部分：AdGuardHome 状态 —— 直接清除重载（每次都重新拉取，不累计） / Part 1: AGH status — clear + reload (always re-fetched, not accumulated) */
        if (self.statusLogEl) {
            self.statusLogEl.textContent = (data.status && data.status.trim()) || T('无状态信息');
            self.statusLogEl.scrollTop = self.statusLogEl.scrollHeight;
        }
        /* 第二部分：执行/升级日志 —— 滚动追加（行数封顶） / Part 2: exec/upgrade log — scroll-append (line-capped) */
        if (self.execLogEl) {
            var r2 = self._accumPart(self.execAccum, self.execLast, data.exec_log || '');
            self.execAccum = r2.acc;
            self.execLast = r2.last;
            self.execLogEl.textContent = self._tailLines(self.execAccum, self.MAX_LOG_LINES);
            self.execLogEl.scrollTop = self.execLogEl.scrollHeight;
        }
        /* 第三部分：系统/运行日志 —— 滚动追加（行数封顶） / Part 3: system/runtime log — scroll-append (line-capped) */
        if (self.sysLogEl) {
            var r3 = self._accumPart(self.sysAccum, self.sysLast, data.system_log || '');
            self.sysAccum = r3.acc;
            self.sysLast = r3.last;
            self.sysLogEl.textContent = self._tailLines(self.sysAccum, self.MAX_LOG_LINES);
            self.sysLogEl.scrollTop = self.sysLogEl.scrollHeight;
        }
    },

    /* 取最后 N 行（滚动窗口），避免 DOM 无限增长 / Take the last N lines (scrolling window) to avoid unbounded DOM growth */
    _tailLines: function(text, n) {
        if (!text) return '';
        var lines = text.split("\n");
        if (lines.length <= n) return text;
        return lines.slice(-n).join("\n");
    },

    refreshLog: function() {
        var self = this;
        this.fetchLog().then(function(data) {
            /* 三段各自渲染：第一部分清除重载，第二、三部分滚动追加 / render three segments: part1 clear+reload, parts2&3 scroll-append */
            self._renderLog(data);
        }).catch(function() {
            if (self.statusLogEl) self.statusLogEl.textContent = T('获取日志失败');
        });
    },

    clearLog: function() {
        var self = this;
        request.post(L.url('admin/services/adguardhome/clear_log')).then(function(res) {
            return res.json();
        }).then(function(d) {
            if (d && d.success) {
                /* 仅清视图：执行/升级日志(EXEC_LOG)已由服务端清空并持久；
                   系统/运行日志属系统自身，不在服务端删除，刷新后由 fetchLog 重新拉取继续显示；
                   此处清空当前三段视图并重置前端累计缓冲区（第一部分本就每次重载，无需累计）。
                   [EN] View-only clear: exec/upgrade log (EXEC_LOG) is already cleared & persisted server-side;
                   system/runtime log belongs to the system and is not deleted server-side;
                   after refresh fetchLog re-pulls it. Here we clear the three view segments and reset the
                   accumulators (part 1 is reloaded every time anyway, so it needs no accumulation). */
                if (self.statusLogEl) self.statusLogEl.textContent = "";
                if (self.execLogEl) self.execLogEl.textContent = "";
                if (self.sysLogEl) self.sysLogEl.textContent = "";
                self.execAccum = "";
                self.execLast = "";
                self.sysAccum = "";
                self.sysLast = "";
            } else {
                /* 同其它提示统一走 ui.addNotification（alert 会阻塞主线程）。
                   Consistent with the other notices (alert blocks the main thread). */
                ui.addNotification(null, (d && d.error) || T('清空失败'), 'error');
            }
        }).catch(function() { ui.addNotification(null, T('网络错误'), 'error'); });
    },

    autoRefreshLogInterval: null,
    _autoRefreshPaused: false,
    toggleAutoRefreshLog: function(enabled) {
        var self = this;
        if (this.autoRefreshLogInterval) {
            clearInterval(this.autoRefreshLogInterval);
            this.autoRefreshLogInterval = null;
        }
        if (enabled) {
            /* 自动刷新：3 秒间隔（与升级时的 2 秒轮询区分，避免冲突） / Auto-refresh: 3s interval (separate from the 2s upgrade poll to avoid conflicts) */
            this.autoRefreshLogInterval = setInterval(function() {
                /* 升级进行中时自动暂停（logPollInterval 已在工作），避免重复请求/覆盖升级通知 / Auto-pause while upgrade is in progress (logPollInterval is already running) to avoid duplicate requests / overwriting the upgrade notice */
                if (self.logPollInterval) return;
                if (self._autoRefreshPaused) return;
                self.refreshLog();
            }, 3000);
        }
    },

    startLogPolling: function() {
        var self = this;
        if (this.logPollInterval) clearInterval(this.logPollInterval);
        /* 升级开始：临时暂停自动刷新，等升级结束再恢复，避免两个定时器同时拉日志 / Upgrade start: temporarily pause auto-refresh, resume after upgrade ends, to avoid two timers pulling logs at once */
        var wasAuto = !!this.autoRefreshLogInterval;
        if (wasAuto) this._autoRefreshPaused = true;
        var pollCount = 0;
        this.logPollInterval = setInterval(function() {
            pollCount++;
            self.fetchLog().then(function(data) {
                self._logPollFail = 0;   /* 拉到日志即清零失败计数 / reset the failure counter on a good pull */
                /* 三段各自渲染：第一部分清除重载，第二、三部分滚动追加 / render three segments: part1 clear+reload, parts2&3 scroll-append */
                self._renderLog(data);
                if (data && data.exec_log) {
                    /* 完成/失败判定基于执行/升级日志（第二部分）中的标记 / completion/failure detection uses markers in the exec/upgrade log (part 2) */
                    var c = data.exec_log;
                    var done = false;
                    if (c.indexOf('FAILED') !== -1) {
                        done = true;
                        ui.addNotification(null, T('升级失败，已自动回滚；请检查日志与代理设置'), 'error');
                    } else if (c.indexOf('=== core upgrade done') !== -1
                            || c.indexOf('=== dashboard upgrade done') !== -1
                            || c.indexOf('=== core install done') !== -1
                            || c.indexOf('=== Reinstall done') !== -1
                            || c.indexOf('=== Restore from /root/agh_backup') !== -1
                            || c.indexOf('恢复完成（仅面板文件') !== -1) {
                        done = true;
                        ui.addNotification(null, T('升级完成，正在刷新页面...'), 'info');
                        setTimeout(function() {
                            window.location.href = window.location.pathname + '?_t=' + new Date().getTime();
                        }, 2000);
                    } else if (c.indexOf('=== check done ===') !== -1) {
                        /* 检查完成：仅停止轮询，不刷新页面 / check finished: stop polling only, no page refresh */
                        done = true;
                    }
                    if (done) {
                        clearInterval(self.logPollInterval);
                        self.logPollInterval = null;
                        /* 升级结束：恢复用户之前开启的自动刷新 / Upgrade end: resume the auto-refresh the user had enabled */
                        self._autoRefreshPaused = false;
                    }
                }
            }).catch(function() {
                /* 轮询失败不能全静默：一旦 fetchLog 持续失败，完成标记永远读不到，
                   轮询就会一直空转，用户得不到任何反馈。
                   Polling failures must not be fully silent: if fetchLog keeps failing the
                   completion marker is never seen, so the poll spins forever with no feedback. */
                self._logPollFail = (self._logPollFail || 0) + 1;
                if (self._logPollFail >= 5) {
                    clearInterval(self.logPollInterval);
                    self.logPollInterval = null;
                    self._logPollFail = 0;
                    self._autoRefreshPaused = false;
                    ui.addNotification(null, T('网络错误'), 'error');
                }
            });
            if (pollCount >= 150) {
                clearInterval(self.logPollInterval);
                self.logPollInterval = null;
                /* 轮询超时兜底：300 秒后停止，避免定时器永久空转 / safety: stop after 300 s */
                self._autoRefreshPaused = false;
            }
        }, 2000);
    },

    execAction: function(action) {
        var self = this;
        ui.showModal(E('h4', {}, T('执行中...')), [E('p', { class: 'spinning' }, action)]);
        this.sendAction(action).then(function(res) {
            ui.hideModal();
            if (res && res.success) {
                ui.addNotification(null, T('操作执行成功'), 'info');
                setTimeout(function() {
                    self.fetchStatus().then(function(data) { self.updateStatusUI(data); }).catch(function() {});
                }, 1500);
            } else {
                var msg = (res && res.output) || (res && res.error) || T('未知错误');
                ui.addNotification(null, T('操作失败: ') + msg, 'error');
            }
            /* 按钮点击后重新加载日志三段：第一部分(状态)清除重载，第二、三部分滚动追加 / after a button click, reload the three log segments: part1 clear+reload, parts2&3 scroll-append */
            self.refreshLog();
        }).catch(function(err) {
            ui.hideModal();
            ui.addNotification(null, T('执行异常: ') + (err.message || err), 'error');
            self.refreshLog();
        });
    },

    setAutostart: function(enabled) {
        var self = this;
        var btn = this.autostartBtnEl;
        if (btn) btn.disabled = true;
        return this.sendAutostart(enabled).then(function(res) {
            if (res && res.success) {
                ui.addNotification(null, enabled ? T('已启用开机自启') : T('已关闭开机自启'), 'info');
            } else {
                var msg = (res && (res.error || res.output)) || T('未知错误');
                ui.addNotification(null, T('操作失败: ') + msg, 'error');
            }
            return self.fetchStatus().then(function(data) { self.updateStatusUI(data); });
        }).catch(function(err) {
            ui.addNotification(null, T('执行异常: ') + (err.message || err), 'error');
        }).then(function() {
            if (btn) btn.disabled = false;
            self.refreshLog();
        });
    },

    checkUpdate: function() {
        var self = this;
        if (this.checkUpdateBtn) {
            this.checkUpdateBtn.disabled = true;
            this.checkUpdateBtn.textContent = T('检查 AdGuardHome 更新中...');
        }
        /* 检查过程/结果写入后端 EXEC_LOG，前端轮询日志查看器展示 / check process & result are written to EXEC_LOG; poll the log viewer to show them */
        this.startLogPolling();
        return this.fetchUpdate().then(function(res) {
            var latest = (res && res.latest_version) || T('未知');
            if (self.latestVersionEl) self.latestVersionEl.textContent = latest;
            var current = self.statusData ? (self.statusData.version || '') : '';
            if (latest && latest !== T('未知') && latest !== current && self.upgradeBtn) {
                self.upgradeBtn.style.display = '';
            } else if (latest && latest !== T('未知') && latest === current && self.latestVersionEl) {
                self.latestVersionEl.textContent = latest + ' (' + T('AdGuardHome 已是最新版本') + ')';
            }
        }).catch(function(err) {
            if (self.latestVersionEl) self.latestVersionEl.textContent = T('检查失败');
        }).then(function() {
            if (self.checkUpdateBtn) {
                self.checkUpdateBtn.disabled = false;
                self.checkUpdateBtn.textContent = T('检查 AdGuardHome 更新');
            }
        });
    },

    doInstallCore: function() {
        var self = this;
        var title = T('确认安装');
        var btn = E('button', { class: 'btn cbi-button cbi-button-apply', style: 'margin-left:10px' }, title);
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            ui.hideModal();
            var release = function() {
                btn.disabled = false;
                btn.textContent = title;
            };
            self.sendAction('install_core').then(function(res) {
                if (res && res.success) {
                    ui.addNotification(null, T('安装任务已启动，请在下方日志查看器中查看进度'), 'info');
                    self.startLogPolling();
                } else {
                    ui.addNotification(null, T('安装任务启动失败') + (res && res.error ? ': ' + res.error : ''), 'error');
                    release();
                }
            }).catch(function() {
                ui.addNotification(null, T('安装任务启动失败'), 'error');
                release();
            });
        });

        ui.showModal(E('h4', {}, T('下载安装 AdGuard Home')), [
            E('p', {}, T('将从 GitHub 官方脚本下载安装 AdGuard Home 核心。安装期间请保持网络连接。')),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    doUpgrade: function(force) {
        var self = this;
        var title = force ? T('确认强制重装') : T('确认升级');
        var desc = force
            ? T('将强制下载在线最新版本并覆盖安装当前版本。升级期间服务将中断。')
            : T('将下载并安装最新版本的 AdGuard Home 核心。升级期间服务可能短暂中断。');
        var btn = E('button', { class: 'btn cbi-button cbi-button-apply', style: 'margin-left:10px' }, title);
        btn.addEventListener('click', function() {
            if (btn.disabled) return;
            btn.disabled = true;
            btn.textContent = T('处理中...');
            ui.hideModal();
            var released = false;
            var release = function() {
                if (released) return;
                released = true;
                btn.disabled = false;
                btn.textContent = title;
            };
            self.sendUpgrade(force).then(function(res) {
                /* 必须读响应并检查 success：后端 runner 写入失败会返回 success:false，
                   而早先这里 `.then(function(){...})` 连形参都没有，一律弹「已启动」，
                   随后日志轮询空转 300 秒等一个永远不会出现的完成标记。
                   The response must be read and success checked: a failed runner write returns
                   success:false. The old code did not even declare a parameter, so it always
                   claimed the task had started and the log poll then spun for 300 s waiting for
                   a completion marker that never arrives. */
                if (res && res.success) {
                    var msg = force ? T('强制重装任务已启动，请在下方日志查看器中查看进度') : T('升级任务已启动，请在下方日志查看器中查看进度');
                    ui.addNotification(null, msg, 'info');
                    self.startLogPolling();
                } else {
                    ui.addNotification(null, T('升级任务启动失败') + (res && res.error ? ': ' + res.error : ''), 'error');
                    release();
                }
            }).catch(function() {
                ui.addNotification(null, T('升级任务启动失败'), 'error');
                release();
            });
        });

        ui.showModal(E('h4', {}, title), [
            E('p', {}, desc),
            E('div', { style: 'text-align:right; margin-top:15px;' }, [
                E('button', { class: 'btn cbi-button', click: function() { ui.hideModal(); } }, T('取消')),
                btn
            ])
        ]);
    },

    handleSaveApply: null,
    handleSave: null,
    handleReset: null
});
