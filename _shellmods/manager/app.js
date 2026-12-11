(() => {
  'use strict';

  const token = new URLSearchParams(location.search).get('t') || '';

  const el = (id) => document.getElementById(id);
  const els = {
    framePill: el('framePill'),
    frameHint: el('frameHint'),
    coreVer: el('coreVer'),
    port: el('port'),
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
    applyAmbient(theme);
    applyTextTone(theme);
  }

  /* ---------------- 动态背景（color4bg Ambient Light，MIT） ---------------- */

  // 出厂 speed 是 500（u_time = frame / speed），数值越大越慢。
  // 不用 update('speed', v)：它的映射是 (4900-400v)/9，最慢只到 544，几乎调不动。
  const AMBIENT_SPEED = 1500;

  const AMBIENT = {
    dark: {
      colors: ['#0a0c0f', '#2b1216', '#0d2f40', '#1f6d86', '#0a0c0f'],
      brightness: 0.32,
      darkness: 0.03,
    },
    light: {
      colors: ['#f2f5f8', '#f4e3de', '#dfeef7', '#f3ece0', '#ffffff', '#eaf0f6'],
      brightness: 0.26,
      darkness: 0.87,
    },
  };

  let ambientBg = null;

  function ambientAllowed() {
    if (!(window.Color4Bg && Color4Bg.AmbientLightBg)) return false;
    try {
      return !window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    } catch (e) {
      return true;
    }
  }

  function applyAmbient(theme) {
    const cfg = AMBIENT[theme] || AMBIENT.dark;
    if (!ambientBg) {
      if (!ambientAllowed()) return;
      try {
        ambientBg = new Color4Bg.AmbientLightBg({
          dom: 'ambientGl',
          colors: cfg.colors,
          seed: 20261211,
          loop: true,
        });
      } catch (e) {
        ambientBg = null;
        return;
      }
    }
    try {
      ambientBg.colors(cfg.colors);
      ambientBg.update('brightness', cfg.brightness);
      ambientBg.update('darkness', cfg.darkness);
      ambientBg.speed = AMBIENT_SPEED;
    } catch (e) { }

    if (!ambientBg._shellSampled) {
      ambientBg._shellSampled = true;
      const baseUpdate = ambientBg._update;
      ambientBg._update = (now) => {
        baseUpdate(now);
        // 每 30 帧（约 0.5s）量一次背景亮度，跟着调裸背景上的文字
        if (ambientBg.frame % 30 === 0) measureAndTone();
      };
    }
  }

  /* ---------------- 自适应文字（裸背景上的字随亮度变化） ---------------- */

  const TEXT_TONE = {
    dark: {
      fg: ['#e8ecf1', '#ffffff'],
      dim: ['#9aa4b0', '#eef1f5'],
      mute: ['#737d89', '#ccd3db'],
      halo: [0.08, 0.40],
    },
    light: {
      fg: ['#14171b', '#04060a'],
      dim: ['#4d5763', '#171c23'],
      mute: ['#68737f', '#2b323a'],
      halo: [0.04, 0.20],
    },
  };

  let textToneT = 0;

  function hexToRgb(hex) {
    const h = String(hex).replace('#', '');
    const full = h.length === 3 ? h.split('').map((c) => c + c).join('') : h;
    return [
      parseInt(full.slice(0, 2), 16),
      parseInt(full.slice(2, 4), 16),
      parseInt(full.slice(4, 6), 16),
    ];
  }

  function mixHex(a, b, t) {
    const ca = hexToRgb(a);
    const cb = hexToRgb(b);
    const out = ca.map((v, i) => Math.round(v + (cb[i] - v) * t));
    return '#' + out.map((v) => v.toString(16).padStart(2, '0')).join('');
  }

  function applyTextTone(theme) {
    const tone = TEXT_TONE[theme] || TEXT_TONE.dark;
    const root = document.documentElement;
    const t = Math.min(1, Math.max(0, textToneT));
    root.style.setProperty('--fg-live', mixHex(tone.fg[0], tone.fg[1], t));
    root.style.setProperty('--fg-dim-live', mixHex(tone.dim[0], tone.dim[1], t));
    root.style.setProperty('--fg-mute-live', mixHex(tone.mute[0], tone.mute[1], t));
    root.style.setProperty('--halo-alpha', (tone.halo[0] + (tone.halo[1] - tone.halo[0]) * t).toFixed(3));
  }

  // 直接从 WebGL 后备缓冲取两条窄带（页头、页脚裸字所在位置）的平均亮度。
  // 只在渲染后同一帧里读，缓冲还没被清；两条窄带每 0.5s 各读一次，开销可忽略。
  const lumaState = { baseline: null };

  function bandLuma(gl, frac) {
    const W = gl.drawingBufferWidth;
    const H = gl.drawingBufferHeight;
    if (!W || !H) return 0;
    const bandH = Math.max(2, Math.round(H * 0.006));
    const yTop = Math.min(H - bandH, Math.max(0, Math.round(frac * H)));
    const glY = H - yTop - bandH;
    const buf = new Uint8Array(W * bandH * 4);
    gl.readPixels(0, glY, W, bandH, gl.RGBA, gl.UNSIGNED_BYTE, buf);
    const stepX = Math.max(1, Math.floor(W / 96));
    let sum = 0;
    let n = 0;
    for (let y = 0; y < bandH; y += 2) {
      for (let x = 0; x < W; x += stepX) {
        const i = (y * W + x) * 4;
        sum += 0.2126 * buf[i] + 0.7152 * buf[i + 1] + 0.0722 * buf[i + 2];
        n++;
      }
    }
    return n ? sum / n / 255 : 0;
  }

  function measureAndTone() {
    if (!ambientBg || !ambientBg.gl) return;
    try {
      const gl = ambientBg.gl;
      if (gl.isContextLost && gl.isContextLost()) return;
      const luma = Math.max(bandLuma(gl, 0.10), bandLuma(gl, 0.97));
      // 用缓慢的基线（时间常数约 5 秒）当作“当前正常亮度”，
      // 光带扫过时相对基线偏离多少，就把字往高对比方向推多少。
      if (lumaState.baseline === null) {
        lumaState.baseline = luma;
      } else {
        lumaState.baseline = lumaState.baseline * 0.94 + luma * 0.06;
      }
      const theme = currentTheme();
      const dev = theme === 'light' ? lumaState.baseline - luma : luma - lumaState.baseline;
      textToneT = Math.min(1, Math.max(0, dev / 0.10));
      applyTextTone(theme);
    } catch (e) { }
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

  /* ---------------- 自绘鼠标指针 ---------------- */

  function initCursor() {
    if (!window.PointerEvent) return;
    let fine = true;
    try {
      fine = window.matchMedia('(pointer: fine)').matches;
    } catch (e) { fine = true; }
    if (!fine) return;

    const dot = document.createElement('div');
    dot.className = 'cursor-dot';
    dot.setAttribute('aria-hidden', 'true');
    document.body.appendChild(dot);

    const hotZone = 'button, a, input, select, textarea, label, [role="button"], .dropzone, .switch, .pill';
    let cx = 0;
    let cy = 0;
    let tx = 0;
    let ty = 0;
    let shown = false;
    let reduced = false;
    try {
      reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    } catch (e) { reduced = false; }
    const ease = reduced ? 1 : 0.18;

    function hide() {
      shown = false;
      dot.classList.remove('is-on');
      dot.classList.remove('is-hot');
    }

    function onMove(e) {
      tx = e.clientX;
      ty = e.clientY;
      if (!shown) {
        cx = tx;
        cy = ty;
        shown = true;
        dot.classList.add('is-on');
        // 圆点真正开始跟随之后，才隐藏系统指针；万一本脚本出问题，系统指针还在
        document.documentElement.classList.add('cursor-hidden');
      }
    }

    function tick() {
      cx += (tx - cx) * ease;
      cy += (ty - cy) * ease;
      dot.style.left = cx.toFixed(2) + 'px';
      dot.style.top = cy.toFixed(2) + 'px';
      requestAnimationFrame(tick);
    }

    window.addEventListener('pointermove', onMove, { passive: true });
    document.addEventListener('pointerleave', hide);
    window.addEventListener('blur', hide);
    document.addEventListener('visibilitychange', () => { if (document.hidden) hide(); });

    let hot = null;
    document.addEventListener('pointerover', (e) => {
      const zone = e.target.closest ? e.target.closest(hotZone) : null;
      if (zone) {
        hot = zone;
        dot.classList.add('is-hot');
      }
    });
    document.addEventListener('pointerout', (e) => {
      if (!hot) return;
      const next = e.relatedTarget && e.relatedTarget.closest ? e.relatedTarget.closest(hotZone) : null;
      if (!next) {
        hot = null;
        dot.classList.remove('is-hot');
      }
    });

    requestAnimationFrame(tick);
  }

  initCursor();

  loadState();
})();
