window.KronosVisualizers = {
  render(ctx, p) {
    try {
      const { vStyle, kx, ky, vizR, amp, sens, vSize, vThick, nowMs, pal, getBandVal, strokeGlow, glowAmt, dt } = p;
    if (vStyle === "prism") {
      const segs = 180, pts = [];
      for (let i = 0; i < segs; i++) {
        const a = (i / segs) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 90) / 90) * 2 - 1);
        const bVal = Math.min(1.4, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
        const spike = Math.pow(bVal, 1.35) * (0.35 + 0.65 * Math.pow(0.5 + 0.5 * Math.sin(i * 0.42 + nowMs * 0.0055), 2)) * (0.6 + 0.4 * Math.cos(i * 0.95 - nowMs * 0.004));
        const _lerpHex = (c1, c2, t) => {
          const p = c => { const s = (c || "#38bdf8").replace("#", ""); const n = parseInt(s.length === 3 ? s.split("").map(x=>x+x).join("") : s, 16) || 0x38bdf8; return [(n >> 16) & 255, (n >> 8) & 255, n & 255]; };
          const [r1, g1, b1] = p(c1), [r2, g2, b2] = p(c2);
          return `rgb(${Math.round(r1 + (r2 - r1) * t)},${Math.round(g1 + (g2 - g1) * t)},${Math.round(b1 + (b2 - b1) * t)})`;
        };
        const _u = ((i / segs) * 3) % 3, _idx = Math.floor(_u), _frac = 0.5 - 0.5 * Math.cos((_u - _idx) * Math.PI);
        const r = vizR + (2 + spike * 68) * vSize, col = _lerpHex(pal[_idx % 3], pal[(_idx + 1) % 3], _frac);
        pts.push({ a, r, spike, col, x: kx + Math.cos(a) * r, y: ky + Math.sin(a) * r });
      }
      for (let i = 0; i < segs; i++) {
        const p1 = pts[i], p2 = pts[(i + 1) % segs];
        if (p1.spike > 0.08) {
          const rayLen = p1.spike * 125 * vSize, cA = Math.cos(p1.a), sA = Math.sin(p1.a);
          const xMid = kx + cA * (p1.r + rayLen * 0.45), yMid = ky + sA * (p1.r + rayLen * 0.45);
          const xEnd = kx + cA * (p1.r + rayLen), yEnd = ky + sA * (p1.r + rayLen);
          const baseAl = Math.min(0.30, p1.spike * 0.26 * (0.45 + glowAmt));
          ctx.save();  ctx.strokeStyle = p1.col; ctx.lineWidth = 3.2 * vThick;
          ctx.globalAlpha = baseAl; ctx.beginPath(); ctx.moveTo(p1.x, p1.y); ctx.lineTo(xMid, yMid); ctx.stroke();
          ctx.globalAlpha = baseAl * 0.35; ctx.beginPath(); ctx.moveTo(xMid, yMid); ctx.lineTo(xEnd, yEnd); ctx.stroke(); ctx.restore();
        }
        strokeGlow(() => { ctx.beginPath(); ctx.moveTo(p1.x, p1.y); ctx.lineTo(p2.x, p2.y); }, 2.1 * vThick, p1.col, p1.col, amp > 0.008 ? 0.96 : 0.45);
      }
    } else if (vStyle === "vortex" || vStyle === "supernova" || vStyle === "mandala") {
      const cnt = vStyle === "vortex" ? 36 : (vStyle === "supernova" ? 64 : 96);
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        const buildFancy = () => {
          ctx.beginPath();
          for (let i = cIdx; i < cnt; i += 3) {
            const baseA = (i / cnt) * Math.PI * 2 - Math.PI / 2 + (vStyle === "vortex" ? nowMs * 0.0012 : (vStyle === "mandala" ? Math.sin(nowMs * 0.0015) * 0.2 : 0));
            const bVal = getBandVal(i / cnt, 1.35);
            if (vStyle === "vortex") { const len = (6 + bVal * 38) * vSize, twist = 0.28 + bVal * 0.25; ctx.moveTo(kx + Math.cos(baseA) * vizR, ky + Math.sin(baseA) * vizR); ctx.quadraticCurveTo(kx + Math.cos(baseA + twist * 0.5) * (vizR + len * 0.55), ky + Math.sin(baseA + twist * 0.5) * (vizR + len * 0.55), kx + Math.cos(baseA + twist) * (vizR + len), ky + Math.sin(baseA + twist) * (vizR + len)); }
            else if (vStyle === "supernova") { const isLong = (i % 2 === 0), len = (isLong ? (8 + bVal * 52) : (3 + bVal * 18)) * vSize; ctx.moveTo(kx + Math.cos(baseA) * (vizR - (isLong ? 4 * vSize : 0)), ky + Math.sin(baseA) * (vizR - (isLong ? 4 * vSize : 0))); ctx.lineTo(kx + Math.cos(baseA) * (vizR + len), ky + Math.sin(baseA) * (vizR + len)); }
            else { const petal = Math.abs(Math.sin(baseA * 6)) * (4 + bVal * 36) * vSize, px = kx + Math.cos(baseA) * (vizR + petal), py = ky + Math.sin(baseA) * (vizR + petal); if (i === cIdx) ctx.moveTo(px, py); else ctx.lineTo(px, py); }
          }
          if (vStyle === "mandala") ctx.closePath();
        };
        strokeGlow(buildFancy, (vStyle === "vortex" ? 2.4 : 1.7) * vThick, pal[cIdx], pal[(cIdx + 1) % 3], amp > 0.008 ? 0.92 : 0.36);
      }
    } else if (vStyle === "nebula") {
      const rays = 180; if (!window._sparks) window._sparks = [];
      if (amp > 0.14 && window._sparks.length < 90) {
        for (let s = 0, cnt = Math.min(5, Math.ceil(amp * 5)); s < cnt; s++) {
          const ang = ((Math.random() < 0.5) ? -Math.PI / 2 : Math.PI / 2) + (Math.random() - 0.5) * 1.15, spd = (38 + Math.random() * 85 * (0.5 + amp)) * vSize;
          window._sparks.push({ x: kx + Math.cos(ang) * (vizR + 12 * vSize), y: ky + Math.sin(ang) * (vizR + 12 * vSize), vx: Math.cos(ang) * spd, vy: Math.sin(ang) * spd, life: 1.0, sz: (1.1 + Math.random() * 1.5) * vThick, cIdx: Math.random() < 0.65 ? 2 : 1 });
        }
      }
      ctx.lineCap = "round";
      for (let pass = 0; pass < 3; pass++) {
        const buildPass = () => { ctx.beginPath(); for (let i = 0; i < rays; i++) { const a = (i / rays) * Math.PI * 2 - Math.PI / 2, vert = Math.pow(Math.abs(Math.sin(a)), 1.55); if ((vert < 0.34 ? 0 : (vert < 0.72 ? 1 : 2)) !== pass) continue; const len = (3.0 + (0.22 + 0.78 * vert) * Math.min(1.35, window._bands[Math.min(11, Math.floor(vert * 12))] * sens) * 44.0 * (0.72 + 0.28 * Math.sin(i * 0.65 + nowMs * 0.009))) * vSize; const cA = Math.cos(a), sA = Math.sin(a); ctx.moveTo(kx + cA * (vizR - len * 0.18), ky + sA * (vizR - len * 0.18)); ctx.lineTo(kx + cA * (vizR + len), ky + sA * (vizR + len)); } };
        strokeGlow(buildPass, 1.4 * vThick, pal[pass], pal[Math.min(2, pass + 1)], amp > 0.008 ? Math.min(1.0, 0.52 + amp * 0.48) : 0.36);
      }
      for (let cPass = 1; cPass <= 2; cPass++) {
        for (let gLoop = 0; gLoop < (glowAmt > 0.01 ? 2 : 1); gLoop++) {
          const isGlow = (glowAmt > 0.01 && gLoop === 0); ctx.save(); if (isGlow)  ctx.fillStyle = pal[cPass]; ctx.beginPath();
          for (let s = window._sparks.length - 1; s >= 0; s--) { const sp = window._sparks[s]; if (cPass === 1 && gLoop === 0) { sp.x += sp.vx * dt; sp.y += sp.vy * dt; sp.vx *= 0.97; sp.vy *= 0.97; sp.life -= dt * 1.45; if (sp.life <= 0) { window._sparks.splice(s, 1); continue; } } if (sp.cIdx !== cPass) continue; const rSz = sp.sz * sp.life * (isGlow ? (1.8 + glowAmt * 2.2) : 1.0); ctx.globalAlpha = Math.max(0, sp.life * (isGlow ? 0.30 * glowAmt : 0.90)); ctx.moveTo(sp.x + rSz, sp.y); ctx.arc(sp.x, sp.y, rSz, 0, Math.PI * 2); }
          ctx.fill(); ctx.restore();
        }
      }
    }
    else if (vStyle === "aurora" || vStyle === "plasma" || vStyle === "ecg" || vStyle === "helix" || vStyle === "wave") {
      const pts = 144, layers = vStyle === "helix" ? 2 : 1;
      for (let ly = 0; ly < layers; ly++) {
        const buildWave = () => { ctx.beginPath(); for (let i = 0; i <= pts; i++) { const a = (i / pts) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % (pts / 2)) / (pts / 2)) * 2 - 1), bVal = Math.min(1.3, window._bands[Math.min(11, Math.floor(sym * 12))] * sens); let off = 0; if (vStyle === "aurora") off = (Math.sin(a * 4 + nowMs * 0.0032) * 0.55 + Math.cos(a * 7 - nowMs * 0.0045) * 0.45) * (3 + bVal * 28); else if (vStyle === "plasma") off = Math.sin(a * 5 + nowMs * 0.006) * Math.cos(a * 3 - nowMs * 0.004) * (2.5 + bVal * 30); else if (vStyle === "ecg") off = ((i % 4 === 0) ? 1 : (i % 4 === 2 ? -0.75 : 0)) * bVal * 32; else if (vStyle === "helix") off = Math.sin(a * 6 + nowMs * 0.005 + ly * Math.PI) * (4 + bVal * 24); else off = Math.sin(i * 0.5 + nowMs * 0.004) * bVal * 26; const rOff = vizR + off * vSize, px = kx + Math.cos(a) * rOff, py = ky + Math.sin(a) * rOff; if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py); } ctx.closePath(); };
        strokeGlow(buildWave, 2.2 * vThick, ly === 0 ? pal[2] : pal[1], pal[ly], amp > 0.008 ? 0.94 : 0.38);
      }
    } else if (vStyle === "shockwave") {
      if (!window._ripples) window._ripples = [];
      if (amp > 0.18 && (!window._lastRippleMs || (nowMs - window._lastRippleMs) > 160)) { window._lastRippleMs = nowMs; window._ripples.push({ r: vizR, life: 1.0, col: pal[window._ripples.length % 3], power: amp }); }
      for (let rIdx = window._ripples.length - 1; rIdx >= 0; rIdx--) { const rp = window._ripples[rIdx]; rp.r += dt * (55 + rp.power * 85) * vSize; rp.life -= dt * 1.35; if (rp.life <= 0) { window._ripples.splice(rIdx, 1); continue; } strokeGlow(() => { ctx.beginPath(); ctx.arc(kx, ky, rp.r, 0, Math.PI * 2); }, 1.8 * rp.life * vThick, rp.col, rp.col, rp.life * 0.88); }
    } else if (vStyle === "warp") {
      const rays = 84; ctx.lineCap = "round";
      for (let i = 0; i < rays; i++) {
        const a = (i / rays) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 42) / 42) * 2 - 1);
        const bVal = Math.min(1.4, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
        const pulse = 0.35 + 0.65 * Math.pow(0.5 + 0.5 * Math.sin(i * 0.73 + nowMs * 0.008), 2);
        const len = (4 + bVal * 56 * pulse) * vSize, col = pal[i % 3];
        const x1 = kx + Math.cos(a) * vizR, y1 = ky + Math.sin(a) * vizR;
        const x2 = kx + Math.cos(a) * (vizR + len), y2 = ky + Math.sin(a) * (vizR + len);
        strokeGlow(() => { ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); }, 1.6 * vThick, col, pal[(i + 1) % 3], amp > 0.008 ? 0.92 : 0.35);
        if (bVal > 0.15) { ctx.fillStyle = "#ffffff"; ctx.globalAlpha = Math.min(1, bVal * 0.9); ctx.beginPath(); ctx.arc(x2, y2, 1.6 * vThick, 0, Math.PI * 2); ctx.fill(); }
      }
    } else if (vStyle === "web") {
      const n = 48, pts = [];
      for (let i = 0; i < n; i++) {
        const a = (i / n) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 24) / 24) * 2 - 1);
        const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
        const rr = vizR + (4 + bVal * 38 * (0.65 + 0.35 * Math.sin(i * 1.1 + nowMs * 0.005))) * vSize;
        pts.push({ x: kx + Math.cos(a) * rr, y: ky + Math.sin(a) * rr, col: pal[i % 3], b: bVal });
      }
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i < n; i++) {
          const p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 3) % n];
          ctx.moveTo(p1.x, p1.y); ctx.lineTo(p2.x, p2.y);
          if (i % 2 === 0) { ctx.moveTo(p1.x, p1.y); ctx.lineTo(p3.x, p3.y); }
        }
      }, 1.3 * vThick, pal[0], pal[1], amp > 0.008 ? 0.88 : 0.36);
      pts.forEach((p, idx) => { if (idx % 2 === 0) { ctx.fillStyle = p.col; ctx.globalAlpha = 0.95; ctx.beginPath(); ctx.arc(p.x, p.y, (1.8 + p.b * 1.5) * vThick, 0, Math.PI * 2); ctx.fill(); } });
    } else if (vStyle === "flames") {
      const tongues = 54;
      for (let layer = 0; layer < 2; layer++) {
        const buildFlames = () => {
          ctx.beginPath();
          for (let i = 0; i <= tongues; i++) {
            const a = (i / tongues) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 27) / 27) * 2 - 1);
            const bVal = Math.min(1.4, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
            const flicker = Math.pow(Math.abs(Math.sin(i * 1.5 + nowMs * (layer === 0 ? 0.007 : -0.005))), 1.4);
            const hFlame = (4 + bVal * (layer === 0 ? 44 : 26) * flicker) * vSize;
            const rBase = vizR + (layer * 3 * vSize), rTip = vizR + hFlame;
            const aL = a - 0.045, aR = a + 0.045;
            if (i === 0) ctx.moveTo(kx + Math.cos(aL) * rBase, ky + Math.sin(aL) * rBase);
            ctx.quadraticCurveTo(kx + Math.cos(a) * (rBase + hFlame * 0.55), ky + Math.sin(a) * (rBase + hFlame * 0.55), kx + Math.cos(a) * rTip, ky + Math.sin(a) * rTip);
            ctx.quadraticCurveTo(kx + Math.cos(a) * (rBase + hFlame * 0.55), ky + Math.sin(a) * (rBase + hFlame * 0.55), kx + Math.cos(aR) * rBase, ky + Math.sin(aR) * rBase);
          }
          ctx.closePath();
        };
        strokeGlow(buildFlames, (layer === 0 ? 2.0 : 1.4) * vThick, pal[layer], pal[layer + 1], amp > 0.008 ? 0.92 : 0.36);
      }
    } else if (vStyle === "sawtooth") {
      const teeth = 64;
      for (let band = 0; band < 2; band++) {
        const buildSaw = () => {
          ctx.beginPath();
          for (let i = 0; i <= teeth; i++) {
            const a = (i / teeth) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 32) / 32) * 2 - 1);
            const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
            const spike = (i % 2 === 0) ? (3 + bVal * 36 * (band === 0 ? 1 : 0.6)) : -2;
            const rr = vizR + spike * vSize, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        };
        strokeGlow(buildSaw, (band === 0 ? 2.1 : 1.3) * vThick, pal[band], pal[2], amp > 0.008 ? 0.94 : 0.38);
      }
    } else if (vStyle === "comets") {
      const cCnt = 6, tailSegs = 22; ctx.lineCap = "round";
      for (let c = 0; c < cCnt; c++) {
        const dir = c % 2 === 0 ? 1 : -1;
        const headA = nowMs * 0.0024 * dir + (c / cCnt) * Math.PI * 2;
        const bVal = Math.min(1.4, window._bands[(c * 2) % 12] * sens);
        const rOrb = vizR + (4 + bVal * 26) * vSize, col = pal[c % 3];
        strokeGlow(() => {
          ctx.beginPath();
          for (let s = 0; s <= tailSegs; s++) {
            const f = s / tailSegs, ang = headA - dir * f * (0.65 + bVal * 0.55);
            const rr = rOrb - f * 8 * vSize;
            const px = kx + Math.cos(ang) * rr, py = ky + Math.sin(ang) * rr;
            if (s === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
        }, (2.8 + bVal * 2.2) * vThick, col, pal[(c + 1) % 3], 0.92);
        const hx = kx + Math.cos(headA) * rOrb, hy = ky + Math.sin(headA) * rOrb;
        ctx.fillStyle = "#ffffff"; ctx.globalAlpha = 0.96; ctx.beginPath(); ctx.arc(hx, hy, (2.6 + bVal * 2.0) * vThick, 0, Math.PI * 2); ctx.fill();
      }
    } else if (vStyle === "lotus") {
      for (let layer = 0; layer < 3; layer++) {
        const petals = 8 + layer * 4, spin = nowMs * (layer % 2 === 0 ? 0.0009 : -0.0012);
        const buildLotus = () => {
          ctx.beginPath();
          for (let i = 0; i <= 144; i++) {
            const a = (i / 144) * Math.PI * 2, bVal = Math.min(1.35, window._bands[(layer * 3 + (i % 4)) % 12] * sens);
            const lobe = Math.pow(Math.abs(Math.sin((a + spin) * (petals / 2))), 1.6);
            const rr = vizR + (3 + lobe * (16 + bVal * 34)) * vSize;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        };
        strokeGlow(buildLotus, (2.1 - layer * 0.3) * vThick, pal[layer], pal[(layer + 1) % 3], amp > 0.008 ? 0.90 : 0.36);
      }
    } else if (vStyle === "halo") {
      strokeGlow(() => { ctx.beginPath(); ctx.arc(kx, ky, vizR, 0, Math.PI * 2); }, (2.0 + amp * 16.0 * vSize) * vThick, pal[2], pal[0], amp > 0.008 ? Math.min(0.94, 0.32 + amp * 0.62) : 0.22);
    } else if (vStyle === "iris") {
      const blades = 20, twist = 0.38 + amp * 0.58; ctx.lineCap = "round";
      for (let i = 0; i < blades; i++) {
        const a = (i / blades) * Math.PI * 2 - Math.PI / 2 + nowMs * 0.00035;
        const bVal = getBandVal(i / blades, 1.4);
        const rIn = vizR + 2 * vSize, rOut = vizR + (8 + bVal * 46) * vSize;
        strokeGlow(() => { ctx.beginPath(); ctx.moveTo(kx + Math.cos(a) * rIn, ky + Math.sin(a) * rIn); ctx.quadraticCurveTo(kx + Math.cos(a + twist * 0.55) * ((rIn + rOut) * 0.52), ky + Math.sin(a + twist * 0.55) * ((rIn + rOut) * 0.52), kx + Math.cos(a + twist) * rOut, ky + Math.sin(a + twist) * rOut); }, 2.1 * vThick, pal[i % 3], pal[(i + 1) % 3], amp > 0.008 ? 0.92 : 0.38);
      }
    } else if (vStyle === "mercury") {
      for (let ly = 0; ly < 2; ly++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= 144; i++) {
            const a = (i / 144) * Math.PI * 2 - Math.PI / 2, sym = Math.abs(((i % 72) / 72) * 2 - 1);
            const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
            const rip = Math.sin(a * 6 + nowMs * (ly === 0 ? 0.0038 : -0.0031)) * (3 + amp * 6);
            const rr = vizR + (4 + bVal * (ly === 0 ? 38 : 24) + rip) * vSize;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, (ly === 0 ? 2.5 : 1.5) * vThick, pal[ly], pal[2], amp > 0.008 ? 0.94 : 0.38);
      }
    } else if (vStyle === "corona") {
      const arches = 28; ctx.lineCap = "round";
      for (let i = 0; i < arches; i++) {
        const bVal = getBandVal(i / arches, 1.4);
        if (bVal < 0.05) continue;
        const a1 = (i / arches) * Math.PI * 2 + nowMs * 0.00025, a2 = ((i + 1.35) / arches) * Math.PI * 2 + nowMs * 0.00025;
        const apexR = vizR + (6 + bVal * 52) * vSize;
        strokeGlow(() => { ctx.beginPath(); ctx.moveTo(kx + Math.cos(a1) * vizR, ky + Math.sin(a1) * vizR); ctx.quadraticCurveTo(kx + Math.cos((a1 + a2) * 0.5) * apexR, ky + Math.sin((a1 + a2) * 0.5) * apexR, kx + Math.cos(a2) * vizR, ky + Math.sin(a2) * vizR); }, (1.4 + bVal * 1.6) * vThick, bVal > 0.65 ? pal[2] : pal[i % 2], pal[(i + 1) % 3], 0.90);
      }
    } else if (vStyle === "escapement") {
      const teeth = 36, step = (Math.PI * 2) / teeth;
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i < teeth; i++) {
          const a = i * step + nowMs * 0.0005, sym = Math.abs(((i % 18) / 18) * 2 - 1);
          const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
          ctx.arc(kx, ky, vizR + 2 * vSize, a, a + step * 0.45);
          ctx.arc(kx, ky, vizR + (8 + bVal * 36) * vSize, a + step * 0.15, a + step * 0.75);
        }
      }, 1.8 * vThick, pal[0], pal[2], amp > 0.008 ? 0.92 : 0.36);
    } else if (vStyle === "lattice") {
      const n = 24, pts = [];
      for (let i = 0; i < n; i++) {
        const a = (i / n) * Math.PI * 2 - nowMs * 0.0003, sym = Math.abs(((i % 12) / 12) * 2 - 1);
        const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
        const rr = vizR + (6 + bVal * 42) * vSize;
        pts.push({ x: kx + Math.cos(a) * rr, y: ky + Math.sin(a) * rr, b: bVal, col: pal[i % 3] });
      }
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i < n; i++) {
          const p = pts[i], nx = pts[(i + 1) % n], sk = pts[(i + 2) % n];
          ctx.moveTo(p.x, p.y); ctx.lineTo(nx.x, nx.y);
          if (p.b > 0.35) { ctx.moveTo(p.x, p.y); ctx.lineTo(sk.x, sk.y); }
        }
      }, 1.3 * vThick, pal[0], pal[1], amp > 0.008 ? 0.88 : 0.35);
      pts.forEach(p => { ctx.fillStyle = p.b > 0.6 ? pal[2] : p.col; ctx.globalAlpha = 0.95; ctx.beginPath(); ctx.arc(p.x, p.y, (1.8 + p.b * 2.2) * vThick, 0, Math.PI * 2); ctx.fill(); });
    } else if (vStyle === "prismfan") {
      const segs = 32, gap = 0.024;
      for (let i = 0; i < segs; i++) {
        const bVal = getBandVal(i / segs, 1.35);
        const a0 = (i / segs) * Math.PI * 2 + gap, a1 = ((i + 1) / segs) * Math.PI * 2 - gap;
        const tiers = Math.max(1, Math.ceil(bVal * 4));
        for (let t = 0; t < tiers; t++) {
          strokeGlow(() => { ctx.beginPath(); ctx.arc(kx, ky, vizR + (t + 1) * 11 * vSize, a0, a1); }, 2.2 * vThick, t === 3 ? pal[2] : pal[t % 2], pal[2], amp > 0.008 ? 0.90 : 0.35);
        }
      }
    } else if (vStyle === "sonar") {
      const sweepA = (nowMs * 0.0022) % (Math.PI * 2);
      for (let rg = 1; rg <= 3; rg++) {
        const ph = (nowMs * 0.00075 + rg / 3) % 1;
        strokeGlow(() => { ctx.beginPath(); ctx.arc(kx, ky, vizR + ph * (34 + amp * 42) * vSize, 0, Math.PI * 2); }, 1.6 * vThick, rg === 1 ? pal[0] : pal[1], pal[1], (1 - ph) * 0.85);
      }
      strokeGlow(() => { ctx.beginPath(); ctx.moveTo(kx + Math.cos(sweepA) * vizR, ky + Math.sin(sweepA) * vizR); ctx.lineTo(kx + Math.cos(sweepA) * (vizR + (38 + amp * 42) * vSize), ky + Math.sin(sweepA) * (vizR + (38 + amp * 42) * vSize)); }, 2.4 * vThick, pal[2], pal[2], 0.92);
    } else if (vStyle === "torus") {
      for (let s = 0; s < 3; s++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= 120; i++) {
            const t = (i / 120) * Math.PI * 2, sym = Math.abs(((i % 60) / 60) * 2 - 1);
            const bVal = Math.min(1.35, window._bands[Math.min(11, Math.floor(sym * 12))] * sens);
            const rr = vizR + (8 + bVal * 26 + Math.sin(t * (3 + s) + nowMs * (0.0024 + s * 0.0008) + s * 2.1) * (5 + amp * 14)) * vSize;
            const px = kx + Math.cos(t) * rr, py = ky + Math.sin(t) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, 1.8 * vThick, pal[s], pal[(s + 1) % 3], amp > 0.008 ? 0.90 : 0.36);
      }
        } else if (vStyle === "halftone") {
      const cols = 72, rows = 9;
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.95 : 0.38; ctx.beginPath();
        for (let i = 0; i < cols; i++) {
          const a = (i / cols) * Math.PI * 2 - Math.PI / 2, bVal = getBandVal(i / cols, 1.45);
          const activeRows = Math.max(2, Math.min(rows, Math.ceil((0.18 + bVal * 0.82) * rows)));
          for (let rIdx = 0; rIdx < activeRows; rIdx++) {
            const tier = rIdx < 3 ? 0 : (rIdx < 6 ? 1 : 2);
            if (tier !== cIdx) continue;
            const rr = vizR + (3 + rIdx * 6.2) * vSize, dotR = (1.0 + (rIdx / rows) * 2.1) * vThick;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            ctx.moveTo(px + dotR, py); ctx.arc(px, py, dotR, 0, Math.PI * 2);
          }
        }
        ctx.fill();
      }
    } else if (vStyle === "scatter") {
      const segs = 72; ctx.lineCap = "butt";
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i < segs; i++) {
          const a = (i / segs) * Math.PI * 2 - Math.PI / 2, bVal = getBandVal(i / segs, 1.35);
          ctx.moveTo(kx + Math.cos(a) * (vizR + 6 * vSize), ky + Math.sin(a) * (vizR + 6 * vSize));
          ctx.lineTo(kx + Math.cos(a) * (vizR + (18 + bVal * 18) * vSize), ky + Math.sin(a) * (vizR + (18 + bVal * 18) * vSize));
        }
      }, 2.4 * vThick, pal[0], pal[1], amp > 0.008 ? 0.92 : 0.38);
      ctx.fillStyle = pal[1]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.28; ctx.beginPath();
      for (let i = 0; i < 120; i++) {
        const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * 0.0002, bVal = getBandVal(i / 120, 1.35);
        const drift = ((nowMs * 0.0005 + i * 0.17) % 1) * (14 + bVal * 26) * vSize;
        const rr = Math.max(12, vizR + 4 * vSize - drift), sz = 1.7 * vThick;
        ctx.rect(kx + Math.cos(a) * rr - sz * 0.5, ky + Math.sin(a) * rr - sz * 0.5, sz, sz);
      }
      ctx.fill();
    } else if (vStyle === "ribbonmesh") {
      const ribs = 140; ctx.lineCap = "round";
      for (let cIdx = 0; cIdx < 2; cIdx++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = cIdx; i < ribs; i += 2) {
            const a = (i / ribs) * Math.PI * 2, bVal = getBandVal(i / ribs, 1.35);
            const r1 = vizR + (4 + Math.sin(a * 7 + nowMs * 0.0032) * (6 + bVal * 18)) * vSize;
            const r2 = vizR + (22 + bVal * 24 + Math.cos(a * 5 - nowMs * 0.0026) * (8 + bVal * 26)) * vSize;
            ctx.moveTo(kx + Math.cos(a) * r1, ky + Math.sin(a) * r1); ctx.lineTo(kx + Math.cos(a) * r2, ky + Math.sin(a) * r2);
          }
        }, 1.2 * vThick, pal[cIdx], pal[cIdx + 1], amp > 0.008 ? 0.86 : 0.34);
      }
    } else if (vStyle === "dotwave") {
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i <= 144; i++) {
          const a = (i / 144) * Math.PI * 2, bVal = getBandVal(i / 144, 1.35);
          const rr = vizR + (Math.sin(a * 14 + nowMs * 0.005) * (2.5 + bVal * 6)) * vSize;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
        }
        ctx.closePath();
      }, 1.8 * vThick, pal[1], pal[0], amp > 0.008 ? 0.94 : 0.40);
      ctx.fillStyle = pal[0]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.32; ctx.beginPath();
      for (let i = 0; i < 96; i++) {
        const a = (i / 96) * Math.PI * 2, bVal = getBandVal(i / 96, 1.4), hMax = (8 + bVal * 38) * vSize;
        for (let l = 1; l <= 6; l++) {
          const rr = vizR + 6 * vSize + (l / 6) * hMax, dr = 1.25 * vThick, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
      }
      ctx.fill();
    } else if (vStyle === "photon") {
      const rays = 96; ctx.lineCap = "round";
      for (let cIdx = 0; cIdx < 2; cIdx++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = cIdx; i < rays; i += 2) {
            const a = (i / rays) * Math.PI * 2, bVal = getBandVal(i / rays, 1.4);
            const flare = Math.pow(bVal, 1.3) * (8 + 44 * Math.pow(0.5 + 0.5 * Math.sin(i * 0.55 + nowMs * 0.004), 2));
            ctx.moveTo(kx + Math.cos(a) * (vizR + 2 * vSize), ky + Math.sin(a) * (vizR + 2 * vSize));
            ctx.lineTo(kx + Math.cos(a) * (vizR + (4 + flare) * vSize), ky + Math.sin(a) * (vizR + (4 + flare) * vSize));
          }
        }, 1.8 * vThick, pal[cIdx], pal[2], amp > 0.008 ? 0.92 : 0.35);
      }
      ctx.fillStyle = "#ffffff"; ctx.globalAlpha = amp > 0.008 ? 0.95 : 0.45; ctx.beginPath();
      for (let i = 0; i < 96; i++) { const a = (i / 96) * Math.PI * 2, px = kx + Math.cos(a) * vizR, py = ky + Math.sin(a) * vizR, dr = 1.4 * vThick; ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2); }
      ctx.fill();
      ctx.fillStyle = pal[1]; ctx.globalAlpha = amp > 0.008 ? 0.65 : 0.22; ctx.beginPath();
      for (let i = 0; i < 90; i++) { const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * 0.00018, rr = vizR + (24 + ((i * 37) % 48) + amp * 16) * vSize, dr = 1.0 * vThick, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr; ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2); }
      ctx.fill();
    } else if (vStyle === "nebularing") {
      for (let band = 0; band < 3; band++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= 144; i++) {
            const a = (i / 144) * Math.PI * 2, bVal = getBandVal(i / 144, 1.35);
            const rr = vizR + (4 + band * 11 + bVal * 18 + Math.sin(a * (3 + band) + nowMs * 0.0018 * (band % 2 === 0 ? 1 : -1)) * (4 + bVal * 10)) * vSize;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, (5.5 - band * 1.2) * vThick, pal[band], pal[band], amp > 0.008 ? (0.48 - band * 0.08) : 0.20);
      }
      ctx.fillStyle = pal[2]; ctx.globalAlpha = 0.85; ctx.beginPath();
      for (let i = 0; i < 42; i++) { const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * 0.00025, rr = vizR + (6 + ((i * 29) % 38) + amp * 14) * vSize, dr = (0.9 + (i % 3) * 0.5) * vThick, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr; ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2); }
      ctx.fill();
    } else if (vStyle === "wavesphere") {
      for (let mesh = 0; mesh < 3; mesh++) {
        ctx.fillStyle = pal[mesh]; ctx.globalAlpha = amp > 0.008 ? 0.90 : 0.36; ctx.beginPath();
        for (let i = 0; i < 160; i++) {
          const a = (i / 160) * Math.PI * 2, bVal = getBandVal(i / 160, 1.35);
          const rr = vizR + (6 + mesh * 7 + bVal * 22 + Math.sin(a * (5 + mesh * 2) + nowMs * (0.0022 + mesh * 0.0007) + mesh * 2.0) * (6 + bVal * 18)) * vSize, dr = 1.45 * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
    } else if (vStyle === "milkyway") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.34; ctx.beginPath();
        for (let i = cIdx; i < 180; i += 3) {
          const a = (i / 180) * Math.PI * 2 + nowMs * 0.0003, galBand = Math.pow(Math.abs(Math.cos(a + 0.65)), 2.2), bVal = getBandVal(i / 180, 1.35);
          const rr = vizR + (14 + bVal * 16) * vSize + (((i * 43) % 100) / 100 - 0.5) * (10 + galBand * (28 + bVal * 34)) * vSize, dr = (0.9 + galBand * 1.4) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
        } else if (vStyle === "stardust") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.90 : 0.32; ctx.beginPath();
        for (let i = cIdx; i < 210; i += 3) {
          const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * (0.00025 + (i % 5) * 0.00008);
          const bVal = getBandVal(i / 210, 1.4);
          const rr = vizR + (4 + ((i * 31) % 44) * (0.4 + bVal * 0.85)) * vSize;
          const tw = 0.5 + 0.5 * Math.sin(nowMs * 0.006 + i * 1.7);
          const dr = (0.7 + tw * 1.5 + bVal * 0.9) * vThick, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
    } else if (vStyle === "embers") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.92 : 0.30; ctx.beginPath();
        for (let i = cIdx; i < 150; i += 3) {
          const life = (nowMs * (0.00045 + (i % 4) * 0.00012) + i * 0.13) % 1;
          const baseA = (i / 150) * Math.PI * 2;
          const bVal = getBandVal(i / 150, 1.4);
          const rr = vizR + (4 + life * (28 + bVal * 46)) * vSize;
          const driftX = Math.sin(life * 8 + i) * 6 * vSize, driftY = -life * (18 + amp * 28) * vSize;
          const dr = (1 - life * 0.65) * (1.2 + bVal * 1.8) * vThick;
          const px = kx + Math.cos(baseA) * rr + driftX, py = ky + Math.sin(baseA) * rr + driftY;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, Math.max(0.4, dr), 0, Math.PI * 2);
        }
        ctx.fill();
      }
    } else if (vStyle === "bokeh") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.34 : 0.14; ctx.beginPath();
        for (let i = cIdx; i < 48; i += 3) {
          const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * 0.00018, bVal = getBandVal(i / 48, 1.4);
          const rr = vizR + (8 + ((i * 47) % 42) + bVal * 26) * vSize, dr = (3.5 + (i % 4) * 2.2 + bVal * 3) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
        ctx.globalAlpha = amp > 0.008 ? 0.92 : 0.35; ctx.beginPath();
        for (let i = cIdx; i < 96; i += 3) {
          const a = (i / 96) * Math.PI * 2 - nowMs * 0.0003, bVal = getBandVal(i / 96, 1.4);
          const rr = vizR + (5 + bVal * 44 + ((i * 19) % 14)) * vSize, sz = (1.6 + bVal * 1.6) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.rect(px - sz * 0.5, py - sz * 0.5, sz, sz);
        }
        ctx.fill();
      }
    } else if (vStyle === "dustvortex") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.32; ctx.beginPath();
        for (let i = cIdx; i < 195; i += 3) {
          const arm = (i % 5) * ((Math.PI * 2) / 5);
          const t = ((i / 195) + nowMs * 0.00035) % 1;
          const bVal = getBandVal(t, 1.4);
          const a = arm + t * 2.4 + Math.sin(nowMs * 0.001 + i) * 0.08;
          const rr = vizR + (4 + t * (26 + bVal * 44)) * vSize, dr = (0.8 + (1 - t) * 1.6 + bVal * 0.8) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
        } else if (vStyle === "fireflies") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.94 : 0.36; ctx.beginPath();
        for (let i = cIdx; i < 84; i += 3) {
          const bVal = getBandVal(i / 84, 1.4);
          const a = (i / 84) * Math.PI * 2 + Math.sin(nowMs * 0.0012 + i * 0.9) * 0.25;
          const rr = vizR + (10 + bVal * 34 + Math.cos(nowMs * 0.0019 + i * 1.4) * 12) * vSize;
          const pulse = 0.4 + 0.6 * Math.pow(0.5 + 0.5 * Math.sin(nowMs * 0.005 + i * 2.1), 2);
          const dr = (1.2 + pulse * 2.2 * (0.7 + bVal * 0.6)) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
    } else if (vStyle === "sparkshower") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.92 : 0.28; ctx.beginPath();
        for (let i = cIdx; i < 165; i += 3) {
          const life = (nowMs * (0.0009 + (i % 5) * 0.0002) + i * 0.23) % 1;
          const baseA = (i / 165) * Math.PI * 2;
          const bVal = getBandVal(i / 165, 1.45);
          const tanA = baseA + life * 0.45;
          const rr = vizR + (3 + life * (16 + bVal * 52)) * vSize;
          const dr = (1 - life * 0.7) * (1.1 + bVal * 1.6) * vThick;
          const px = kx + Math.cos(tanA) * rr, py = ky + Math.sin(tanA) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, Math.max(0.4, dr), 0, Math.PI * 2);
        }
        ctx.fill();
      }
    } else if (vStyle === "crystal") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.90 : 0.34; ctx.beginPath();
        for (let i = cIdx; i < 108; i += 3) {
          const a = (i / 108) * Math.PI * 2 + nowMs * (cIdx % 2 === 0 ? 0.00025 : -0.00025);
          const bVal = getBandVal(i / 108, 1.4);
          const rr = vizR + (6 + bVal * 38 + (i % 3) * 7) * vSize;
          const rShard = (1.8 + bVal * 2.4) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + Math.cos(a) * rShard * 1.6, py + Math.sin(a) * rShard * 1.6);
          ctx.lineTo(px + Math.cos(a + 2.1) * rShard, py + Math.sin(a + 2.1) * rShard);
          ctx.lineTo(px + Math.cos(a - 2.1) * rShard, py + Math.sin(a - 2.1) * rShard);
          ctx.closePath();
        }
        ctx.fill();
      }
    } else if (vStyle === "auroradust") {
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.34; ctx.beginPath();
        for (let i = cIdx; i < 210; i += 3) {
          const a = (i / 210) * Math.PI * 2;
          const bVal = getBandVal(i / 210, 1.35);
          const ribbon = Math.sin(a * (4 + cIdx) + nowMs * (0.002 + cIdx * 0.0006)) * (8 + bVal * 18);
          const jitter = (((i * 37) % 100) / 100 - 0.5) * 8;
          const rr = vizR + (8 + cIdx * 8 + bVal * 20 + ribbon + jitter) * vSize;
          const dr = (0.9 + bVal * 1.1) * vThick, px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
                    } else if (vStyle === "cosmicdust") {
      // 1. Dense organic outer orbital dust cloud (540 particles, slow hypnotic drift, zero halo/ring)
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.92 : 0.34; ctx.beginPath();
        for (let i = cIdx; i < 540; i += 3) {
          const bandSpread = ((i * 37) % 100) / 100;
          const bVal = getBandVal(i / 540, 1.45);
          const a = ((i * 0.6180339) % 1) * Math.PI * 2 + nowMs * (0.00007 + (i % 6) * 0.000025);
          const rr = vizR + (4 + bandSpread * (44 + bVal * 52)) * vSize;
          const tw = 0.45 + 0.55 * Math.sin(nowMs * 0.0055 + i * 1.9);
          const dr = (0.6 + tw * 1.2 + (1 - bandSpread) * bVal * 0.85) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.moveTo(px + dr, py); ctx.arc(px, py, dr, 0, Math.PI * 2);
        }
        ctx.fill();
      }
      // 2. Deep inward-imploding dust stream (360 micro-grains collapsing all the way into center hub)
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.88 : 0.28; ctx.beginPath();
        for (let i = cIdx; i < 360; i += 3) {
          const bVal = getBandVal(i / 360, 1.45);
          const speed = 0.00038 + (i % 5) * 0.00008 + amp * 0.00045;
          const life = (nowMs * speed + i * 0.061) % 1;
          const pull = Math.pow(life, 1.15);
          const a = ((i * 0.381966) % 1) * Math.PI * 2 - nowMs * 0.00008 - pull * 0.32;
          const maxDepth = Math.max(24, vizR - 6) * Math.min(1, 0.55 + bVal * 0.55);
          const rr = Math.max(4, vizR - pull * maxDepth);
          const sz = (1.15 - pull * 0.85 + bVal * 0.3) * vThick;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          ctx.rect(px - sz * 0.5, py - sz * 0.5, Math.max(0.35, sz), Math.max(0.35, sz));
        }
        ctx.fill();
      }
    } else if (vStyle === "dnahelix") {
      const steps = 48; ctx.lineCap = "round";
      for (let s = 0; s < 2; s++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= steps; i++) {
            const f = i / steps, a = f * Math.PI * 2, bVal = getBandVal(f, 1.35);
            const wave = Math.sin(a * 6 + nowMs * 0.004 + s * Math.PI) * (6 + bVal * 22);
            const rr = vizR + (14 + wave) * vSize;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, 2.1 * vThick, pal[s], pal[2], amp > 0.008 ? 0.94 : 0.38);
      }
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i < steps; i++) {
          const f = i / steps, a = f * Math.PI * 2, bVal = getBandVal(f, 1.35);
          const w1 = Math.sin(a * 6 + nowMs * 0.004) * (6 + bVal * 22);
          const r1 = vizR + (14 + w1) * vSize, r2 = vizR + (14 - w1) * vSize;
          ctx.moveTo(kx + Math.cos(a) * r1, ky + Math.sin(a) * r1);
          ctx.lineTo(kx + Math.cos(a) * r2, ky + Math.sin(a) * r2);
        }
      }, 1.3 * vThick, pal[2], pal[0], amp > 0.008 ? 0.85 : 0.30);
    } else if (vStyle === "blackhole") {
      for (let ring = 0; ring < 3; ring++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= 144; i++) {
            const f = i / 144, a = f * Math.PI * 2, bVal = getBandVal(f, 1.4);
            const lens = Math.pow(Math.abs(Math.sin(a + nowMs * 0.0012)), 2.2) * (10 + bVal * 28);
            const rr = vizR + (4 + ring * 7 + lens + bVal * 16) * vSize;
            const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, (2.4 - ring * 0.5) * vThick, pal[ring], pal[(ring + 1) % 3], amp > 0.008 ? 0.90 : 0.36);
      }
      for (let j = 0; j < 2; j++) {
        const ja = (j === 0 ? -Math.PI / 2 : Math.PI / 2) + Math.sin(nowMs * 0.002) * 0.08;
        const jLen = (18 + amp * 58) * vSize;
        strokeGlow(() => {
          ctx.beginPath();
          ctx.moveTo(kx + Math.cos(ja) * vizR, ky + Math.sin(ja) * vizR);
          ctx.lineTo(kx + Math.cos(ja) * (vizR + jLen), ky + Math.sin(ja) * (vizR + jLen));
        }, 3.0 * vThick, "#ffffff", pal[2], amp > 0.01 ? 0.92 : 0.25);
      }
    } else if (vStyle === "seismic") {
      const segs = 180;
      strokeGlow(() => {
        ctx.beginPath();
        for (let i = 0; i <= segs; i++) {
          const f = i / segs, a = f * Math.PI * 2, bVal = getBandVal(f, 1.45);
          const jitter = Math.sin(i * 2.7 + nowMs * 0.025) * Math.cos(i * 1.3 - nowMs * 0.018);
          const rr = vizR + (12 + jitter * bVal * 38) * vSize;
          const px = kx + Math.cos(a) * rr, py = ky + Math.sin(a) * rr;
          if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
        }
        ctx.closePath();
      }, 1.7 * vThick, pal[0], pal[1], amp > 0.008 ? 0.94 : 0.38);
    } else if (vStyle === "cyberrain") {
      const cols = 64;
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = amp > 0.008 ? 0.92 : 0.32; ctx.beginPath();
        for (let i = cIdx; i < cols; i += 3) {
          const f = i / cols, a = f * Math.PI * 2, bVal = getBandVal(f, 1.4);
          const drop = ((nowMs * (0.0007 + (i % 5) * 0.00015) + i * 0.19) % 1);
          const span = (12 + bVal * 46) * vSize;
          for (let d = 0; d < 4; d++) {
            const frac = (drop + d * 0.22) % 1;
            const rr = vizR + (3 + frac * span), sz = (1.3 + (1 - frac) * 1.4) * vThick;
            ctx.rect(kx + Math.cos(a) * rr - sz * 0.5, ky + Math.sin(a) * rr - sz * 0.5, sz, sz * 1.8);
          }
        }
        ctx.fill();
      }
    } else if (vStyle === "lissajous") {
      for (let loop = 0; loop < 2; loop++) {
        strokeGlow(() => {
          ctx.beginPath();
          for (let i = 0; i <= 180; i++) {
            const t = (i / 180) * Math.PI * 2, bVal = getBandVal(i / 180, 1.35);
            const mod = Math.sin(t * 3 + nowMs * 0.003 + loop * 1.2) * Math.cos(t * 2 - nowMs * 0.002) * (8 + bVal * 32);
            const rr = vizR + (14 + mod) * vSize;
            const px = kx + Math.cos(t) * rr, py = ky + Math.sin(t) * rr;
            if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
          }
          ctx.closePath();
        }, (2.1 - loop * 0.6) * vThick, pal[loop], pal[2], amp > 0.008 ? 0.92 : 0.36);
      }
    } else {
      const bars = vStyle === "rays" ? 48 : 72; ctx.lineCap = "round";
      for (let cIdx = 0; cIdx < 3; cIdx++) {
        const buildBarBatch = () => { ctx.beginPath(); for (let i = cIdx; i < bars; i += 3) { const a = (i / bars) * Math.PI * 2 - Math.PI / 2, cA = Math.cos(a), sA = Math.sin(a), len = (2.5 + getBandVal(i / bars, 1.35) * 34.0) * vSize; if (vStyle === "mirror") { ctx.moveTo(kx + cA * (vizR - len * 0.55), ky + sA * (vizR - len * 0.55)); ctx.lineTo(kx + cA * (vizR + len * 0.75), ky + sA * (vizR + len * 0.75)); } else if (vStyle === "dots") { const dR = vizR + len, dotR = 2.2 * vThick; ctx.moveTo(kx + cA * dR + dotR, ky + sA * dR); ctx.arc(kx + cA * dR, ky + sA * dR, dotR, 0, Math.PI * 2); } else if (vStyle === "rays") { ctx.moveTo(kx + cA * vizR, ky + sA * vizR); ctx.lineTo(kx + cA * (vizR + len * 1.15), ky + sA * (vizR + len * 1.15)); } else { ctx.moveTo(kx + cA * vizR, ky + sA * vizR); ctx.lineTo(kx + cA * (vizR + len), ky + sA * (vizR + len)); } } };
        const al = amp > 0.008 ? Math.min(1.0, 0.52 + amp * 0.48) : 0.35;
        if (vStyle === "dots") { if (glowAmt > 0.01) { ctx.save();  ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = al * glowAmt * 0.36; buildBarBatch(); ctx.fill(); ctx.restore(); } ctx.fillStyle = pal[cIdx]; ctx.globalAlpha = al; buildBarBatch(); ctx.fill(); }
        else { strokeGlow(buildBarBatch, (vStyle === "rays" ? 1.5 : (amp > 0.015 ? 2.8 : 1.7)) * vThick, pal[cIdx], pal[cIdx], al); }
      }
    }
    } catch (err) {
      console.error("KronosVisualizers:", err);
    }
  }
};

