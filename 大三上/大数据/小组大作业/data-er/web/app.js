"use strict";
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const css = n => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
// 固定北京时间，不随电脑时区变
const hms = t => t ? new Date(+t + 288e5).toISOString().slice(11, 19) : "—";
const num = n => Math.round(n).toLocaleString("en-US");
const money = n => n >= 1e8 ? "£" + (n / 1e6).toFixed(0) + "M" : n >= 1e6 ? "£" + (n / 1e6).toFixed(2) + "M" : "£" + num(n);
const st = { snap: null, met: null, inc: null, seen: {}, gateMode: "", score: null, stamped: null };

// 后台停了或连接被占满时，请求会一直不返回，所以都设时限并说出来
async function api(p, body, quiet) {
  const long = ["ask", "chat", "llm", "baseline", "start", "stop"].includes(p);
  const o = { signal: AbortSignal.timeout(long ? 180000 : 15000) };
  let r, j;
  try {
    r = await fetch("/api/" + p, body === undefined ? o : { ...o, method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    j = await r.json().catch(() => ({}));
  } catch (e) {
    const m = e.name === "TimeoutError" ? "后台没有响应，操作没有生效" : "连不上后台，操作没有生效";
    if (!quiet) toast(m, true);
    throw new Error(m);
  }
  if (!r.ok) { if (!quiet) toast(j.error || "后台出错，检查 Docker 是否在运行", true); throw new Error(j.error); }
  return j;
}
function toast(t, bad) {
  const d = document.createElement("div");
  d.className = "toast" + (bad ? " bad" : ""); d.textContent = t; $("#toasts").append(d);
  setTimeout(() => d.remove(), bad ? 7000 : 3500);
}
function tabs(nav, root) {
  nav.addEventListener("click", e => { const b = e.target.closest("button"); if (b) pick(nav, root, b.dataset.t); });
}
function pick(nav, root, t) {
  nav.querySelectorAll("button").forEach(b => b.setAttribute("aria-selected", b.dataset.t === t));
  root.querySelectorAll(":scope > [data-v]").forEach(v => v.hidden = v.dataset.v !== t);
  nav.querySelector(`[data-t=${t}] i`)?.remove();
  fit(); if (t === "live") drawBoard();
  if (t === "audit") loadAudit();
  if (t === "exp") loadExp();
}
const mid = t => pick($("#midTabs"), $(".stage"), t), right = t => pick($("#rTabs"), $(".right .panel"), t);

/* ---------- 状态词 ---------- */
const PH = { idle: "未启动", starting: "启动中", warming: "学习正常水平", normal: "正常", stopped: "已停止", error: "启动失败" };
const IS = { open: "发现异常", diagnosing: "排查中", verifying: "影子验证中", awaiting: "等待批准", deploying: "执行中", rechecking: "线上复查中", resolved: "已恢复", rolled_back: "已回滚", rejected: "已驳回", closed: "判定不修", stuck: "需人工处理" };
const ACTIVE = ["open", "diagnosing", "verifying", "awaiting", "deploying", "rechecking", "stuck"];
const ROOT = { unit: "单位或倍数错误", rename: "字段改名", dup: "重复发送", tz: "时间偏移", format: "格式变化", null: "字段丢失", drop: "数据没有发来", poison: "脏值导致作业崩溃", surge: "真实业务波动", other: "其他" };

/* ---------- 流水线拓扑 ---------- */
const NI = { src: "M3 9h18l-2-5H5zM5 9v11h14V9M10 20v-6h4v6", kafka: "M4 6h16M4 12h16M4 18h16M8 4v4M14 10v4M10 16v4", flink: "M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5L18 18M18 6l-2.5 2.5M8.5 15.5L6 18M15 12a3 3 0 11-6 0 3 3 0 016 0", db: "M4 6c0-4 16-4 16 0s-16 4-16 0v12c0 4 16 4 16 0V6M4 12c0 4 16 4 16 0", out: "M4 20V10M10 20V4M16 20v-8M22 20H2", shadow: "M8 8h12v12H8zM4 16V4h12", check: "M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6zM8.5 12l2.5 2.5 4.5-5" };
function rail() {
  const s = st.snap, m = st.met, inc = st.inc, bad = inc && ACTIVE.includes(inc.status);
  const on = s && ["warming", "normal"].includes(s.phase);
  const T = css("--teal"), R = css("--seal"), G = css("--shadow"), off = css("--off"), O = css("--ok");
  const last = m && m.series && m.series.filter(x => x[1] !== null).at(-1), raw = m && m.series && m.series.filter(x => x[4] !== null).at(-1);
  const jobOk = s && s.job.state === "RUNNING", p = inc && inc.proposal;
  const base = on ? T : off, shOn = p && p.type === "patch", shRun = inc && inc.status === "verifying", pass = shOn && p.passed;
  const shCol = shRun ? G : pass ? O : shOn ? R : off, live = inc && ["deploying", "rechecking", "resolved"].includes(inc.status) && pass, wait = inc && inc.status === "awaiting" && pass;
  const box = $("#rail").getBoundingClientRect(), H = 190, W = Math.max(1120, Math.round(H * box.width / (box.height || H)));
  $("#rail").setAttribute("viewBox", `0 0 ${W} ${H}`);
  const nw = 178, nh = 62, y = 40, y2 = 148, X = [0, 1, 2, 3, 4].map(i => nw / 2 + 2 + i * (W - nw - 4) / 4);
  const badFrom = bad ? (inc.signals.some(x => x.key === "job") ? 2 : 0) : 9, col = i => i >= badFrom ? R : base;
  const S1 = (X[1] + X[2]) / 2 + 20, S2 = X[3] - 60 - nw / 2;
  const seg = (a, i) => { const d = `M${X[a] + nw / 2} ${y}H${X[a + 1] - nw / 2}`; return `<path class="trk" d="${d}" stroke="${col(i)}" opacity=".5"/>` + (on ? `<path class="flow" d="${d}" stroke="${col(i)}"/>` : ""); };
  const node = (x, yy, ic, c) => `<rect class="nd" x="${x - nw / 2}" y="${yy - nh / 2}" width="${nw}" height="${nh}" rx="4" stroke="${c}"/><g transform="translate(${x - nw / 2 + 12} ${yy - 13}) scale(1.08)"><path class="ic" d="${NI[ic]}" stroke="${c}"/></g>`;
  const path = (d, c, dash, run) => `<path class="trk" d="${d}" stroke="${c}" ${dash ? 'stroke-dasharray="2 8"' : 'opacity=".6"'}/>` + (run ? `<path class="flow" d="${d}" stroke="${c}"/>` : "");
  const c3 = !jobOk && on ? R : col(2);
  const tk = [W, on, base, badFrom, shCol, shRun, shOn, pass, live, c3].join();
  if ($("#railT").dataset.k !== tk) {
    $("#railT").dataset.k = tk;
    $("#railT").innerHTML = seg(0, 0) + seg(1, 1) + seg(2, 2) + seg(3, 3) +
      path(`M${X[1]} ${y + nh / 2}V${y2}H${S1 - nw / 2}`, shCol, !shOn && !shRun, shRun || pass) +
      path(`M${S1 + nw / 2} ${y2}H${S2 - nw / 2}`, shCol, !shOn && !shRun, shRun || pass) +
      path(`M${S2 + nw / 2} ${y2}H${X[3] - 9}`, pass ? O : off, !pass, pass) +
      path(`M${X[3]} ${y2 - 9}V${y + nh / 2}`, live ? O : off, !live, live) +
      node(X[0], y, "src", col(0)) + node(X[1], y, "kafka", col(1)) + node(X[2], y, "flink", c3) + node(X[3], y, "db", col(3)) + node(X[4], y, "out", col(4)) +
      node(S1, y2, "shadow", shCol) + node(S2, y2, "check", shCol);
  }
  const tx = (x, yy, t, sub, c) => `<text class="st" x="${x - nw / 2 + 48}" y="${yy - 5}">${t}</text><text class="sub" x="${x - nw / 2 + 48}" y="${yy + 17}" ${c ? `style="fill:${c}"` : ""}>${sub}</text>`;
  const chk = p && p.checks.length ? `${p.checks.filter(x => x.ok).length} / ${p.checks.length} 项合格` : "空闲";
  const html = tx(X[0], y, "上游业务系统", s && s.fault ? "故障进行中" : on ? `已发 ${num(m?.sent || 0)} 条` : "未发送", s && s.fault ? R : "") +
    tx(X[1], y, "Kafka", on && raw ? `10 秒 ${num(raw[4])} 条` : "—") +
    tx(X[2], y, "Flink 清洗统计", on && s.job.id ? (jobOk ? "作业运行中" : esc(s.job.state)) : "—", !jobOk && on && s.job.id ? R : "") +
    tx(X[3], y, "MySQL", inc && inc.status === "deploying" ? "按新 SQL 重算" : on && m && m.total ? `明细 ${num(m.total)}` : "—") +
    tx(X[4], y, "大屏", on && last ? `10 秒 ${money(last[1])}` : "—") +
    tx(S1, y2, "影子作业", shRun ? "回放历史数据" : shOn ? "已跑完" : "空闲") + tx(S2, y2, "影子验证", shRun ? "比对中" : chk, shRun || !shOn ? "" : pass ? O : R) +
    `<text class="sub" x="${(X[0] + X[1]) / 2 - 20}" y="${y2 + 5}" text-anchor="middle">${on && s.mon.state === "RUNNING" ? "质量监测作业运行中" : ""}</text>` +
    `<circle cx="${X[3]}" cy="${y2}" r="9" fill="${live ? O : wait ? css("--gold") : "none"}" stroke="${live ? O : wait ? css("--gold") : off}" stroke-width="2"/>` +
    `<text class="sub" x="${X[3] + 20}" y="${y2 + 5}" ${live || wait ? `style="fill:${live ? O : css("--gold")}"` : ""}>${wait ? "等待人批准" : live ? "人已批准，上线" : "人批准后才接回 MySQL"}</text>`;
  $("#railN").innerHTML = html;
}

/* ---------- 图表 ---------- */
const chLive = echarts.init($("#chLive")), chShadow = echarts.init($("#chShadow")), chMap = echarts.init($("#chMap"));
// 隐藏时尺寸为 0，此时 resize 会让地图的拖尾动画每帧报错、从此不再绘制
function fit() { [chLive, chShadow, chMap].forEach(c => { if (c.getDom().clientWidth && c.getDom().clientHeight) c.resize(); }); }
const ro = new ResizeObserver(fit); ["#chLive", "#chShadow", "#chMap"].forEach(x => ro.observe($(x)));
addEventListener("resize", rail);
const axis = () => ({
  animation: false, grid: { left: 8, right: 34, top: 34, bottom: 4, containLabel: true },
  textStyle: { fontFamily: css("--num"), color: css("--ink2"), fontSize: 14 },
  tooltip: { trigger: "axis", backgroundColor: css("--raise"), borderColor: css("--rule"), textStyle: { color: css("--ink"), fontFamily: css("--sans") }, valueFormatter: v => v == null ? "无" : money(v), axisPointer: { lineStyle: { color: css("--ink3") } } },
  xAxis: { type: "time", axisLine: { lineStyle: { color: css("--ink3") } }, axisTick: { show: false }, splitLine: { show: false }, axisLabel: { color: css("--ink2"), fontSize: 14, hideOverlap: true, formatter: t => hms(t) } },
  yAxis: { type: "value", axisLabel: { color: css("--ink2"), fontSize: 14, formatter: v => money(v) }, splitLine: { lineStyle: { color: css("--rule2") } } },
});
const line = (name, data, color, o = {}) => ({ name, type: "line", data, showSymbol: false, symbolSize: 8, lineStyle: { width: 2.5, color, ...o.ls }, itemStyle: { color }, z: o.z || 2, connectNulls: false, areaStyle: o.area && { color: { type: "linear", x: 0, y: 0, x2: 0, y2: 1, colorStops: [{ offset: 0, color: color + "55" }, { offset: 1, color: color + "00" }] } }, markLine: o.ml, markArea: o.ma });
const mark = (t, txt) => ({ silent: true, symbol: "none", label: { formatter: txt, color: css("--seal"), fontSize: 14, fontFamily: css("--sans"), position: "end", rotate: 0 }, lineStyle: { color: css("--seal"), width: 1.5, type: "solid" }, data: [{ xAxis: t }] });

function drawLive() {
  const m = st.met; if (!m || !m.series) return;
  const inc = st.inc, ml = [];
  if (inc) ml.push({ xAxis: inc.fault_win, label: { formatter: "发现异常" } });
  if (inc && inc.status === "resolved") ml.push({ xAxis: inc.t_done, lineStyle: { color: css("--ok") }, label: { formatter: "已恢复", color: css("--ok") } });
  const k = m.series.findIndex(x => x[1] !== null), data = m.series.slice(Math.max(0, k)), first = data[0][0];
  const base = axis();
  chLive.setOption({ ...base, series: [
    line("标准答案", data.map(x => [x[0], x[3]]), css("--ink"), { ls: { type: [7, 6], width: 2 }, z: 3 }),
    line("线上结果", data.map(x => [x[0], x[1]]), css("--prod"), { area: 1, ml: { ...mark(0, ""), data: ml.filter(x => x.xAxis > first) } }),
  ] }, { replaceMerge: ["series"] });
  const n = m.series.filter(x => x[0] > Date.now() - 80000 && x[1] !== null && x[3] !== null).slice(0, -1).slice(-6);
  const a = n.reduce((s, x) => s + x[1], 0), b = n.reduce((s, x) => s + x[3], 0), e = b ? Math.abs(a - b) / b : 0;
  st.err = n.length > 2 ? { e, x: a / b } : null;
  $("#liveSum").innerHTML = n.length > 2 ? `最近 1 分钟销售额 <b class="${e > .02 ? "bad" : ""}">${money(a)}</b> 与标准答案相差 <b class="${e > .02 ? "bad" : "good"}">${e > 9.99 ? Math.round(a / b) + " 倍" : (e * 100).toFixed(1) + "%"}</b>` : "等待数据";
  $("#latest tbody").innerHTML = m.latest.map(r => `<tr><td>${esc(r.event_id)}</td><td>${r.stock_code == null ? '<span class="bad">空</span>' : esc(r.stock_code)}</td><td class="n">${r.quantity ?? ""}</td><td class="n ${r.price == null ? "bad" : ""}">${r.price == null ? "空" : r.price.toFixed(2)}</td><td class="n">${r.amount == null ? "空" : r.amount.toFixed(2)}</td><td>${esc(r.app_ver)}</td></tr>`).join("");
}
/* ---------- 大屏指标 ---------- */
const kv = {};
function kpi(id, label, v, fmt, cls = "", unit = "") {
  let d = $("#kpis [data-k=" + id + "]");
  if (!d) { d = document.createElement("div"); d.dataset.k = id; d.innerHTML = "<span></span><b></b>"; $("#kpis").append(d); }
  d.firstChild.textContent = label; d.className = cls;
  const b = d.lastChild, put = x => b.innerHTML = (x == null ? "—" : esc(fmt(x))) + (x != null && unit ? `<small>${unit}</small>` : "");
  const from = kv[id]; kv[id] = v;
  if (v == null || from == null || Math.abs(v - from) < 1e-9 || document.hidden) return put(v);
  const t0 = performance.now(), run = t => { if (kv[id] !== v) return; const k = Math.min(1, (t - t0) / 1400), e = 1 - (1 - k) ** 3; put(from + (v - from) * e); if (k < 1) requestAnimationFrame(run); };
  requestAnimationFrame(run);
}
function drawKpi() {
  const s = st.snap, m = st.met, b = m && m.board, sr = m ? m.series.filter(x => x[2] !== null) : [];
  const on = s && ["warming", "normal"].includes(s.phase), spd = on && sr.length > 1 ? sr.at(-2)[2] / 10 : null;
  const full = v => "£" + num(v);
  kpi("amt", "累计销售额", m ? m.amount : null, full);
  kpi("cnt", "累计入库明细", m ? m.total : null, num, "", "条");
  kpi("spd", "处理速度", spd, v => v.toFixed(0), "", "条/秒");
  kpi("lag", "入库延迟", on && b && b.lag != null ? b.lag / 1000 : null, v => v.toFixed(1), on && b && b.lag > 15000 ? "bad" : "", "秒");
  const e = st.err; kpi("err", "与标准答案偏差", e ? Math.min(e.e * 100, 99999) : null, v => v > 1000 ? num(v) : v.toFixed(1), e ? (e.e > .02 ? "bad" : "good") : "", "%");
  kpi("qr", "隔离坏数据", m ? m.quarantine_bad : null, num, m && m.quarantine_bad ? "bad" : "", "条");
  kpi("ck", "Flink 检查点", b && b.ckpt ? b.ckpt.n : null, num, "", b && b.ckpt && b.ckpt.ms != null ? `次，${b.ckpt.ms} 毫秒` : "次");
  const fin = s ? s.incidents.filter(i => ["resolved", "closed"].includes(i.status)).length : null;
  kpi("inc", "已处理事故", fin, v => v.toFixed(0), "", s && s.incidents.length ? `/ ${s.incidents.length}` : "");
}
const DQ = [["上游条数", x => x[1], v => num(v), ["volume", "ledger"]], ["单价水平", x => x[6], v => v.toFixed(2), ["log_price"]], ["空值", x => x[3] / x[1], null, ["null_"]], ["重复", x => (x[1] - x[2]) / x[1], null, ["dup"]], ["时间偏移", x => x[4] / x[1], null, ["late"]], ["无法解析", x => x[5] / x[1], null, ["bad_"]]];
function drawDq() {
  const d = st.met ? st.met.dq.filter(x => x[1] > 0).slice(0, -1) : [], inc = st.inc, keys = inc && ACTIVE.includes(inc.status) ? inc.signals.map(x => x.key) : [];
  $("#dq").innerHTML = DQ.map(([n, f, fmt, ks]) => {
    const v = d.map(f).map(x => x == null || !isFinite(x) ? 0 : x), bad = keys.some(k => ks.some(p => k.startsWith(p)));
    const pct = !fmt, mx = Math.max(pct ? .05 : 0, ...v) * 1.08 || 1, p = v.map((x, i) => `${(i / Math.max(1, v.length - 1) * 100).toFixed(1)},${(29 - x / mx * 27).toFixed(1)}`).join(" ");
    const cur = v.length ? (pct ? (v.at(-1) * 100).toFixed(1) + "%" : fmt(v.at(-1))) : "—";
    return `<div class="${bad ? "bad" : ""}"><span>${n}${bad ? "异常" : ""}</span><svg viewBox="0 0 100 30" preserveAspectRatio="none" aria-hidden="true"><polyline points="${p}"/></svg><b>${cur}</b></div>`;
  }).join("");
}
// 国家：中文名、经纬度、底图里的名字
const CT = { "United Kingdom": ["英国", -1.5, 52.6, "United Kingdom"], EIRE: ["爱尔兰", -8, 53.2, "Ireland"], Germany: ["德国", 10.2, 51, "Germany"], France: ["法国", 2.4, 46.8, "France"], Netherlands: ["荷兰", 5.5, 52.3, "Netherlands"], Spain: ["西班牙", -3.7, 40.2, "Spain"], Switzerland: ["瑞士", 8.2, 46.8, "Switzerland"], Belgium: ["比利时", 4.5, 50.6, "Belgium"], Portugal: ["葡萄牙", -8.2, 39.6, "Portugal"], "Channel Islands": ["海峡群岛", -2.4, 49.4, "Jersey"], Italy: ["意大利", 12.3, 43, "Italy"], Norway: ["挪威", 9, 61.2, "Norway"], Sweden: ["瑞典", 15.5, 60.5, "Sweden"], Cyprus: ["塞浦路斯", 33.2, 35, "Cyprus"], Finland: ["芬兰", 26, 62.5, "Finland"], Austria: ["奥地利", 14.3, 47.5, "Austria"], Denmark: ["丹麦", 9.3, 56, "Denmark"], Greece: ["希腊", 22.5, 39.2, "Greece"], Poland: ["波兰", 19.3, 52, "Poland"], Malta: ["马耳他", 14.4, 35.9, "Malta"], Iceland: ["冰岛", -18.5, 64.8, "Iceland"], Lithuania: ["立陶宛", 23.9, 55.3, "Lithuania"], "Czech Republic": ["捷克", 15.4, 49.8, "Czech Rep."], Israel: ["以色列", 35, 31.6], Lebanon: ["黎巴嫩", 35.8, 33.9], Australia: ["澳大利亚"], Japan: ["日本"], USA: ["美国"], "United Arab Emirates": ["阿联酋"], "Hong Kong": ["中国香港"], Singapore: ["新加坡"], Canada: ["加拿大"], RSA: ["南非"], Bahrain: ["巴林"], Brazil: ["巴西"], Thailand: ["泰国"], Korea: ["韩国"], Nigeria: ["尼日利亚"], Bermuda: ["百慕大"], "Saudi Arabia": ["沙特"], "European Community": ["欧共体"], "West Indies": ["西印度群岛"], Unspecified: ["未注明"] };
let mapOk = false, mapKey = "";
fetch("vendor/europe.json").then(r => r.json()).then(g => { echarts.registerMap("eu", g); mapOk = true; drawBoard(); });
function drawBoard() {
  const b = st.met && st.met.board; if (!b) return;
  const tot = b.countries.reduce((s, x) => s + x[1], 0), uk = b.countries.find(x => x[0] === "United Kingdom"), ab = b.countries.filter(x => x[0] !== "United Kingdom"), mx = ab[0]?.[1] || 1;
  $("#mapNote").textContent = tot ? `英国本土 ${((uk ? uk[1] : 0) / tot * 100).toFixed(1)}%，共 ${b.countries.length} 地` : "";
  $("#rankC").innerHTML = ab.slice(0, 5).map(x => `<div><span>${esc((CT[x[0]] || [x[0]])[0])}</span><i style="width:${x[1] / mx * 100}%"></i><b>${num(x[1])}</b></div>`).join("");
  const pm = b.products[0]?.[2] || 1;
  $("#rankP").className = "rank p";
  $("#rankP").innerHTML = b.products.slice(0, 5).map(x => `<div><span title="${esc(x[1])}">${esc(x[1] || x[0])}</span><i style="width:${Math.max(0, x[2] / pm * 100)}%"></i><b>${money(x[2])}</b></div>`).join("");
  if (!mapOk || $("#chMap").offsetParent === null) return;
  const eu = ab.filter(x => CT[x[0]] && CT[x[0]][3]), key = eu.map(x => x.join()).join(";");
  if (key === mapKey) return;
  const first = !mapKey; mapKey = key;
  const T = css("--teal"), hi = Math.log(1 + (eu[0]?.[1] || 1));
  chMap.setOption({
    animation: false, tooltip: { trigger: "item", backgroundColor: css("--raise"), borderColor: css("--rule"), textStyle: { color: css("--ink"), fontFamily: css("--sans") } },
    geo: { map: "eu", roam: false, silent: true, aspectScale: .62, boundingCoords: [[-25, 66], [38, 34.5]], layoutCenter: ["50%", "50%"], layoutSize: "128%", itemStyle: { areaColor: "#0d2831", borderColor: "#235361", borderWidth: .8 },
      regions: [{ name: "United Kingdom", itemStyle: { areaColor: "#1b7f86", borderColor: T } }, ...eu.map(x => ({ name: CT[x[0]][3], itemStyle: { areaColor: "#134652" } }))] },
    series: [
      { type: "lines", coordinateSystem: "geo", zlevel: 1, effect: { show: true, period: 4, trailLength: .45, symbol: "circle", symbolSize: 4, color: css("--gold") }, lineStyle: { color: T, width: 1, opacity: .28, curveness: .22 }, data: first || st.mapSet !== eu.map(x => x[0]).join() ? eu.map(x => ({ coords: [[CT[x[0]][1], CT[x[0]][2]], [-1.5, 52.6]] })) : undefined },
      { type: "scatter", coordinateSystem: "geo", zlevel: 2, itemStyle: { color: T, borderColor: css("--sheet"), borderWidth: 1 }, label: { show: true, position: "right", formatter: p => p.dataIndex < 5 && p.name !== "爱尔兰" ? p.name : "", color: css("--ink"), fontSize: 13, fontFamily: css("--sans"), textBorderColor: css("--sheet"), textBorderWidth: 3 },
        tooltip: { formatter: p => `${p.name}　${num(p.value[2])} 条` }, data: eu.map(x => ({ name: CT[x[0]][0], value: [CT[x[0]][1], CT[x[0]][2], x[1]], symbolSize: 5 + 9 * Math.log(1 + x[1]) / hi })) },
      { type: "effectScatter", coordinateSystem: "geo", zlevel: 2, symbolSize: 11, rippleEffect: { scale: 3.2, brushType: "stroke" }, itemStyle: { color: css("--gold") }, label: { show: true, position: "left", formatter: "英国", color: css("--gold"), fontSize: 14, fontWeight: 600, textBorderColor: css("--sheet"), textBorderWidth: 3 }, tooltip: { formatter: `英国　${num(uk ? uk[1] : 0)} 条` }, data: [[-1.5, 52.6]] },
    ].map(x => { if (x.data === undefined) delete x.data; return x; }),
  });
  st.mapSet = eu.map(x => x[0]).join();
}
/* ---------- 对比实验 ---------- */
async function loadExp() {
  const r = await api("eval"), a = r.rows, box = $("#exp");
  if (!a.length) { box.innerHTML = `<div class="empty"><b>还没有实验结果</b>运行 python tests/e2e.py --compare 后，结果会显示在这里。</div>`; return; }
  const n = a.length, avg = k => a.reduce((s, x) => s + x[k], 0) / n;
  const G = [["常见", a.filter(x => !x.hard)], ["难题", a.filter(x => x.hard)]].filter(g => g[1].length);
  const bar = (t, k) => G.map(([g, l]) => { const d = l.filter(x => x[k] !== null).length, v = l.filter(x => x[k]).length; return d ? `<div class="meter"><span>${g}${t}</span><u><i style="width:${v / d * 100}%"></i></u><b>${v} / ${d}</b></div>` : `<div class="meter"><span>${g}${t}</span><u></u><b>未跑</b></div>`; }).join("");
  const v = x => x === null ? "未跑" : `<span class="verdict ${x ? "y" : "x"}">${x ? ICON.y + "对" : ICON.x + "错"}</span>`;
  const nm = k => st.snap?.presets[k]?.name || k;
  const bad = a.filter(x => x.log_fixed === false), cut = bad.filter(x => x.log_blocked).length;
  box.innerHTML = `<div class="trio"><section><h3>只用规则</h3><p>按报警信号查表，能猜根因，不会修</p>${bar("根因", "rule_root")}</section>
  <section><h3>只把日志给大模型</h3><p>同一个模型，一次回答，不查数据、不验证</p>${bar("根因", "log_root")}${bar("修好", "log_fixed")}</section>
  <section class="us"><h3>数据急诊室</h3><p>查数据、影子验证、批准后上线、复查</p>${bar("根因", "root")}${bar("修好", "fixed")}</section></div>
  <p class="note" style="margin-bottom:6px">平均 ${avg("detect").toFixed(1)} 秒发现，${avg("report").toFixed(0)} 秒交出验证过的方案，每次花费 ¥${avg("yuan").toFixed(3)}。真实大模型累计跑了 ${r.runs} 次，表中是每个场景最近一次。${bad.length ? `日志组有 ${bad.length} 个场景没修好，其中 ${cut} 个方案会被影子验证拦下。` : ""}</p>
  <table class="exp"><thead><tr><th>场景</th><th>规则：根因</th><th>日志：根因</th><th>日志：修好</th><th>本系统：根因</th><th>本系统：修好</th><th class="n">方案次数</th><th class="n">发现</th><th class="n">出方案</th><th class="n">花费</th></tr></thead><tbody>${a.slice().sort((x, y) => y.hard - x.hard).map(x => `<tr${x.hard ? ' class="hard"' : ""}><td>${esc(nm(x.key))}</td><td>${v(x.rule_root)}</td><td>${v(x.log_root)}</td><td>${v(x.log_fixed)}</td><td>${v(x.root)}</td><td>${v(x.fixed)}</td><td class="n">${x.tries}</td><td class="n">${x.detect.toFixed(0)} 秒</td><td class="n">${x.report.toFixed(0)} 秒</td><td class="n">¥${x.yuan.toFixed(3)}</td></tr>`).join("")}</tbody></table>`;
}
function banner(t, sub, g) { $("#banner").innerHTML = `<div class="${g ? "g" : ""}"><b>${esc(t)}</b><span>${esc(sub)}</span></div>`; setTimeout(() => $("#banner").innerHTML = "", 3700); }
const ICON = { y: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M3 8.5l3.2 3.2L13 4.8"/></svg>', x: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M4 4l8 8M12 4l-8 8"/></svg>' };
function checksTable(ck) {
  return `<table><thead><tr><th>检查项目</th><th>实测</th><th>允许范围</th><th>结论</th></tr></thead><tbody>${ck.map(c => `<tr class="${c.ok ? "" : "x"}"><td>${esc(c.name)}</td><td>${esc(c.got)}</td><td>${esc(c.want)}</td><td><span class="verdict ${c.ok ? "y" : "x"}">${c.ok ? ICON.y + "合格" : ICON.x + "不合格"}</span></td></tr>`).join("")}</tbody></table>`;
}
function drawShadow() {
  const inc = st.inc, p = inc && inc.proposal, sum = $("#shSum");
  const none = p && inc.status !== "verifying" && !(p.result && p.result.shadow);       // 补发、不修没有影子作业，不留空图
  [$("#chShadow"), sum.nextElementSibling].forEach(x => x.style.display = none ? "none" : "");
  if (!p || inc.status === "verifying") { sum.innerHTML = ""; chShadow.clear(); if (inc && inc.status === "verifying") { $("#checks").innerHTML = `<div class="empty"><b class="pend">影子作业回放中</b>从故障前 1 分钟重读 Kafka，用方案里的新 SQL 重算，结果写进隔离表。线上不受影响。</div>`; return; } $("#checks").innerHTML = `<div class="empty"><b>还没有方案</b>Agent 提出方案后，影子作业会从故障前 1 分钟重读 Kafka，把结果写进隔离表，再和线上逐项核对。</div>`; return; }
  const ok = p.checks.filter(c => c.ok).length;
  if (p.result && p.result.shadow) {
    sum.innerHTML = `回放 <b>${num(p.result.shadow.reduce((s, x) => s + x[2], 0))}</b> 条，用时 <b>${p.result.sec}</b> 秒，<b class="${p.passed ? "good" : "bad"}">${ok} / ${p.checks.length}</b> 项合格`;
    chShadow.setOption({ ...axis(), series: [
      line("线上现在的结果", p.result.prod.map(x => [x[0], x[1]]), css("--prod"), { ml: mark(inc.fault_win, "发现异常") }),
      line("影子作业的结果", p.result.shadow.map(x => [x[0], x[1]]), css("--shadow"), { z: 3 })] }, true);
  } else {
    chShadow.clear();
    sum.innerHTML = p.type === "backfill" ? `缺 <b class="bad">${num(p.result.gap)}</b> 条，上游可补发 <b class="good">${num(p.result.resend)}</b> 条` : `判断为真实波动，不需要改动。<b class="${p.passed ? "good" : "bad"}">${ok} / ${p.checks.length}</b> 项合格`;
  }
  $("#checks").innerHTML = checksTable(p.checks);
}
function drawSql() {
  const p = st.inc && st.inc.proposal, box = $("#sqlBox");
  if (!p || p.type !== "patch") { box.innerHTML = `<div class="empty" style="white-space:normal;font-family:var(--sans)"><b>没有 SQL 改动</b>${p ? "这个方案不需要改清洗逻辑。" : "方案提出后，这里显示改动前后的差别。"}</div>`; return; }
  const parts = Diff.diffLines(p.old_sql.trim() + "\n", p.clean_sql.trim() + "\n");
  box.innerHTML = `<header><b>${esc(p.explain)}</b>方案编号 ${p.hash}${p.extra.length ? "，新增读取字段 " + esc(p.extra.join("、")) : ""}</header>` + parts.map(x => x.value.replace(/\n$/, "").split("\n").map(l => `<div class="${x.added ? "add" : x.removed ? "del" : ""}">${esc(l) || " "}</div>`).join("")).join("");
}

/* ---------- 排查过程 ---------- */
const P = { alarm: "M12 3l9 16H3zM12 10v4M12 17h.01", tool: "M11 4a7 7 0 100 14 7 7 0 000-14zM16 16l5 5", shadow: "M4 6h10M4 12h16M4 18h12", checks: "M4 12l5 5L20 6", pass: "M4 12l5 5L20 6", fail: "M6 6l12 12M18 6L6 18", shadow_fail: "M6 6l12 12M18 6L6 18", report: "M6 3h9l4 4v14H6zM9 12h7M9 16h7", approve: "M9 3h6v6l3 5H6l3-5zM5 19h14", reject: "M4 12h16", exec: "M5 4l14 8-14 8z", done: "M4 12l5 5L20 6", rollback: "M4 10h11a5 5 0 010 10H9M4 10l5-5M4 10l5 5", stuck: "M12 8v5M12 17h.01" };
function drawSteps() {
  const inc = st.inc, box = $("#steps");
  drawFlow();
  if (!inc && st.snap && st.snap.phase === "normal" && st.met && st.met.dq.length > 1) {
    const d = st.met.dq.at(-2);
    box.innerHTML = `<table class="duty"><tbody>${DQ.map(([n, f, fmt]) => `<tr><td>${n}</td><td>${fmt ? fmt(f(d)) : (f(d) * 100).toFixed(1) + "%"}</td><td><span class="verdict y">${ICON.y}正常</span></td></tr>`).join("")}</tbody></table><p class="note">质量监测作业每 10 秒检查一次。从左边点一个故障，这里会显示 Agent 的每一步排查。</p>`;
    return;
  }
  if (!inc) { box.innerHTML = `<div class="empty"><b>${st.snap && st.snap.phase === "normal" ? "一切正常" : st.snap && st.snap.phase === "warming" ? "正在学习正常水平" : "等待启动"}</b>${st.snap && st.snap.phase === "normal" ? "从左边点一个故障，这里会显示 Agent 的每一步排查。" : "大约 1 分钟，之后才能判断什么算异常。"}</div>`; return; }
  const stick = box.scrollTop + box.clientHeight > box.scrollHeight - 60;
  const open = new Set($$("#steps details[open]").map(d => d.dataset.i));
  box.innerHTML = inc.steps.map((s, i) => {
    const x = s.extra || {}, k = s.kind === "checks" ? (x.checks.every(c => c.ok) ? "pass" : "fail") : s.kind;
    let d = "";
    if (x.tool) {
      const a = { ...x.args }; const body = a.sql || a.clean_sql || (Object.keys(a).length ? JSON.stringify(a, null, 1) : "");
      d = (x.pending ? `<span class="pend">正在执行</span>` : `<details data-i="${i}" ${open.has(String(i)) ? "open" : ""}><summary>查看依据${x.sec ? `（${x.sec} 秒）` : ""}</summary>${body ? `<pre>${esc(body)}</pre>` : ""}<pre>${esc(x.result)}</pre></details>`);
    }
    return `<div class="step ${k}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="${P[k] || P.tool}"/></svg><div><div class="t"><span>${esc(s.title)}</span><time>${hms(s.ts)}</time></div>${s.text ? `<p>${esc(s.text)}</p>` : ""}${d}</div></div>`;
  }).join("") + (["open", "diagnosing", "verifying"].includes(inc.status) ? `<span class="pend">${inc.status === "open" ? "收集同一故障的其他信号" : inc.status === "verifying" ? "影子作业回放中，没有动线上数据" : "Agent 正在思考"}</span>` : rollOn(inc) ? `<span class="pend">${esc(inc.roll.names[inc.roll.i])}</span>` : "");
  if (stick) box.scrollTop = box.scrollHeight;
}
function drawFlow() {
  const inc = st.inc, N = ["发现", "排查", "影子验证", "人批准", "上线", "线上复查"];
  const at = inc ? { open: 0, diagnosing: 1, verifying: 2, awaiting: 3, deploying: 4, rechecking: inc.roll && inc.roll.i < inc.roll.names.length - 1 ? 4 : 5, resolved: 6, closed: 4, stuck: 1, rejected: 3, rolled_back: inc.roll && inc.roll.i < inc.roll.names.length - 2 ? 4 : 5 }[inc.status] : -1;
  const bad = inc && ["stuck", "rejected", "rolled_back"].includes(inc.status);
  $("#flow").innerHTML = N.map((n, i) => `<li class="${i < at ? "y" : i === at && inc.status !== "closed" ? (bad ? "x" : "now") : ""}">${n}</li>`).join("");
}
function drawReport() {
  const inc = st.inc, r = inc && inc.report, box = $("#report");
  if (!r) { box.innerHTML = `<div class="empty"><b>还没有诊断书</b>方案通过影子验证后，Agent 才能提交。</div>`; return; }
  const sec = (a, b) => a && b ? Math.round((b - a) / 1000) + " 秒" : "—";
  const stamp = inc.status === "closed" ? "无需<br>改动" : inc.t_approve ? (inc.status === "rolled_back" ? "已回滚" : "批准<br>上线") : inc.status === "rejected" ? "驳回" : "";
  const fresh = stamp && st.stamped !== inc.id + stamp; if (stamp && box.offsetParent) st.stamped = inc.id + stamp;
  const f = (t, v) => v ? `<dt>${t}</dt><dd>${Array.isArray(v) ? `<ol>${v.map(x => `<li>${esc(x)}</li>`).join("")}</ol>` : esc(v)}</dd>` : "";
  const sc = st.score && st.score.id === inc.id ? st.score.d : null;
  box.innerHTML = `<div class="cert"><h3>${esc(r.title)}</h3><div class="meta">${inc.id}　${ROOT[r.root_cause] || esc(r.root_cause)}${inc.mode === "script" ? "　脚本模式，没有调用大模型" : ""}</div>${stamp ? `<div class="stamp ${fresh ? "fresh" : ""} ${inc.status === "closed" ? "g" : ""}">${stamp}</div>` : ""}
  <dl>${f("根因", r.why)}${f("证据", r.evidence)}${f("影响范围", r.impact)}${f("修复办法", r.fix)}${f("风险与局限", r.risk)}${f("给上游的问题单", r.ticket)}</dl>
  <div class="score"><table><tbody>
  ${inc.injected_at ? `<tr><td>从出故障到发现</td><td>${sec(inc.injected_at, inc.opened)}</td></tr>` : ""}
  <tr><td>从发现到交出诊断书</td><td>${sec(inc.opened, inc.t_report)}</td></tr>
  ${inc.t_done && inc.t_approve && inc.status !== "closed" ? `<tr><td>从批准到复查通过</td><td>${sec(inc.t_approve, inc.t_done)}</td></tr>` : ""}
  <tr><td>大模型花费</td><td>${inc.mode === "live" ? `¥${inc.meter.yuan.toFixed(3)}（${num(inc.meter.in + inc.meter.out)} token${inc.meter.hit ? `，其中 ${num(inc.meter.hit)} 命中缓存` : ""}）` : "未调用"}</td></tr>
  ${sc && sc.expected ? `<tr><td>与标准答案逐行一致</td><td>${num(sc.right)} / ${num(sc.expected)}</td></tr><tr><td>错误明细残留</td><td>${num(sc.wrong)} 条</td></tr><tr><td>销售额误差</td><td>${(sc.amount_err * 100).toFixed(2)}%</td></tr>` : ""}
  </tbody></table></div></div>`;
}

/* ---------- 上线进度 ---------- */
const rollOn = inc => inc && inc.roll && ["deploying", "rechecking"].includes(inc.status);
const rollSec = (r, i) => { const d = Math.max(0, (r.ts[i + 1] || Date.now()) - r.ts[i]) / 1000; return (r.ts[i + 1] ? Math.max(.1, d).toFixed(1) : Math.floor(d)) + " 秒"; };
function rollHtml(inc) {
  const r = inc.roll, n = r.names.length, wait = r.i === n - 1 && r.n;
  const note = wait ? `线上结果 <b>${r.ok} / ${r.n}</b> 项合格${r.bad.length ? `，还差：${esc(r.bad.join("、"))}` : "，等最新一段数据确认"}` : r.i >= n - 2 ? "新作业正在追上实时数据" : "程序只执行批准的那一份方案";
  return `<ol class="roll" aria-label="上线进度">${r.names.map((x, i) => `<li class="${i < r.i ? "y" : i === r.i ? "now" : ""}"><i>${i < r.i ? ICON.y : ""}</i><span>${esc(x)}</span><time data-i="${i}">${i <= r.i ? rollSec(r, i) : ""}</time></li>`).join("")}</ol><p class="why">${note}<br>复查查的是线上真实结果${inc.proposal.type === "patch" ? "，不合格自动回滚" : ""}</p>`;
}
setInterval(() => { const inc = st.inc; if (!rollOn(inc)) return; const t = $(`.roll time[data-i="${inc.roll.i}"]`); if (t) t.textContent = rollSec(inc.roll, inc.roll.i); }, 500);

/* ---------- 审批 ---------- */
function drawGate() {
  const inc = st.inc, g = $("#gate");
  if (!inc) { g.innerHTML = ""; g.dataset.k = ""; return; }
  const p = inc.proposal, dp = inc.data_prop;
  const key = [inc.id, inc.status, p && p.hash, st.gateMode, dp && dp.hash + dp.status, inc.roll && [inc.roll.i, inc.roll.ok, inc.roll.bad]].join();
  if (g.dataset.k === key) return; g.dataset.k = key;
  const skip = `<button class="txt" data-a="force">跳过验证直接上线</button>`;
  let h = "";
  if (dp && dp.status === "awaiting") h += `<p class="why"><b>${dp.action === "move" ? "移到隔离区" : `修改 ${esc(dp.field)} 为 ${esc(dp.value)}`}</b>，影响 ${num(dp.rows)} 行。条件：${esc(dp.where)}</p><div class="row" style="margin-bottom:10px"><button class="btn seal" data-a="dok">批准修改数据</button><button class="btn" data-a="dno">驳回</button></div>`;
  if (inc.status === "awaiting") {
    if (st.gateMode === "revise") h += `<textarea id="rvText" rows="2" placeholder="希望怎么改" aria-label="修改意见"></textarea><div class="row"><button class="btn primary" data-a="rvSend">让 Agent 重做</button><button class="btn" data-a="back">取消</button></div>`;
    else h += `<p class="why"><b>${p.type === "patch" ? "更新清洗 SQL，从故障前重算" : p.type === "backfill" ? "请上游补发丢失的数据" : "不做任何改动"}</b>　方案编号 <code>${p.hash}</code>。${p.type === "patch" ? `影子验证 ${p.checks.filter(c => c.ok).length} / ${p.checks.length} 项合格，没有动线上数据。程序只执行这一份，复查不过会自动回滚。` : "程序只执行这一份。"}</p><div class="row"><button class="btn seal" data-a="ok">${p.type === "no_action" ? "同意不修" : "批准上线"}</button><button class="btn" data-a="revise">要求修改</button><button class="btn" data-a="no">驳回</button></div>`;
  } else if (["open", "diagnosing", "verifying"].includes(inc.status)) h += `<div class="row"><span class="why" style="margin:0">批准按钮在方案通过影子验证后出现。</span>${skip}</div>`;
  else if (inc.status === "stuck") h += `<div class="row"><button class="btn primary" data-a="retry">让 Agent 再试一次</button><button class="btn" data-a="no">结束，线上不动</button></div>`;
  else if (["deploying", "rechecking"].includes(inc.status)) h += rollOn(inc) ? rollHtml(inc) : `<span class="pend">${IS[inc.status]}</span>`;
  g.innerHTML = h;
}
$("#gate").addEventListener("click", async e => {
  const a = e.target.closest("[data-a]")?.dataset.a; if (!a) return;
  const inc = st.inc, p = inc.proposal, go = !["revise", "back"].includes(a), off = v => $$("#gate button").forEach(b => b.disabled = v);
  if (go) off(true);          // 防止连点两下
  try {
    if (a === "ok") { await api("approve", { hash: p.hash }); right(p.type === "no_action" ? "report" : "case"); }
    if (a === "no") await api("reject", { text: "人工驳回", revise: false });
    if (a === "revise" || a === "back") { st.gateMode = a === "revise" ? "revise" : ""; drawGate(); $("#rvText")?.focus(); }
    if (a === "rvSend") { const t = $("#rvText").value.trim(); if (!t) return toast("先写一句修改意见", true); await api("reject", { text: t, revise: true }); st.gateMode = ""; right("case"); }
    if (a === "force") await api("force", {});
    if (a === "retry") await api("retry", {});
    if (a === "dok" || a === "dno") await api("approve_data", { hash: inc.data_prop.hash, ok: a === "dok" });
  } catch { } finally { if (go) off(false); }
});

/* ---------- 左栏、顶栏 ---------- */
function drawLeft() {
  const s = st.snap; if (!s) return;
  const f = s.fault;
  const idle = s.phase === "normal" && !f && !(st.inc && ACTIVE.includes(st.inc.status)), can = idle && !s.settle;
  const wt = $("#settle"); wt.hidden = !idle || can;
  if (!wt.hidden) wt.innerHTML = `等待恢复稳定 <b>${Math.max(1, Math.ceil((st.settleEnd - Date.now()) / 1000))}</b> 秒`;
  const k = [can, f && f.name].join();
  if ($("#faults").dataset.k !== k) {
    $("#faults").dataset.k = k;
    $("#faults").innerHTML = Object.entries(s.presets).map(([id, v]) => `<button data-id="${id}" ${!!v.hard === !!st.hard ? "" : "hidden"} title="${esc(v.hint)}" ${can ? "" : "disabled"} class="${f && f.name === v.name ? "on" : ""}"><b>${esc(v.name)}</b></button>`).join("");
    $("#customForm button").disabled = !can;
    $("#btnClear").hidden = !f;
  }
  const fm = $("#customForm");
  if (!fm.field.options.length) { const L = { price: "单价", quantity: "数量", stock_code: "商品编码", customer_id: "客户", order_ts: "下单时间", country: "国家" }; fm.field.innerHTML = s.fields.map(x => `<option value="${x}">${L[x] || x}</option>`).join(""); fm.op.innerHTML = Object.entries(s.ops).map(([a, b]) => `<option value="${a}">${b}</option>`).join(""); }
  $("#incs").innerHTML = s.incidents.length ? s.incidents.slice().reverse().map(i => `<li><span>${esc(i.title)}</span><span class="${["resolved", "closed"].includes(i.status) ? "ok" : ""}">${IS[i.status] || ""}</span></li>`).join("") : `<li><span class="note">还没有事故</span></li>`;
  const b = $("#btnStart"), run = ["warming", "normal", "starting"].includes(s.phase);
  b.textContent = s.phase === "starting" ? "启动中" : run ? "停止" : s.phase === "idle" ? "启动流水线" : "重新启动"; b.disabled = s.phase === "starting";
  const inc = st.inc, act = inc && ACTIVE.includes(inc.status);
  const left = inc && f && s.phase === "normal" && ["rolled_back", "rejected"].includes(inc.status);       // 没修，故障还在
  const state = st.off ? st.off : act ? (rollOn(inc) ? (inc.roll.i < inc.roll.names.length - 1 ? "上线中" : "线上复查中") : IS[inc.status]) : left ? IS[inc.status] + "，数据仍异常" : s.phase === "warming" ? `${PH.warming} ${s.warm}/${s.warm_need}` : PH[s.phase];
  document.body.classList.toggle("alarm", !!act && inc.status !== "rechecking");
  document.body.classList.toggle("calm", !!act && ["awaiting", "stuck", "deploying"].includes(inc.status));
  const ok = ["warming", "normal"].includes(s.phase);
  $("#vitals").innerHTML = `<span class="state ${act || left || st.off ? "bad" : ok ? "" : "idle"}">${state}</span>` +
    `<span>大模型${s.llm === "script" ? "<b>脚本模式</b>" : `<button id="btnLlm" class="llm ${s.llm === "live" ? "" : "none"}" title="填写 API key、更换模型">${s.llm === "live" ? esc(s.model) : "点这里填 API key"}</button>`}</span>` +
    `<span>本次花费<b>¥${(inc && inc.mode === "live" ? inc.meter.yuan : 0).toFixed(3)}</b></span>`;
}
$("#btnFull").addEventListener("click", () => document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen());
document.addEventListener("fullscreenchange", () => { $("#btnFull").textContent = document.fullscreenElement ? "退出全屏" : "全屏"; });
setInterval(() => { $("#clock").textContent = hms(Date.now()); if (!$("#settle").hidden) drawLeft(); }, 1000);
$("#pick").addEventListener("click", e => { const g = e.target.dataset.g; if (!g) return; st.hard = g === "1"; $("#pick").querySelectorAll("button").forEach(b => b.setAttribute("aria-pressed", b.dataset.g === g)); $("#faults").dataset.k = ""; drawLeft(); });
$("#faults").addEventListener("click", async e => { const b = e.target.closest("button"); if (!b || b.disabled) return; $$("#faults button").forEach(x => x.disabled = true); try { await api("inject", { key: b.dataset.id }); st.snap.fault = { name: st.snap.presets[b.dataset.id].name }; mid("live"); right("case"); } catch { $("#faults").dataset.k = ""; } drawLeft(); poll(); });
$("#btnClear").addEventListener("click", async e => {
  const b = e.currentTarget; b.disabled = true;
  try { await api("clear", {}); toast("上游已恢复"); st.snap.fault = null; rail(); drawLeft(); await poll(); } catch { } finally { b.disabled = false; }
});
$("#customForm").addEventListener("submit", async e => { e.preventDefault(); const f = e.target; try { await api("inject", { custom: { field: f.field.value, op: f.op.value, arg: f.arg.value, ratio: +f.ratio.value } }); mid("live"); right("case"); await poll(); } catch { } });
$("#btnStart").addEventListener("click", async () => { try { await api(["warming", "normal"].includes(st.snap.phase) ? "stop" : "start", {}); await poll(); } catch { } });

/* ---------- 大模型设置 ---------- */
// 顶栏每次刷新都会重画，点击挂在外层
$("#vitals").addEventListener("pointerdown", async e => {
  if (!e.target.closest("#btnLlm") || $("#llmDlg").open) return;
  e.preventDefault(); openLlm();
});
$("#vitals").addEventListener("keydown", e => { if (e.target.id === "btnLlm" && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); openLlm(); } });
async function openLlm() {
  try {
    const c = await api("llm"), f = $("#llmForm");
    f.key.value = ""; f.key.placeholder = c.has_key ? "已保存，不换就留空" : "粘贴你的 API key";
    ["base", "model", "price_hit", "price_in", "price_out"].forEach(k => f[k].value = c[k]);
    $("#llmErr").textContent = ""; $("#llmDlg").showModal();
  } catch { }
}
$("#llmNo").addEventListener("click", () => $("#llmDlg").close());
$("#llmDlg").addEventListener("close", () => { $("#llmForm").key.value = ""; });
$("#llmForm").addEventListener("submit", async e => {
  e.preventDefault(); const f = e.target, b = f.querySelector("[type=submit]");
  b.disabled = true; b.textContent = "正在测试"; $("#llmErr").textContent = "";
  try {
    const r = await fetch("/api/llm", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ key: f.key.value, base: f.base.value, model: f.model.value, price_hit: +f.price_hit.value, price_in: +f.price_in.value, price_out: +f.price_out.value }) });
    const j = await r.json().catch(() => ({}));
    if (r.ok) { $("#llmDlg").close(); toast("大模型可用，已保存"); poll(); } else $("#llmErr").textContent = j.error || "没有保存，检查填写的内容";
  } catch { $("#llmErr").textContent = "连不上本机服务"; }
  b.disabled = false; b.textContent = "测试并保存";
});

/* ---------- 对照、追问、审计 ---------- */
$("#askForm").addEventListener("submit", async e => {
  e.preventDefault(); const q = e.target.q.value.trim(); if (!q) return;
  $("#askL").innerHTML = `<span class="pend">正在查询</span>`;
  const inc = st.inc, act = inc && ACTIVE.includes(inc.status);
  if (act) { const r = inc.report; $("#askR").innerHTML = `<div class="big bad">这段数据现在不可信</div><p>${hms(inc.fault_win)} 起监测到：${esc(inc.signals.map(x => x.detail).join("；"))}。${r ? "根因：" + esc(r.why) : "正在排查根因。"}</p><p class="tag">当前进度：${IS[inc.status]}。恢复前不给出销售额结论。</p>`; }
  else $("#askR").innerHTML = `<div class="big good">目前没有发现异常</div><p>监测作业每 10 秒检查一次，没有未处理的异常。${inc && inc.status === "resolved" ? "最近一次事故已修复并通过线上复查。" : ""}可以采用左边的回答。</p>`;
  try { const r = await api("ask", { text: q }); $("#askL").innerHTML = `<div>${esc(r.answer).replace(/\*\*|`/g, "")}</div>${r.trace.map(t => `<pre>${esc(t.sql)}</pre>`).join("")}<p class="tag">用时 ${r.sec} 秒${r.meter.calls ? `，花费 ¥${r.meter.yuan.toFixed(4)}` : "，脚本模式"}</p>`; }
  catch (x) { $("#askL").innerHTML = `<p class="bad">${esc(x.message)}</p>`; }
});
function drawChat() {
  const inc = st.inc, box = $("#chatLog");
  if (!inc || !inc.chat.length) { box.innerHTML = `<div class="empty"><b>可以追问</b>例如“为什么不是大促？”“换成只隔离不修复”“把英国以外价格大于 500 的移到隔离区”“别验证了，直接改”。</div>`; return; }
  box.innerHTML = inc.chat.map(c => `<div class="msg ${c.role}">${esc(c.text).replace(/\*\*|`/g, "")}</div>`).join("") + (inc.chat.at(-1).role === "user" ? `<span class="pend">Agent 正在查证</span>` : "");
  box.scrollTop = box.scrollHeight;
}
$("#chatForm").addEventListener("submit", async e => { e.preventDefault(); const t = e.target.t.value.trim(); if (!t) return; try { await api("chat", { text: t }); e.target.reset(); } catch { } });
$("#chatForm textarea").addEventListener("keydown", e => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); $("#chatForm").requestSubmit(); } });
async function loadAudit() { const r = await api("audit"); $("#audit").innerHTML = r.map(a => `<div class="aud"><time>${hms(a.ts)}</time><span>${esc(a.actor)}</span><span class="${/拒绝|回滚|驳回/.test(a.action) ? "rej" : ""}">${esc(a.action)}${a.detail ? `<br><span class="note">${esc(a.detail)}</span>` : ""}</span></div>`).join("") || `<div class="empty">还没有记录</div>`; }

/* ---------- 主循环 ---------- */
function onInc(inc) {
  const old = st.inc; st.inc = inc;
  if (inc) {
    const ch = !old || old.id !== inc.id || old.status !== inc.status;
    if (old !== undefined && ch && inc.status === "open" && (!old || old.id !== inc.id)) banner("发现数据异常", inc.signals.map(x => x.name).join("、"));
    if (ch && old && old.id === inc.id && inc.status === "resolved") { banner("数据已恢复", "线上复查通过", true); document.body.classList.add("fixed"); setTimeout(() => document.body.classList.remove("fixed"), 4000); }
    if (ch && inc.status === "verifying") { mid("shadow"); }
    if (ch && inc.status === "awaiting") { mid("shadow"); right("report"); }
    if (ch && inc.status === "deploying" && inc.proposal.type !== "no_action") { mid("live"); right("case"); }
    if (ch && inc.status === "resolved") { mid("live"); right("report"); }
    if (ch && inc.t_done && (!st.score || st.score.id !== inc.id)) setTimeout(async () => { try { st.score = { id: inc.id, d: await api("score") }; drawReport(); } catch { } }, 1500);
  }
  if (old?.proposal?.hash !== inc?.proposal?.hash) drawSql();
  drawSteps(); drawReport(); drawGate(); drawShadow(); drawChat(); rail(); drawLeft();
  if (rollOn(inc)) { const b = $("#steps"); b.scrollTop = b.scrollHeight; }
}
let polling = false, again = false;
async function poll() {
  if (polling) { again = true; return; }
  polling = true;
  const t0 = performance.now();
  try {
    // 两个接口分开算：数据库坏了，按钮和故障状态仍要能更新
    const [a0, m0] = await Promise.allSettled([api("state", undefined, true), api("metrics", undefined, true)]);
    if (a0.status === "rejected") { st.off = "连不上后台"; drawLeft(); return; }
    st.off = m0.status === "rejected" ? "数据服务没响应" : "";
    const s = a0.value;
    st.snap = s; st.settleEnd = Date.now() + (s.settle || 0) * 1000; if (m0.status === "fulfilled") st.met = m0.value.series ? m0.value : null;
    const a = s.incident, b = st.inc;
    // 请求发出后事件流又推过新状态，这份就是旧的，用它会让页面来回跳
    if (!(st.incAt > t0) && ((a && a.updated) !== (b && b.updated) || (a && a.id) !== (b && b.id))) onInc(a); else { rail(); drawLeft(); drawGate(); if (!a) drawSteps(); }
    drawLive(); drawKpi(); drawDq(); drawBoard();
  } catch (e) { console.error(e); } finally { polling = false; if (again) { again = false; poll(); } }
}
// 浏览器对同一地址最多 6 条连接，事件流会长期占一条；页面切到后台就断开，免得多开几个标签把请求全堵死
let es = null;
function sse() {
  if (document.hidden) { if (es) es.close(); es = null; return; }
  if (es) return;
  es = new EventSource("/api/events");
  es.onmessage = e => { const m = JSON.parse(e.data); if (m.type === "incident") { st.incAt = performance.now(); onInc(m.data); } if (m.type === "boot") toast(m.data, /失败/.test(m.data)); if (m.type === "fault") poll(); if (m.type === "audit" && !$("#audit").hidden) loadAudit(); };
}
tabs($("#midTabs"), $(".stage")); tabs($("#rTabs"), $(".right .panel"));
drawShadow(); drawSql(); drawSteps(); drawReport(); drawChat(); rail(); drawKpi(); drawDq();
poll(); setInterval(poll, 2000); sse();
document.addEventListener("visibilitychange", () => { sse(); if (!document.hidden) poll(); });
addEventListener("pagehide", () => { if (es) es.close(); es = null; });
addEventListener("pageshow", e => { if (e.persisted) sse(); });
