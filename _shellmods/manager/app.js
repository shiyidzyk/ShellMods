(() => {
  'use strict';

  const token = new URLSearchParams(location.search).get('t') || '';

  const el = (id) => document.getElementById(id);
  const els = {
    framePill: el('framePill'),
    frameHint: el('frameHint'),
    coreVer: el('coreVer'),
    port: el('port'),
    shells: el('shells'),
    themeBtn: el('themeBtn'),
    modsHint: el('modsHint'),
    modList: el('modList'),
    sessionHint: el('sessionHint'),
    sessionBody: el('sessionBody'),
    logHint: el('logHint'),
    logView: el('logView'),
    logFilter: el('logFilter'),
    logLines: el('logLines'),
    dropzone: el('dropzone'),
    fileInput: el('fileInput'),
    toast: el('toast'),
    modal: el('modal'),
    modalTitle: el('modalTitle'),
    modalBody: el('modalBody'),
    modalOk: el('modalOk'),
    modalCancel: el('modalCancel'),
  };

  /* ---------------- 主题 ---------------- */

  const THEME_KEY = 'shellmods.theme';

  function currentTheme() {
    return document.documentElement.dataset.theme === 'light' ? 'light' : 'dark';
  }

  function applyTheme(theme, persist) {
    document.documentElement.dataset.theme = theme;
    els.themeBtn.textContent = theme === 'light' ? '浅色' : '深色';
    els.themeBtn.setAttribute('aria-label', theme === 'light' ? '当前浅色，点击切换为深色' : '当前深色，点击切换为浅色');
    els.themeBtn.setAttribute('aria-pressed', theme === 'light' ? 'true' : 'false');
    if (persist) {
      try { localStorage.setItem(THEME_KEY, theme); } catch (e) { }
    }
  }

  let toastTimer = 0;

  function toast(message, bad) {
    const t = els.toast;
    t.textContent = message;
    t.classList.toggle('bad', !!bad);
    t.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.classList.remove('show'), 3200);
  }

  function esc(value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  async function api(path, options) {
    const opts = options || {};
    const headers = { 'X-ModCore-Token': token };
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

  function setBusy(btn, busy) {
    if (!btn) return;
    btn.disabled = !!busy;
  }

  /* ---------------- 模态确认框 ---------------- */

  let modalResolve = null;
  let modalTrigger = null;

  function confirmDialog(opts) {
    return new Promise((resolve) => {
      if (modalResolve) {
        const prev = modalResolve;
        modalResolve = null;
        prev(false);
      }
      modalResolve = resolve;
      modalTrigger = document.activeElement;
      els.modalTitle.textContent = opts.title || '确认操作';
      els.modalBody.textContent = opts.body || '';
      els.modalOk.textContent = opts.okText || '确定';
      els.modalOk.classList.toggle('btn-danger', !!opts.danger);
      els.modalOk.classList.toggle('btn-primary', !opts.danger);
      els.modal.classList.remove('is-closing');
      els.modal.classList.add('is-open');
      els.modal.setAttribute('aria-hidden', 'false');
      document.body.classList.add('modal-open');
      setTimeout(() => {
        if (modalResolve) els.modalCancel.focus();
      }, 80);
    });
  }

  function closeDialog(result) {
    if (!modalResolve) return;
    const resolve = modalResolve;
    modalResolve = null;

    els.modal.classList.remove('is-open');
    els.modal.classList.add('is-closing');

    let finished = false;
    let timer = 0;
    const box = els.modal.querySelector('.modal-box');

    const finish = () => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      if (box) box.removeEventListener('transitionend', onEnd);
      els.modal.classList.remove('is-closing');
      els.modal.setAttribute('aria-hidden', 'true');
      document.body.classList.remove('modal-open');
      if (modalTrigger && modalTrigger.focus) modalTrigger.focus();
      resolve(!!result);
    };
    const onEnd = (e) => {
      if (e.target === box && e.propertyName === 'opacity') finish();
    };

    if (box) box.addEventListener('transitionend', onEnd);
    // 减少动态效果时没有过渡，靠定时器兜底
    timer = setTimeout(finish, 300);
  }

  els.modalOk.addEventListener('click', () => closeDialog(true));
  els.modalCancel.addEventListener('click', () => closeDialog(false));
  els.modal.addEventListener('click', (e) => {
    if (e.target.closest && e.target.closest('[data-act="cancel"]')) closeDialog(false);
  });

  document.addEventListener('keydown', (e) => {
    if (!modalResolve) return;
    if (e.key === 'Escape') {
      e.preventDefault();
      closeDialog(false);
      return;
    }
    if (e.key !== 'Tab') return;
    const focusables = [els.modalCancel, els.modalOk];
    const i = focusables.indexOf(document.activeElement);
    const next = e.shiftKey
      ? (i <= 0 ? focusables.length - 1 : i - 1)
      : (i === -1 || i === focusables.length - 1 ? 0 : i + 1);
    e.preventDefault();
    focusables[next].focus();
  });

  /* ---------------- 渲染 ---------------- */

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

  function declTag(state) {
    const cls = state === 'declared' ? 'tag-ok' : 'tag-bad';
    return '<span class="tag ' + cls + '">' + esc(DECL_TEXT[state] || state) + '</span>';
  }

  function runtimeTag(ok) {
    if (ok === true) return '<span class="tag tag-ok">运行正常</span>';
    if (ok === false) return '<span class="tag tag-bad">加载失败</span>';
    return '<span class="tag">未运行</span>';
  }

  function renderMods(mods) {
    els.modsHint.textContent = mods.length
      ? '共 ' + mods.length + ' 个 mod。启用状态写入 mods.json，下次启动游戏生效。'
      : 'mods 目录是空的。';

    if (!mods.length) {
      els.modList.innerHTML = '<li class="mod"><div class="mod-main"><span class="mod-meta">还没有任何 mod，先导入一个。</span></div></li>';
      return;
    }

    els.modList.innerHTML = mods.map((m) => {
      const detailCls = m.decl_state === 'declared' ? '' : (m.decl_state === 'undeclared' ? 'is-warn' : 'is-bad');
      const dep = m.requires ? esc(m.requires) : '无';
      return [
        '<li class="mod" data-id="' + esc(m.id) + '">',
        '  <div class="mod-main">',
        '    <div class="mod-title">',
        '      <span class="mod-name">' + esc(m.name) + '</span>',
        declTag(m.decl_state),
        runtimeTag(m.runtime_ok),
        '    </div>',
        '    <div class="mod-meta">' + esc(m.id) + ' · v' + esc(m.version) + ' · API v' + esc(m.api_version) + ' · 依赖：' + dep + '</div>',
        '    <div class="mod-detail ' + detailCls + '">' + esc(m.decl_detail) + '</div>',
        '  </div>',
        '  <div class="mod-actions">',
        '    <label class="switch">',
        '      <input type="checkbox" role="switch" data-act="toggle" aria-label="启用 ' + esc(m.name) + '"' + (m.enabled ? ' checked' : '') + '>',
        '      <span class="track"></span>',
        '      <span class="sw-label">' + (m.enabled ? '已启用' : '已停用') + '</span>',
        '    </label>',
        '    <button type="button" class="btn btn-danger" data-act="delete">删除</button>',
        '  </div>',
        '</li>',
      ].join('');
    }).join('');
  }

  function renderShells(d) {
    const mods = d.mods || [];
    const checks = [
      { ok: !!d.framework.installed, label: '框架启用' },
      { ok: mods.length > 0 && mods.every((m) => m.decl_state === 'declared'), label: 'mod 已声明' },
      { ok: mods.length > 0 && mods.every((m) => m.runtime_ok === true), label: '运行正常' },
      { ok: !!(d.log && d.log.exists), label: '日志可读' },
    ];
    const passed = checks.filter((c) => c.ok).length;
    els.shells.innerHTML = checks.map((c) =>
      '<i class="shell' + (c.ok ? ' is-loaded' : '') + '" title="' + c.label + (c.ok ? '：通过' : '：未通过') + '"></i>'
    ).join('');
    els.shells.setAttribute('aria-label', '状态检查 ' + passed + ' / 4 通过');
  }

  function renderFramework(fw) {
    const pill = els.framePill;
    els.coreVer.textContent = fw.core_version;
    els.port.textContent = location.port || '?';

    if (fw.installed) {
      pill.textContent = '框架已启用';
      pill.className = 'pill pill-ok';
      els.frameHint.textContent = 'override.cfg 里只有 ModCore 一行，指向 ' + fw.cfg_path;
    } else if (fw.cfg_exists) {
      pill.textContent = '未启用';
      pill.className = 'pill pill-warn';
      els.frameHint.textContent = 'override.cfg 存在，但没有 ModCore 行。点「安装 / 修复」补上。';
    } else {
      pill.textContent = '未安装';
      pill.className = 'pill pill-bad';
      els.frameHint.textContent = '没有 override.cfg。点「安装 / 修复」创建。';
    }
  }

  function renderSession(session) {
    if (!session) {
      els.sessionHint.textContent = '还没有运行过游戏，这一项为空。';
      els.sessionBody.innerHTML = '<p class="session-note">进一次游戏后会自动写入 last_session.json。</p>';
      return;
    }

    els.sessionHint.textContent = '记录时间 ' + (session.time || '?') + ' · 引擎 ' + (session.engine || '?');

    const feats = session.features || {};
    const grid = Object.keys(FEATURE_TEXT).map((key) => {
      const on = !!feats[key];
      return '<div class="feat ' + (on ? 'on' : 'off') + '">' +
        '<span class="feat-k">' + FEATURE_TEXT[key] + '</span>' +
        '<span class="feat-v"><i class="cap-dot"></i>' + (on ? '可用' : '不可用') + '</span>' +
        '</div>';
    }).join('');

    const mods = Array.isArray(session.mods) ? session.mods : [];
    const modLines = mods.length
      ? mods.map((m) => '<p class="session-note ' + (m.ok ? '' : 'bad') + '">' + (m.ok ? '正常加载' : '加载失败') + ' · ' + esc(m.id) + ' v' + esc(m.version) + (m.ok ? '' : ' · ' + esc(m.reason)) + '</p>').join('')
      : '<p class="session-note">这一局没有加载任何 mod。</p>';

    const conflictsRaw = String(session.hotkey_conflicts == null ? '' : session.hotkey_conflicts).trim();
    const conflictsKey = conflictsRaw.replace(/\s+/g, '');
    const showConflicts = conflictsKey !== '' && conflictsKey !== '{}' && conflictsKey !== '[]' && conflictsKey !== '0';
    const conflictLine = showConflicts
      ? '<p class="session-note bad">热键冲突：' + esc(conflictsRaw) + '</p>'
      : '';

    els.sessionBody.innerHTML = [
      '<div class="session-grid">' + grid + '</div>',
      '<div><p class="session-note">框架 v' + esc(session.core_version) + ' · API v' + esc(session.api_version) + '</p>' + modLines + conflictLine + '</div>',
    ].join('');
  }

  let retryTimer = 0;

  async function loadState() {
    try {
      const r = await api('/state');
      if (!r.ok) throw new Error(r.error || '读取失败');
      const d = r.data;
      renderShells(d);
      renderFramework(d.framework);
      renderMods(d.mods || []);
      renderSession(d.session);
      els.logHint.textContent = d.log.exists
        ? 'modcore.log · ' + Math.round(d.log.size / 1024) + ' KB'
        : 'modcore.log 还不存在，先进一次游戏。';
    } catch (err) {
      clearTimeout(retryTimer);
      if (!/token/.test(err.message)) {
        els.framePill.textContent = '服务未响应 · 点此重试';
        els.framePill.className = 'pill pill-bad';
        retryTimer = setTimeout(loadState, 5000);
      }
      toast(err.message, true);
    }
  }

  async function loadLog() {
    const btn = el('btnLog');
    btn.disabled = true;
    const label = btn.textContent;
    btn.textContent = '读取中…';
    try {
      const params = new URLSearchParams();
      params.set('lines', els.logLines.value);
      const q = els.logFilter.value.trim();
      if (q) params.set('q', q);
      const r = await api('/log?' + params.toString());
      if (!r.ok) throw new Error(r.error || '读取失败');
      const lines = r.data.lines || [];
      els.logView.textContent = lines.length ? lines.join('\n') : '没有匹配的日志行。';
      els.logView.scrollTop = els.logView.scrollHeight;
      els.logHint.textContent = `最近 ${lines.length} 行 · ${new Date().toLocaleTimeString()}`;
    } catch (err) {
      toast(err.message, true);
    } finally {
      btn.disabled = false;
      btn.textContent = label;
    }
  }

  /* ---------------- 操作 ---------------- */

  async function action(btn, path, body, okText) {
    setBusy(btn, true);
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
      setBusy(btn, false);
    }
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

  async function importFile(file) {
    if (!file) return;
    if (!/\.zip$/i.test(file.name)) {
      toast('只支持 .zip 压缩包', true);
      return;
    }
    let data;
    try {
      data = await toBase64(file);
    } catch (err) {
      toast(err.message, true);
      return;
    }
    const payload = { filename: file.name, data };
    setBusy(el('dropzone'), true);
    try {
      let r = await api('/import', { method: 'POST', body: payload });
      if (!r.ok && r.code === 'exists') {
        if (confirm(r.error)) {
          payload.overwrite = true;
          r = await api('/import', { method: 'POST', body: payload });
        } else {
          return;
        }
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
      setBusy(el('dropzone'), false);
    }
  }

  /* ---------------- 事件绑定 ---------------- */

  applyTheme(currentTheme(), false);
  els.themeBtn.addEventListener('click', () => {
    applyTheme(currentTheme() === 'light' ? 'dark' : 'light', true);
  });

  el('btnInstall').addEventListener('click', (e) => action(e.currentTarget, '/framework/install', {}, '框架已安装'));
  el('btnUninstall').addEventListener('click', (e) => {
    if (!confirm('把 ModCore 从 override.cfg 移除？（mods 文件夹会保留）')) return;
    action(e.currentTarget, '/framework/uninstall', {}, '已卸载框架');
  });
  el('btnLaunch').addEventListener('click', (e) => action(e.currentTarget, '/game/launch', {}, '已启动游戏'));
  el('btnOpenGame').addEventListener('click', (e) => action(e.currentTarget, '/open', { target: 'game' }));
  el('btnOpenMods').addEventListener('click', (e) => action(e.currentTarget, '/open', { target: 'mods' }));
  el('btnRefresh').addEventListener('click', loadState);
  els.framePill.addEventListener('click', loadState);
  el('btnLog').addEventListener('click', loadLog);
  els.logFilter.addEventListener('keydown', (e) => { if (e.key === 'Enter') loadLog(); });

  els.modList.addEventListener('change', async (e) => {
    const input = e.target.closest('input[data-act="toggle"]');
    if (!input) return;
    const row = input.closest('.mod');
    const id = row.dataset.id;
    const label = row.querySelector('.sw-label');
    try {
      const r = await api('/toggle', { method: 'POST', body: { id, enabled: input.checked } });
      if (!r.ok) throw new Error(r.error || '写入失败');
      label.textContent = input.checked ? '已启用' : '已停用';
    } catch (err) {
      input.checked = !input.checked;
      label.textContent = input.checked ? '已启用' : '已停用';
      toast(err.message, true);
    }
  });

  els.modList.addEventListener('click', async (e) => {
    const btn = e.target.closest('button[data-act="delete"]');
    if (!btn) return;
    const row = btn.closest('.mod');
    const id = row.dataset.id;
    const name = row.querySelector('.mod-name').textContent;
    const enabled = row.querySelector('.sw-label').textContent === '已启用';
    const ok = await confirmDialog({
      title: '删除 mod「' + name + '」？',
      body: '整个 mod 文件夹会被删掉，删掉后找不回来。' + (enabled ? '它现在是启用状态，删掉后下次启动游戏就不会再加载。' : ''),
      okText: '删除',
      danger: true,
    });
    if (!ok) return;
    setBusy(btn, true);
    try {
      const r = await api('/delete', { method: 'POST', body: { id, confirm: true } });
      if (!r.ok) throw new Error(r.error || '删除失败');
      toast('已删除 ' + id);
      await loadState();
    } catch (err) {
      toast(err.message, true);
    } finally {
      setBusy(btn, false);
    }
  });

  const dz = els.dropzone;
  dz.addEventListener('click', () => els.fileInput.click());
  dz.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault();
      els.fileInput.click();
    }
  });
  els.fileInput.addEventListener('change', () => {
    const file = els.fileInput.files && els.fileInput.files[0];
    els.fileInput.value = '';
    importFile(file);
  });
  ['dragenter', 'dragover'].forEach((type) => dz.addEventListener(type, (e) => {
    e.preventDefault();
    dz.classList.add('is-over');
  }));
  ['dragleave', 'drop'].forEach((type) => dz.addEventListener(type, (e) => {
    e.preventDefault();
    dz.classList.remove('is-over');
  }));
  dz.addEventListener('drop', (e) => {
    const file = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
    importFile(file);
  });

  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) loadState();
  });

  loadState();
})();
