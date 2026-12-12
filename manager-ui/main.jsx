import { createRoot } from 'react-dom/client';
import { useCallback, useEffect, useRef, useState } from 'react';
import { Button, ContextMenu, Dialog, Glass, SearchField, SegmentedControl, Switch } from 'glisse';

const TOKEN = new URLSearchParams(location.search).get('t') || '';
const THEME_KEY = 'shellmods-theme';

const DECL_TEXT = {
  declared: '已声明',
  undeclared: '未声明',
  broken: '损坏',
  unknown: '未知 mod',
};

const FEATURE_TEXT = {
  health: '血量',
  shell: '弹仓',
  item: '道具',
  stats: '统计',
  mp_read: '联机只读',
  turn: '回合',
  camera: '视角',
};

const LOG_LINE_ITEMS = [
  { value: '200', label: '200 行' },
  { value: '500', label: '500 行' },
  { value: '1000', label: '1000 行' },
];

async function api(path, options) {
  const opts = options || {};
  const headers = { 'X-ModCore-Token': TOKEN };
  if (opts.body !== undefined) headers['Content-Type'] = 'application/json';
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10000);
  let res;
  try {
    res = await fetch('/api' + path, {
      method: opts.method || 'GET',
      headers,
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
      cache: 'no-store',
      signal: controller.signal,
    });
  } catch (err) {
    if (err && err.name === 'AbortError') {
      throw new Error('服务 10 秒没有响应，可能已经卡死：请从托盘退出后重新运行 manager.cmd');
    }
    throw new Error('连不上本地服务：请确认管理器还在运行');
  } finally {
    clearTimeout(timer);
  }
  if (res.status === 403) throw new Error('token 无效，请从托盘或重新运行 manager.cmd 打开');
  let data = null;
  try { data = await res.json(); } catch (e) { data = null; }
  if (!data) throw new Error('服务端返回了无法解析的内容（HTTP ' + res.status + '）');
  return data;
}

function toBase64(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('读取文件失败'));
    reader.onload = () => {
      const bytes = new Uint8Array(reader.result);
      let binary = '';
      const step = 0x8000;
      for (let i = 0; i < bytes.length; i += step) {
        binary += String.fromCharCode.apply(null, bytes.subarray(i, i + step));
      }
      resolve(btoa(binary));
    };
    reader.readAsArrayBuffer(file);
  });
}

const SunIcon = () => (
  <svg viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth={1.6} strokeLinecap="round" aria-hidden>
    <circle cx="8" cy="8" r="2.9" />
    <path d="M8 1.4v1.5M8 13.1v1.5M1.4 8h1.5M13.1 8h1.5M3.3 3.3l1.1 1.1M11.6 11.6l1.1 1.1M12.7 3.3l-1.1 1.1M4.4 11.6l-1.1 1.1" />
  </svg>
);

const MoonIcon = () => (
  <svg viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth={1.6} strokeLinejoin="round" aria-hidden>
    <path d="M13.6 9.7A6 6 0 0 1 6.3 2.4a6 6 0 1 0 7.3 7.3z" />
  </svg>
);

function DeclTag({ state }) {
  return <span className={'tag ' + (state === 'declared' ? 'tag-ok' : 'tag-bad')}>{DECL_TEXT[state] || state}</span>;
}

function RuntimeTag({ ok }) {
  if (ok === true) return <span className="tag tag-ok">运行正常</span>;
  if (ok === false) return <span className="tag tag-bad">加载失败</span>;
  return <span className="tag">未运行</span>;
}

function App() {
  const [data, setData] = useState(null);
  const [stateError, setStateError] = useState('');
  const [busy, setBusy] = useState({});
  const [pending, setPending] = useState({});
  const [toastMsg, setToastMsg] = useState(null);
  const [ask, setAsk] = useState(null);
  const [logFilter, setLogFilter] = useState('');
  const [logLines, setLogLines] = useState('200');
  const [logText, setLogText] = useState('点「读取」查看日志尾部。');
  const [logHint, setLogHint] = useState('modcore.log');
  const [theme, setTheme] = useState(() => (document.documentElement.getAttribute('data-theme') === 'light' ? 'light' : 'dark'));
  const [over, setOver] = useState(false);

  const fileInput = useRef(null);
  const toastTimer = useRef(0);
  const retryTimer = useRef(0);
  const askResolve = useRef(null);

  const toast = useCallback((message, bad) => {
    setToastMsg({ message, bad: !!bad });
    clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToastMsg(null), 2000);
  }, []);

  // 要用同一个 Dialog 做二次确认，就得能 await 到用户的选择
  const askConfirm = useCallback((opts) => new Promise((resolve) => {
    if (askResolve.current) askResolve.current(false);
    askResolve.current = resolve;
    setAsk(opts);
  }), []);

  const settleAsk = useCallback((value) => {
    const resolve = askResolve.current;
    askResolve.current = null;
    setAsk(null);
    if (resolve) resolve(value);
  }, []);

  const setKey = useCallback((map, key, value) => {
    if (map === 'busy') setBusy((b) => ({ ...b, [key]: value }));
    else setPending((p) => ({ ...p, [key]: value }));
  }, []);

  const loadState = useCallback(async () => {
    try {
      const r = await api('/state');
      if (!r.ok) throw new Error(r.error || '读取失败');
      const d = r.data;
      setData(d);
      setStateError('');
      setLogHint(d.log.exists ? 'modcore.log · ' + Math.round(d.log.size / 1024) + ' KB' : 'modcore.log 还不存在，先进一次游戏。');
      return true;
    } catch (err) {
      clearTimeout(retryTimer.current);
      if (!/token/.test(err.message)) {
        setStateError('服务未响应 · 点此重试');
        retryTimer.current = setTimeout(loadState, 5000);
      }
      toast(err.message, true);
      return false;
    }
  }, [toast]);

  useEffect(() => {
    loadState();
    const onVisible = () => { if (!document.hidden) loadState(); };
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      document.removeEventListener('visibilitychange', onVisible);
      clearTimeout(retryTimer.current);
      clearTimeout(toastTimer.current);
    };
  }, [loadState]);

  async function action(key, path, body, okText) {
    setKey('busy', key, true);
    try {
      const r = await api(path, { method: 'POST', body: body || {} });
      if (!r.ok) {
        toast(r.error || '操作失败', true);
        return null;
      }
      toast(r.message || okText || '完成');
      await loadState();
      return r;
    } catch (err) {
      toast(err.message, true);
      return null;
    } finally {
      setKey('busy', key, false);
    }
  }

  async function toggleMod(id, enabled) {
    setKey('pending', id, true);
    try {
      const r = await api('/toggle', { method: 'POST', body: { id, enabled } });
      if (!r.ok) throw new Error(r.error || '写入失败');
      setData((d) => (d ? { ...d, mods: (d.mods || []).map((m) => (m.id === id ? { ...m, enabled } : m)) } : d));
    } catch (err) {
      toast(err.message, true);
    } finally {
      setKey('pending', id, false);
    }
  }

  async function deleteMod(m) {
    const ok = await askConfirm({
      title: '删除 mod「' + m.name + '」？',
      description: '整个 mod 文件夹会被删掉，删掉后找不回来。'
        + (m.enabled ? '它现在是启用状态，删掉后下次启动游戏就不会再加载。' : ''),
      confirmLabel: '删除',
      destructive: true,
    });
    if (!ok) return;
    setKey('busy', 'delete:' + m.id, true);
    try {
      const r = await api('/delete', { method: 'POST', body: { id: m.id, confirm: true } });
      if (!r.ok) throw new Error(r.error || '删除失败');
      toast('已删除 ' + m.id);
      await loadState();
    } catch (err) {
      toast(err.message, true);
    } finally {
      setKey('busy', 'delete:' + m.id, false);
    }
  }

  async function uninstallFramework() {
    const ok = await askConfirm({
      title: '卸载框架？',
      description: '把 ModCore 从 override.cfg 移除。mods 文件夹会保留，重新「安装 / 修复」可以装回来。',
      confirmLabel: '卸载',
      destructive: true,
    });
    if (!ok) return;
    action('uninstall', '/framework/uninstall', {}, '已卸载框架');
  }

  async function importFile(file) {
    if (!file) return;
    if (!/\.zip$/i.test(file.name)) {
      toast('只支持 .zip 压缩包', true);
      return;
    }
    let encoded;
    try {
      encoded = await toBase64(file);
    } catch (err) {
      toast(err.message, true);
      return;
    }
    const payload = { filename: file.name, data: encoded };
    setKey('busy', 'import', true);
    try {
      let r = await api('/import', { method: 'POST', body: payload });
      if (!r.ok && r.code === 'exists') {
        const ok = await askConfirm({
          title: '覆盖已存在的同名 mod？',
          description: r.error || 'mods 目录里已经有同 id 的 mod。',
          confirmLabel: '覆盖',
          destructive: true,
        });
        if (!ok) return;
        payload.overwrite = true;
        r = await api('/import', { method: 'POST', body: payload });
      }
      if (!r.ok) {
        toast(r.error || '导入失败', true);
        return;
      }
      toast('已导入 ' + r.name + ' v' + r.version);
      await loadState();
    } catch (err) {
      toast(err.message, true);
    } finally {
      setKey('busy', 'import', false);
    }
  }

  async function loadLog() {
    setKey('busy', 'log', true);
    try {
      const params = new URLSearchParams();
      params.set('lines', logLines);
      const q = logFilter.trim();
      if (q) params.set('q', q);
      const r = await api('/log?' + params.toString());
      if (!r.ok) throw new Error(r.error || '读取失败');
      const lines = r.data.lines || [];
      setLogText(lines.length ? lines.join('\n') : '没有匹配的日志行。');
      setLogHint('最近 ' + lines.length + ' 行 · ' + new Date().toLocaleTimeString());
    } catch (err) {
      toast(err.message, true);
    } finally {
      setKey('busy', 'log', false);
    }
  }

  function switchTheme() {
    const next = theme === 'light' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', next);
    try { localStorage.setItem(THEME_KEY, next); } catch (e) { /* 存不了就只在本次生效 */ }
    setTheme(next);
  }

  const light = theme === 'light';
  const themeLabel = light ? '切换到深色' : '切换到浅色';
  const fw = data && data.framework;
  const mods = (data && data.mods) || [];
  const session = data ? data.session : null;
  const coreVersion = fw ? fw.core_version : '--';

  let pillText = '正在读取状态…';
  let pillClass = 'pill pill-warn';
  if (stateError) {
    pillText = stateError;
    pillClass = 'pill pill-bad';
  } else if (fw) {
    if (fw.installed) { pillText = '框架已启用'; pillClass = 'pill pill-ok'; }
    else if (fw.cfg_exists) { pillText = '未启用'; pillClass = 'pill pill-warn'; }
    else { pillText = '未安装'; pillClass = 'pill pill-bad'; }
  }

  let frameHint = '正在检查 override.cfg…';
  if (stateError) frameHint = '读取不到状态。确认管理器还在运行，或点右上角重试。';
  else if (fw && fw.installed) frameHint = 'override.cfg 里只有 ModCore 一行，指向 ' + fw.cfg_path;
  else if (fw && fw.cfg_exists) frameHint = 'override.cfg 存在，但没有 ModCore 行。点「安装 / 修复」补上。';
  else if (fw) frameHint = '没有 override.cfg。点「安装 / 修复」创建。';

  let modsHint = '正在扫描 mods 目录…';
  if (mods.length) modsHint = '共 ' + mods.length + ' 个 mod。启用状态写入 mods.json，下次启动游戏生效。';
  else if (data) modsHint = 'mods 目录是空的。';

  let sessionHint = '读取 last_session.json…';
  if (session) sessionHint = '记录时间 ' + (session.time || '?') + ' · 引擎 ' + (session.engine || '?');
  else if (data) sessionHint = '还没有运行过游戏，这一项为空。';

  const feats = (session && session.features) || {};
  const sessionMods = (session && Array.isArray(session.mods)) ? session.mods : [];
  const conflictsRaw = session ? String(session.hotkey_conflicts == null ? '' : session.hotkey_conflicts).trim() : '';
  const conflictsKey = conflictsRaw.replace(/\s+/g, '');
  const showConflicts = conflictsKey !== '' && conflictsKey !== '{}' && conflictsKey !== '[]' && conflictsKey !== '0';

  // 右键菜单
  const pageMenuItems = [
    { label: '刷新状态', onSelect: () => loadState() },
    { label: '读取日志', onSelect: () => loadLog() },
    { label: light ? '切换到深色' : '切换到浅色', onSelect: switchTheme },
    'separator',
    { label: '启动游戏', onSelect: () => action('launch', '/game/launch', {}, '已启动游戏') },
    { label: '打开游戏目录', onSelect: () => action('openGame', '/open', { target: 'game' }) },
    { label: '打开 mods 目录', onSelect: () => action('openMods', '/open', { target: 'mods' }) },
    'separator',
    { label: '重新加载页面', onSelect: () => location.reload() },
  ];

  function modMenuItems(m) {
    return [
      {
        label: (m.enabled ? '停用' : '启用') + '（下次启动游戏生效）',
        disabled: !!pending[m.id],
        onSelect: () => toggleMod(m.id, !m.enabled),
      },
      'separator',
      { label: '删除', destructive: true, disabled: !!busy['delete:' + m.id], onSelect: () => deleteMod(m) },
    ];
  }

  // 输入框、日志区保留浏览器自带的右键菜单（要复制粘贴）
  function allowNativeMenu(e) {
    const t = e.target;
    if (t && t.closest && t.closest('input, textarea, pre, [contenteditable="true"]')) e.preventDefault();
  }

  return (
    <>
      <h1 className="sr-only">恶魔轮盘 Mod 管理器</h1>
      <ContextMenu aria-label="页面操作" className="page-area" items={pageMenuItems} onContextMenu={allowNativeMenu}>
      <main className="shell">
        <div className="top-sticky">
          <Glass variant="regular" className="topbar">
            <div className="top-text">
              <div className="top-title">恶魔轮盘 Mod 管理器</div>
              <p className="top-sub">ShellMods · ModCore {coreVersion} · API v1 · 端口 {location.port || '?'}</p>
            </div>
            <div className="top-right">
              <button type="button" className={pillClass} role="status" onClick={loadState}>{pillText}</button>
              <Button icon={light ? <MoonIcon /> : <SunIcon />} aria-label={themeLabel} title={themeLabel} onClick={switchTheme} />
            </div>
          </Glass>
          <div className={'toast-wrap' + (toastMsg ? ' show' : '')}>
            <Glass
              variant="regular"
              className={'toast' + (toastMsg && toastMsg.bad ? ' bad' : '')}
              role="status"
              aria-live="polite"
            >
              {toastMsg ? toastMsg.message : ''}
            </Glass>
          </div>
        </div>

        <Glass variant="regular" className="card">
          <div className="card-head">
            <div className="card-head-text">
              <h2>框架</h2>
              <p className="hint">{frameHint}</p>
            </div>
            <div className="row-actions">
              <Button variant="filled" loading={!!busy.install} onClick={() => action('install', '/framework/install', {}, '框架已安装')}>安装 / 修复</Button>
              <Button
                disabled={!!busy.uninstall}
                onClick={uninstallFramework}
              >
                卸载框架
              </Button>
            </div>
          </div>
          <div className="row-actions">
            <Button size="sm" disabled={!!busy.launch} onClick={() => action('launch', '/game/launch', {}, '已启动游戏')}>启动游戏</Button>
            <Button size="sm" disabled={!!busy.openGame} onClick={() => action('openGame', '/open', { target: 'game' })}>打开游戏目录</Button>
            <Button size="sm" disabled={!!busy.openMods} onClick={() => action('openMods', '/open', { target: 'mods' })}>打开 mods 目录</Button>
          </div>
        </Glass>

        <Glass variant="regular" className="card">
          <div className="card-head">
            <div className="card-head-text">
              <h2>Mod</h2>
              <p className="hint">{modsHint}</p>
            </div>
            <Button size="sm" disabled={!!busy.refresh} onClick={() => { setKey('busy', 'refresh', true); loadState().then(() => setKey('busy', 'refresh', false)); }}>刷新</Button>
          </div>
          <ul className="mod-list">
            {mods.length === 0 && (
              <li className="mod"><div className="mod-main"><span className="mod-meta">{data ? '还没有任何 mod，先导入一个。' : '正在读取…'}</span></div></li>
            )}
            {mods.map((m) => {
              const detailCls = m.decl_state === 'declared' ? '' : (m.decl_state === 'undeclared' ? ' is-warn' : ' is-bad');
              return (
                <li className="mod" key={m.id}>
                  <ContextMenu aria-label={'mod「' + m.name + '」'} className="mod-row" items={modMenuItems(m)}>
                    <div className="mod-main">
                      <div className="mod-title">
                        <span className="mod-name">{m.name}</span>
                        <DeclTag state={m.decl_state} />
                        <RuntimeTag ok={m.runtime_ok} />
                      </div>
                      <div className="mod-meta">{m.id} · v{m.version} · API v{m.api_version} · 依赖：{m.requires || '无'}</div>
                      <div className={'mod-detail' + detailCls}>{m.decl_detail}</div>
                    </div>
                    <div className="mod-actions">
                      <label className="switch-row">
                        <Switch aria-label={'启用 ' + m.name} checked={!!m.enabled} disabled={!!pending[m.id]} onCheckedChange={(checked) => toggleMod(m.id, checked)} />
                        <span className="sw-label">{m.enabled ? '已启用' : '已停用'}</span>
                      </label>
                      <Button size="sm" destructive disabled={!!busy['delete:' + m.id]} onClick={() => deleteMod(m)}>删除</Button>
                    </div>
                  </ContextMenu>
                </li>
              );
            })}
          </ul>
        </Glass>

        <Glass variant="regular" className="card">
          <div className="card-head">
            <div className="card-head-text">
              <h2>导入</h2>
              <p className="hint">只接受带 <code>mod.api.json</code> 声明并按 ShellMods API 开发的 mod。声明通过即导入，能不能正常跑由游戏内日志判断。</p>
            </div>
          </div>
          <div
            className={'dropzone' + (over ? ' is-over' : '')}
            role="button"
            tabIndex={0}
            aria-busy={!!busy.import}
            aria-label="选择或拖入 mod 压缩包"
            onClick={() => fileInput.current && fileInput.current.click()}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                if (fileInput.current) fileInput.current.click();
              }
            }}
            onDragEnter={(e) => { e.preventDefault(); setOver(true); }}
            onDragOver={(e) => { e.preventDefault(); setOver(true); }}
            onDragLeave={(e) => { e.preventDefault(); setOver(false); }}
            onDrop={(e) => {
              e.preventDefault();
              setOver(false);
              importFile(e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]);
            }}
          >
            <p className="drop-title">把 .zip 拖到这里</p>
            <p className="drop-sub">或点击选择文件 · 单包单 mod</p>
            <input
              ref={fileInput}
              type="file"
              accept=".zip"
              hidden
              onChange={() => {
                const f = fileInput.current && fileInput.current.files && fileInput.current.files[0];
                if (fileInput.current) fileInput.current.value = '';
                importFile(f);
              }}
            />
          </div>
        </Glass>

        <Glass variant="regular" className="card">
          <div className="card-head">
            <div className="card-head-text">
              <h2>上次游戏运行</h2>
              <p className="hint">{sessionHint}</p>
            </div>
          </div>
          <div className="session">
            {!session && <p className="session-note">{data ? '进一次游戏后会自动写入 last_session.json。' : '正在读取…'}</p>}
            {session && (
              <>
                <div className="session-grid">
                  {Object.keys(FEATURE_TEXT).map((key) => {
                    const on = !!feats[key];
                    return (
                      <div className={'feat ' + (on ? 'on' : 'off')} key={key}>
                        <span>{FEATURE_TEXT[key]}</span>
                        <b>{on ? '可用' : '不可用'}</b>
                      </div>
                    );
                  })}
                </div>
                <div>
                  <p className="session-note">框架 v{session.core_version} · API v{session.api_version}</p>
                  {sessionMods.length === 0 && <p className="session-note">这一局没有加载任何 mod。</p>}
                  {sessionMods.map((m) => (
                    <p className={'session-note' + (m.ok ? '' : ' bad')} key={m.id + m.version}>
                      {m.ok ? '正常加载' : '加载失败'} · {m.id} v{m.version}{m.ok ? '' : ' · ' + m.reason}
                    </p>
                  ))}
                  {showConflicts && <p className="session-note bad">热键冲突：{conflictsRaw}</p>}
                </div>
              </>
            )}
          </div>
        </Glass>

        <Glass variant="regular" className="card">
          <div className="card-head">
            <div className="card-head-text">
              <h2>日志</h2>
              <p className="hint">{logHint}</p>
            </div>
            <div className="log-tools">
              <SearchField
                aria-label="过滤日志关键词"
                placeholder="过滤关键词"
                style={{ width: 170 }}
                value={logFilter}
                onValueChange={setLogFilter}
                onKeyDown={(e) => { if (e.key === 'Enter') loadLog(); }}
              />
              <SegmentedControl aria-label="读取行数" items={LOG_LINE_ITEMS} value={logLines} onValueChange={setLogLines} />
              <Button variant="filled" loading={!!busy.log} onClick={loadLog}>读取</Button>
            </div>
          </div>
          <pre className="log" tabIndex={0}>{logText}</pre>
        </Glass>

        <footer className="foot">
          <p>只监听 127.0.0.1，每次启动生成一次性 token。改动只在下次启动游戏时生效。</p>
          <p>非官方作品 · 仅单机使用 · 可能影响存档与成就，请先备份。</p>
        </footer>
      </main>
      </ContextMenu>

      <Dialog
        open={!!ask}
        onOpenChange={(open) => { if (!open) settleAsk(false); }}
        title={ask ? ask.title : ''}
        description={ask ? ask.description : ''}
        actions={(
          <>
            <Button onClick={() => settleAsk(false)}>取消</Button>
            <Button destructive={!!(ask && ask.destructive)} onClick={() => settleAsk(true)}>
              {ask ? (ask.confirmLabel || '确定') : '确定'}
            </Button>
          </>
        )}
      />
    </>
  );
}

createRoot(document.getElementById('root')).render(<App />);
