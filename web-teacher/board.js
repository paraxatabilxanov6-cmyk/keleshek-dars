// Elektron doska: o'qituvchi barmoq yoki ruchka bilan yozadi,
// doska LiveKit orqali o'quvchilarga video sifatida uzatiladi.
(function () {
  const W = 1600, H = 900;           // doska o'lchami (16:9)
  const COLORS = ['#111111', '#1E4FD8', '#D62828', '#1F9D55'];
  const SIZES = [4, 8, 16];

  const main = document.createElement('canvas');   // uzatiladigan canvas
  main.width = W; main.height = H;
  const ink = document.createElement('canvas');    // faqat yozuvlar
  ink.width = W; ink.height = H;
  const bgc = document.createElement('canvas');    // fon (oq / katak / chiziq)
  bgc.width = W; bgc.height = H;
  const mctx = main.getContext('2d');
  const ictx = ink.getContext('2d');
  const bctx = bgc.getContext('2d');

  const pages = [newPage()];
  let pageIdx = 0;
  let color = COLORS[0], size = SIZES[1], eraser = false;
  let current = null;       // chizilayotgan chiziq
  let track = null;         // LiveKit video track
  let keepAlive = null;

  function newPage(bg) { return { bg: bg || 'grid', strokes: [] }; }
  const page = () => pages[pageIdx];

  // ---------- chizish ----------
  function drawBackground(kind) {
    bctx.fillStyle = '#ffffff';
    bctx.fillRect(0, 0, W, H);
    if (kind === 'plain') return;
    bctx.strokeStyle = kind === 'grid' ? '#d3dcee' : '#c3cfe6';
    bctx.lineWidth = 2;
    bctx.beginPath();
    const step = 50;
    if (kind === 'grid') {
      for (let x = step; x < W; x += step) { bctx.moveTo(x, 0); bctx.lineTo(x, H); }
    }
    for (let y = step; y < H; y += step) { bctx.moveTo(0, y); bctx.lineTo(W, y); }
    bctx.stroke();
  }

  function strokeSegment(s, a, b, c) {
    // a -> b -> c orqali silliq chiziq (o'rta nuqtalar bilan)
    ictx.globalCompositeOperation = s.erase ? 'destination-out' : 'source-over';
    ictx.strokeStyle = s.color;
    ictx.lineCap = 'round'; ictx.lineJoin = 'round';
    const w = s.size * (s.erase ? 4 : 1) * (0.6 + 0.8 * (b[2] ?? 0.5));
    ictx.lineWidth = w;
    ictx.beginPath();
    const m1 = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
    const m2 = [(b[0] + c[0]) / 2, (b[1] + c[1]) / 2];
    ictx.moveTo(m1[0], m1[1]);
    ictx.quadraticCurveTo(b[0], b[1], m2[0], m2[1]);
    ictx.stroke();
  }

  function drawStroke(s) {
    const p = s.points;
    if (p.length === 1) {
      ictx.globalCompositeOperation = s.erase ? 'destination-out' : 'source-over';
      ictx.fillStyle = s.color;
      ictx.beginPath();
      ictx.arc(p[0][0], p[0][1], s.size * (s.erase ? 2 : 0.5), 0, Math.PI * 2);
      ictx.fill();
      return;
    }
    for (let i = 0; i < p.length - 1; i++) {
      const a = p[Math.max(0, i - 1)], b = p[i], c = p[i + 1];
      strokeSegment(s, a, b, c);
    }
  }

  function compose() {
    mctx.globalCompositeOperation = 'source-over';
    mctx.drawImage(bgc, 0, 0);
    mctx.drawImage(ink, 0, 0);
  }

  function renderAll() {
    drawBackground(page().bg);
    ictx.globalCompositeOperation = 'source-over';
    ictx.clearRect(0, 0, W, H);
    page().strokes.forEach(drawStroke);
    compose();
    updatePageLabel();
  }

  // ---------- sensor / ruchka ----------
  function toBoard(e) {
    const r = main.getBoundingClientRect();
    const pressure = e.pointerType === 'pen' ? (e.pressure || 0.5) : 0.5;
    return [(e.clientX - r.left) * W / r.width, (e.clientY - r.top) * H / r.height, pressure];
  }

  let penSeen = false;
  main.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'pen') penSeen = true;
    // Ruchka ishlatilsa, kaft tegishini e'tiborsiz qoldiramiz
    if (penSeen && e.pointerType === 'touch') return;
    e.preventDefault();
    main.setPointerCapture(e.pointerId);
    current = { color, size, erase: eraser, points: [toBoard(e)], id: e.pointerId };
    drawStroke(current); compose();
  });
  main.addEventListener('pointermove', (e) => {
    if (!current || e.pointerId !== current.id) return;
    e.preventDefault();
    const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : [e];
    for (const ev of (evs.length ? evs : [e])) {
      const p = current.points;
      p.push(toBoard(ev));
      const n = p.length;
      strokeSegment(current, p[Math.max(0, n - 3)], p[n - 2], p[n - 1]);
    }
    compose();
  });
  const finish = (e) => {
    if (!current || e.pointerId !== current.id) return;
    page().strokes.push(current);
    current = null;
  };
  main.addEventListener('pointerup', finish);
  main.addEventListener('pointercancel', finish);

  // ---------- boshqaruv ----------
  function undo() { page().strokes.pop(); renderAll(); }
  function clearPage() { if (confirm('Sahifani tozalaysizmi?')) { page().strokes = []; renderAll(); } }
  function addPage() { pages.splice(pageIdx + 1, 0, newPage(page().bg)); pageIdx++; renderAll(); }
  function go(d) { const n = pageIdx + d; if (n >= 0 && n < pages.length) { pageIdx = n; renderAll(); } }
  function setBg(kind) { page().bg = kind; renderAll(); }

  function updatePageLabel() {
    const el = document.getElementById('bPage');
    if (el) el.textContent = (pageIdx + 1) + ' / ' + pages.length;
  }

  // ---------- LiveKit'ga uzatish ----------
  async function publish(room) {
    if (track || !room) return;
    if (!main.captureStream) { alert("Bu brauzer doskani uzata olmaydi. Safari yoki Chrome'ning yangi versiyasidan foydalaning."); return; }
    const stream = main.captureStream(15);
    const mst = stream.getVideoTracks()[0];
    const LK = window.LivekitClient;
    track = mst;
    await room.localParticipant.publishTrack(mst, {
      source: LK.Track.Source.ScreenShare,
      name: 'doska',
      simulcast: false,
      videoEncoding: { maxBitrate: 1_200_000, maxFramerate: 15 },
    });
    // Yangi kirgan o'quvchilar ham doskani darhol ko'rishi uchun kadrlarni yangilab turamiz
    keepAlive = setInterval(compose, 700);
  }

  async function unpublish(room) {
    clearInterval(keepAlive); keepAlive = null;
    if (track && room) { try { await room.localParticipant.unpublishTrack(track, true); } catch (e) {} }
    if (track) { try { track.stop(); } catch (e) {} }
    track = null;
  }

  // ---------- ko'rinish ----------
  function buildUI(container) {
    container.innerHTML = '';
    const bar = document.createElement('div');
    bar.className = 'bbar';
    const btn = (label, title, fn, cls) => {
      const b = document.createElement('button');
      b.textContent = label; b.title = title; b.className = 'bbtn ' + (cls || '');
      b.onclick = fn; bar.appendChild(b); return b;
    };
    const colorBtns = COLORS.map((c) => {
      const b = btn('', 'Rang', () => { color = c; eraser = false; sync(); }, 'bcolor');
      b.style.background = c; b.dataset.c = c; return b;
    });
    const sizeBtns = SIZES.map((s, i) => {
      const b = btn(['•', '●', '⬤'][i], 'Qalinlik', () => { size = s; sync(); }, 'bsize');
      b.dataset.s = s; return b;
    });
    const er = btn('🧽', "O'chirg'ich", () => { eraser = !eraser; sync(); });
    btn('↩️', 'Orqaga qaytarish', undo);
    btn('🗑', 'Tozalash', clearPage);
    const bgSel = document.createElement('select');
    bgSel.className = 'bbtn';
    [['grid', 'Katak'], ['lines', 'Chiziq'], ['plain', 'Oq']].forEach(([v, t]) => {
      const o = document.createElement('option'); o.value = v; o.textContent = t; bgSel.appendChild(o);
    });
    bgSel.onchange = () => setBg(bgSel.value);
    bar.appendChild(bgSel);
    btn('◀', 'Oldingi sahifa', () => { go(-1); bgSel.value = page().bg; });
    const lbl = document.createElement('span'); lbl.id = 'bPage'; lbl.className = 'bpage'; bar.appendChild(lbl);
    btn('▶', 'Keyingi sahifa', () => { go(1); bgSel.value = page().bg; });
    btn('➕', 'Yangi sahifa', addPage);

    function sync() {
      colorBtns.forEach((b) => b.classList.toggle('on', !eraser && b.dataset.c === color));
      sizeBtns.forEach((b) => b.classList.toggle('on', Number(b.dataset.s) === size));
      er.classList.toggle('on', eraser);
    }
    sync();
    bgSel.value = page().bg;

    const wrap = document.createElement('div');
    wrap.className = 'bwrap';
    main.className = 'bcanvas';
    wrap.appendChild(main);
    container.append(bar, wrap);
    renderAll();
    const fit = () => {
      const r = wrap.getBoundingClientRect();
      const pad = 16;
      const aw = Math.max(50, r.width - pad), ah = Math.max(50, r.height - pad);
      const w = Math.min(aw, ah * W / H);
      main.style.width = w + 'px';
      main.style.height = (w * H / W) + 'px';
    };
    window.addEventListener('resize', fit);
    window.addEventListener('orientationchange', () => setTimeout(fit, 300));
    fitBoard = fit;
    requestAnimationFrame(fit);
  }
  let fitBoard = () => {};

  window.KeleshekBoard = { buildUI, publish, unpublish, isLive: () => !!track, fit: () => fitBoard() };
})();
