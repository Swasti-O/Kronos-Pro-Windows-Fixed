if (window.chrome && window.chrome.webview) {
  window.chrome.webview.addEventListener("message", e => {
    if (e.data && typeof e.data.cpu === "number") Object.assign(telem, e.data);
  });
}
if (window.chrome && window.chrome.webview) {
  window.chrome.webview.addEventListener("message", e => {
    if (e.data && typeof e.data.cpu === "number") Object.assign(telem, e.data);
  });
}
const DEFAULT_CFG = {
  showHourRing: true, use24h: false, dragLayoutMode: false, ringStyle: "kronos",
  ringDiameter: 0.30, sysDiameter: 0.38, ringGap: 30, sysRingGap: 13,
  arcSweepDeg: 234, sysArcSweepDeg: 234, focusAngleDeg: 135,
  ringOffsetX: 0, ringOffsetY: 0, sysOffsetX: 0, sysOffsetY: 0,
  hourOffsetX: -34, hourOffsetY: -45, hourSize: 1.0, dateSize: 1.0,
  hourColor: "#4ade80", minuteColor: "#ffffff", secondColor: "#38bdf8", dateColor: "#f8fafc",
  cpuColor: "#ef4444", ramColor: "#f59e0b", batColor: "#22c55e", tempColor: "#ec4899", netColor: "#06b6d4", diskColor: "#a855f7"
};
let cfg = Object.assign({}, DEFAULT_CFG, JSON.parse(localStorage.getItem("kronos_win_cfg") || "{}"));
function saveCfg() { localStorage.setItem("kronos_win_cfg", JSON.stringify(cfg)); }

let telem = { cpu: 0.24, ram: 0.48, bat: 0.85, has_bat: true, temp: 52, net_bytes: 124000, disk_bytes: 512000 };
let mode = "clock", pomoEnd = 0, activeGauges = [];

async function pollTelemetry() {
  if (window.__TAURI__ && window.__TAURI__.core) {
    try { telem = await window.__TAURI__.core.invoke("get_telemetry"); } catch (e) {}
  } else {
    const t = Date.now() / 1000;
    telem.cpu = 0.22 + 0.12 * Math.sin(t * 0.7); telem.ram = 0.54; telem.bat = 0.88;
    telem.temp = 49 + 4 * Math.cos(t * 0.4); telem.net_bytes = Math.abs(Math.sin(t)) * 850000; telem.disk_bytes = Math.abs(Math.cos(t * 0.8)) * 1200000;
  }
}
setInterval(pollTelemetry, 1000); pollTelemetry();

const canvas = document.getElementById("dialCanvas"), ctx = canvas.getContext("2d");
const dateCol = document.getElementById("dateCol"), heroText = document.getElementById("heroText");
const monthText = document.getElementById("monthText"), dayText = document.getElementById("dayText"), ampmText = document.getElementById("ampmText");
const sysHandle = document.getElementById("sysHandle"), ringHandle = document.getElementById("ringHandle"), dateHandle = document.getElementById("dateHandle"), donePill = document.getElementById("donePill");

function pad2(n) { return n < 10 ? "0" + n : "" + n; }
function fmtBytes(b) { return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : (b >= 1024 ? Math.round(b / 1024) + " KB/s" : Math.round(b) + " B/s"); }

function render() {
  const dpr = window.devicePixelRatio || 1, W = window.innerWidth, H = window.innerHeight;
  if (canvas.width !== Math.round(W * dpr) || canvas.height !== Math.round(H * dpr)) { canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr); }
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, W, H);
  const S = Math.min(W, H), uScale = S / 560, baseCx = W * 0.54, baseCy = H * 0.50;
  const cx = baseCx + cfg.ringOffsetX * uScale, cy = baseCy + cfg.ringOffsetY * uScale;
  const scx = baseCx + cfg.sysOffsetX * uScale, scy = baseCy + cfg.sysOffsetY * uScale;
  const minR = S * cfg.ringDiameter, hrR = Math.max(46 * uScale, minR - cfg.ringGap * uScale), secR = minR + cfg.ringGap * uScale, sysR = S * cfg.sysDiameter;
  const focusA = (cfg.focusAngleDeg * Math.PI) / 180, halfArc = ((cfg.arcSweepDeg * 0.5) * Math.PI) / 180, sysHalfArc = ((cfg.sysArcSweepDeg * 0.5) * Math.PI) / 180;

  const now = new Date();
  let hrVal = now.getHours(), minVal = now.getMinutes(), secVal = now.getSeconds() + now.getMilliseconds() / 1000;
  if (mode === "pomodoro") { const rem = Math.max(0, (pomoEnd - Date.now()) / 1000); hrVal = Math.floor(rem / 3600); minVal = Math.floor((rem % 3600) / 60); secVal = rem % 60; }
  const hrSteps = cfg.use24h ? 24 : 12, hrDisp = cfg.use24h ? hrVal : ((hrVal % 12) || 12);
  const hrProg = ((hrVal % hrSteps) + minVal / 60) / hrSteps, minProg = (minVal + secVal / 60) / 60, secProg = secVal / 60;

  function drawClockTrack(radius, progress, col, steps, is12h) {
    const rot = -progress * Math.PI * 2, st = cfg.ringStyle;
    if (st === "vernier" || st === "arc") { ctx.save(); ctx.beginPath(); ctx.arc(cx, cy, radius, focusA - halfArc, focusA + halfArc); ctx.strokeStyle = col; ctx.globalAlpha = st === "arc" ? 0.6 : 0.25; ctx.lineWidth = (st === "arc" ? 2.4 : 1.2) * uScale; ctx.stroke(); ctx.restore(); }
    if (st === "arc") return;
    const majStep = steps === 12 ? 1 : (steps === 24 ? 2 : 5);
    ctx.save(); ctx.font = `700 ${Math.round(10 * uScale)}px "Segoe UI", sans-serif`; ctx.textAlign = "center"; ctx.textBaseline = "middle";
    for (let i = 0; i < steps; i++) {
      const a = focusA + (i / steps) * Math.PI * 2 + rot, diff = Math.atan2(Math.sin(a - focusA), Math.cos(a - focusA));
      if (Math.abs(diff) > halfArc * 0.96) continue;
      const fade = halfArc >= Math.PI * 0.98 ? 1 : 1 - Math.pow(Math.abs(diff) / (halfArc * 0.96), 2.2), maj = i % majStep === 0, val = (is12h && i === 0) ? 12 : i;
      ctx.globalAlpha = (maj ? 0.9 : 0.35) * fade;
      if (st === "dots") { ctx.beginPath(); ctx.arc(cx + Math.cos(a) * radius, cy + Math.sin(a) * radius, (maj ? 2.4 : 1.2) * uScale, 0, Math.PI * 2); ctx.fillStyle = col; ctx.fill(); }
      else if (st === "vernier" || st === "swiss") { const len = (maj ? (st === "swiss" ? 10 : 7) : 3.5) * uScale; ctx.beginPath(); ctx.moveTo(cx + Math.cos(a) * (radius - len * 0.5), cy + Math.sin(a) * (radius - len * 0.5)); ctx.lineTo(cx + Math.cos(a) * (radius + len * 0.5), cy + Math.sin(a) * (radius + len * 0.5)); ctx.strokeStyle = col; ctx.lineWidth = (maj && st === "swiss" ? 2.2 : 1.2) * uScale; ctx.stroke(); }
      else { if (maj) { ctx.fillStyle = col; ctx.fillText(pad2(val), cx + Math.cos(a) * radius, cy + Math.sin(a) * radius); } else { ctx.beginPath(); ctx.arc(cx + Math.cos(a) * radius, cy + Math.sin(a) * radius, 1.3 * uScale, 0, Math.PI * 2); ctx.fillStyle = col; ctx.fill(); } }
    }
    ctx.restore();
  }
  if (cfg.showHourRing) drawClockTrack(hrR, hrProg, cfg.hourColor, hrSteps, !cfg.use24h);
  drawClockTrack(minR, minProg, cfg.minuteColor, 60, false); drawClockTrack(secR, secProg, cfg.secondColor, 60, false);

  function drawCapsule(radius, text, col) {
    const px = cx + Math.cos(focusA) * radius, py = cy + Math.sin(focusA) * radius, cw = 34 * uScale, ch = 20 * uScale;
    ctx.save(); ctx.translate(px, py); ctx.rotate(focusA + Math.PI * 0.5); ctx.beginPath(); ctx.roundRect(-cw * 0.5, -ch * 0.5, cw, ch, ch * 0.5);
    ctx.fillStyle = "rgba(12,16,24,0.88)"; ctx.fill(); ctx.lineWidth = 1.5 * uScale; ctx.strokeStyle = col; ctx.stroke();
    ctx.fillStyle = "#ffffff"; ctx.font = `800 ${Math.round(11 * uScale)}px "Segoe UI", sans-serif`; ctx.textAlign = "center"; ctx.textBaseline = "middle"; ctx.fillText(text, 0, 0.5 * uScale); ctx.restore();
  }
  if (cfg.showHourRing) drawCapsule(hrR, pad2(hrDisp), cfg.hourColor);
  drawCapsule(minR, pad2(minVal), cfg.minuteColor); drawCapsule(secR, pad2(Math.floor(secVal)), cfg.secondColor);

  activeGauges = [];
  let rCur = sysR; const gStep = cfg.sysRingGap * uScale;
  const gauges = [
    { frac: telem.cpu, col: cfg.cpuColor, sym: "âš™", label: `CPU Â· ${Math.round(telem.cpu * 100)}%` },
    { frac: telem.ram, col: cfg.ramColor, sym: "â–¦", label: `RAM Â· ${Math.round(telem.ram * 100)}%` },
    ...(telem.has_bat ? [{ frac: telem.bat, col: cfg.batColor, sym: "âš¡", label: `BAT Â· ${Math.round(telem.bat * 100)}%` }] : []),
    { frac: Math.min(1, telem.temp / 100), col: cfg.tempColor, sym: "ðŸŒ¡", label: `TEMP Â· ${Math.round(telem.temp)}Â°C` },
    { frac: Math.min(1, telem.net_bytes / 10485760), col: cfg.netColor, sym: "â‡…", label: `NET Â· ${fmtBytes(telem.net_bytes)}` },
    { frac: Math.min(1, telem.disk_bytes / 52428800), col: cfg.diskColor, sym: "â›", label: `DISK Â· ${fmtBytes(telem.disk_bytes)}` }
  ];
  const startA = focusA - sysHalfArc * 0.85, spanA = sysHalfArc * 1.7;
  for (const g of gauges) {
    rCur += gStep; const tipA = startA + spanA * g.frac;
    activeGauges.push({ r: rCur, tipA, col: g.col, label: g.label, scx, scy });
    ctx.save(); ctx.lineCap = "round"; ctx.lineWidth = 3.2 * uScale;
    ctx.beginPath(); ctx.arc(scx, scy, rCur, startA, startA + spanA); ctx.strokeStyle = g.col; ctx.globalAlpha = 0.2; ctx.stroke();
    ctx.beginPath(); ctx.arc(scx, scy, rCur, startA, tipA); ctx.strokeStyle = g.col; ctx.globalAlpha = 0.92; ctx.stroke();
    const tx = scx + Math.cos(tipA) * rCur, ty = scy + Math.sin(tipA) * rCur, pr = 7.5 * uScale;
    ctx.beginPath(); ctx.arc(tx, ty, pr, 0, Math.PI * 2); ctx.fillStyle = "#0e131b"; ctx.globalAlpha = 0.96; ctx.fill(); ctx.lineWidth = 1.2 * uScale; ctx.strokeStyle = g.col; ctx.stroke();
    ctx.fillStyle = g.col; ctx.font = `700 ${Math.round(8.5 * uScale)}px "Segoe UI Symbol", sans-serif`; ctx.textAlign = "center"; ctx.textBaseline = "middle"; ctx.fillText(g.sym, tx, ty + 0.5 * uScale); ctx.restore();
  }

  dateCol.style.left = `${baseCx + cfg.hourOffsetX * uScale}px`; dateCol.style.top = `${baseCy + cfg.hourOffsetY * uScale}px`;
  heroText.textContent = cfg.showHourRing ? pad2(now.getDate()) : pad2(hrDisp); heroText.style.color = cfg.hourColor; heroText.style.fontSize = `${Math.round(86 * uScale * cfg.hourSize)}px`;
  const months = ["JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC"], days = ["SUNDAY","MONDAY","TUESDAY","WEDNESDAY","THURSDAY","FRIDAY","SATURDAY"];
  monthText.textContent = `${months[now.getMonth()]} ${now.getFullYear()}`; monthText.style.color = cfg.dateColor; monthText.style.fontSize = `${Math.round(12 * uScale * cfg.dateSize)}px`;
  dayText.textContent = days[now.getDay()]; dayText.style.color = cfg.dateColor; dayText.style.fontSize = `${Math.round(19 * uScale * cfg.dateSize)}px`;
  ampmText.style.display = cfg.use24h ? "none" : "block"; ampmText.textContent = now.getHours() >= 12 ? "P M" : "A M"; ampmText.style.color = cfg.dateColor; ampmText.style.fontSize = `${Math.round(10 * uScale * cfg.dateSize)}px`;

  const dragOn = Boolean(cfg.dragLayoutMode);
  sysHandle.classList.toggle("active", dragOn); ringHandle.classList.toggle("active", dragOn); dateHandle.classList.toggle("active", dragOn); donePill.classList.toggle("active", dragOn);
  if (dragOn) {
    const sr = sysR + gStep * gauges.length + 14 * uScale;
    sysHandle.style.width = `${sr * 2}px`; sysHandle.style.height = `${sr * 2}px`; sysHandle.style.left = `${scx - sr}px`; sysHandle.style.top = `${scy - sr}px`;
    const cr = secR + 14 * uScale;
    ringHandle.style.width = `${cr * 2}px`; ringHandle.style.height = `${cr * 2}px`; ringHandle.style.left = `${cx - cr}px`; ringHandle.style.top = `${cy - cr}px`;
    const rect = dateCol.getBoundingClientRect();
    dateHandle.style.left = `${rect.left - 8}px`; dateHandle.style.top = `${rect.top - 6}px`; dateHandle.style.width = `${rect.width + 16}px`; dateHandle.style.height = `${rect.height + 12}px`;
  }
  requestAnimationFrame(render);
}
requestAnimationFrame(render);

function bindHandle(el, onDrag, onScroll) {
  let dragging = false, sx = 0, sy = 0, ox = 0, oy = 0;
  el.addEventListener("mousedown", (e) => { dragging = true; sx = e.clientX; sy = e.clientY; const init = onDrag(0, 0, true); ox = init.x; oy = init.y; e.stopPropagation(); });
  window.addEventListener("mousemove", (e) => { if (!dragging) return; const uScale = Math.min(window.innerWidth, window.innerHeight) / 560; onDrag(ox + (e.clientX - sx) / uScale, oy + (e.clientY - sy) / uScale, false); saveCfg(); });
  window.addEventListener("mouseup", () => { dragging = false; });
  el.addEventListener("wheel", (e) => { e.preventDefault(); onScroll(e.deltaY < 0 ? 1 : -1, e.shiftKey, e.ctrlKey); saveCfg(); syncUI(); }, { passive: false });
}
bindHandle(sysHandle, (nx, ny, init) => init ? { x: cfg.sysOffsetX, y: cfg.sysOffsetY } : (cfg.sysOffsetX = Math.round(nx), cfg.sysOffsetY = Math.round(ny)),
  (dir, sh, ct) => { if (ct) cfg.sysArcSweepDeg = Math.max(30, Math.min(360, cfg.sysArcSweepDeg + dir * 4)); else if (sh) cfg.sysRingGap = Math.max(6, Math.min(36, cfg.sysRingGap + dir)); else cfg.sysDiameter = Number(Math.max(0.15, Math.min(0.52, cfg.sysDiameter + dir * 0.01)).toFixed(2)); });
bindHandle(ringHandle, (nx, ny, init) => init ? { x: cfg.ringOffsetX, y: cfg.ringOffsetY } : (cfg.ringOffsetX = Math.round(nx), cfg.ringOffsetY = Math.round(ny)),
  (dir, sh, ct) => { if (ct) cfg.arcSweepDeg = Math.max(30, Math.min(360, cfg.arcSweepDeg + dir * 4)); else if (sh) cfg.ringGap = Math.max(12, Math.min(70, cfg.ringGap + dir)); else cfg.ringDiameter = Number(Math.max(0.15, Math.min(0.48, cfg.ringDiameter + dir * 0.01)).toFixed(2)); });
bindHandle(dateHandle, (nx, ny, init) => init ? { x: cfg.hourOffsetX, y: cfg.hourOffsetY } : (cfg.hourOffsetX = Math.round(nx), cfg.hourOffsetY = Math.round(ny)),
  (dir, sh) => { if (sh) cfg.hourSize = Number(Math.max(0.40, Math.min(2.00, cfg.hourSize + dir * 0.05)).toFixed(2)); else cfg.dateSize = Number(Math.max(0.50, Math.min(2.00, cfg.dateSize + dir * 0.05)).toFixed(2)); });

const drawer = document.getElementById("settingsDrawer");
document.getElementById("btnDrag").onclick = () => { cfg.dragLayoutMode = !cfg.dragLayoutMode; saveCfg(); syncUI(); };
donePill.onclick = () => { cfg.dragLayoutMode = false; saveCfg(); syncUI(); };
document.getElementById("btnMode").onclick = () => { mode = mode === "clock" ? "pomodoro" : "clock"; if (mode === "pomodoro") pomoEnd = Date.now() + 25 * 60000; };
document.getElementById("btnCfg").onclick = () => drawer.classList.toggle("open");
document.getElementById("btnCloseCfg").onclick = () => drawer.classList.remove("open");
document.getElementById("btnResetLayout").onclick = () => { Object.assign(cfg, DEFAULT_CFG); saveCfg(); syncUI(); };

function syncUI() {
  document.getElementById("cHourRing").checked = cfg.showHourRing; document.getElementById("c24h").checked = cfg.use24h; document.getElementById("cDrag").checked = cfg.dragLayoutMode; document.getElementById("cRingStyle").value = cfg.ringStyle;
  document.getElementById("cRingDia").value = cfg.ringDiameter; document.getElementById("vRingDia").textContent = cfg.ringDiameter.toFixed(2);
  document.getElementById("cSysDia").value = cfg.sysDiameter; document.getElementById("vSysDia").textContent = cfg.sysDiameter.toFixed(2);
  document.getElementById("cRingGap").value = cfg.ringGap; document.getElementById("vRingGap").textContent = cfg.ringGap + "px";
  document.getElementById("cSysGap").value = cfg.sysRingGap; document.getElementById("vSysGap").textContent = cfg.sysRingGap + "px";
  document.getElementById("cRingArc").value = cfg.arcSweepDeg; document.getElementById("vRingArc").textContent = cfg.arcSweepDeg + "Â°";
  document.getElementById("cSysArc").value = cfg.sysArcSweepDeg; document.getElementById("vSysArc").textContent = cfg.sysArcSweepDeg + "Â°";
  document.getElementById("cFocusAng").value = cfg.focusAngleDeg; document.getElementById("vFocusAng").textContent = cfg.focusAngleDeg + "Â°";
  document.getElementById("cHourSize").value = cfg.hourSize; document.getElementById("vHourSize").textContent = cfg.hourSize.toFixed(2) + "x";
  document.getElementById("cDateSize").value = cfg.dateSize; document.getElementById("vDateSize").textContent = cfg.dateSize.toFixed(2) + "x";
}
[["cHourRing","showHourRing","checked"],["c24h","use24h","checked"],["cDrag","dragLayoutMode","checked"],["cRingStyle","ringStyle","value"],["cRingDia","ringDiameter","num"],["cSysDia","sysDiameter","num"],["cRingGap","ringGap","int"],["cSysGap","sysRingGap","int"],["cRingArc","arcSweepDeg","int"],["cSysArc","sysArcSweepDeg","int"],["cFocusAng","focusAngleDeg","int"],["cHourSize","hourSize","num"],["cDateSize","dateSize","num"]].forEach(([id, key, type]) => {
  document.getElementById(id).addEventListener("input", (e) => { cfg[key] = type === "checked" ? e.target.checked : (type === "num" ? parseFloat(e.target.value) : (type === "int" ? parseInt(e.target.value) : e.target.value)); saveCfg(); syncUI(); });
});
syncUI();
if (window.__TAURI__ && window.__TAURI__.event) {
  window.__TAURI__.event.listen("toggle-drag-mode", () => { cfg.dragLayoutMode = !cfg.dragLayoutMode; saveCfg(); syncUI(); });
  window.__TAURI__.event.listen("open-settings", () => { drawer.classList.add("open"); });
}


