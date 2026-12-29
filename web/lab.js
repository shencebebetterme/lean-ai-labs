"use strict";
const el = id => document.getElementById(id);
const samples = JSON.parse(el("evidence").textContent);
let active = -1;
let zh = false;
let state = {};
const t = (a, b) => zh ? b : a;
const pad = i => String(i).padStart(2, "0");
const chip = (label, value, color = "") =>
  `<div class="chip ${color}">${label}<b>${value}</b></div>`;
const chips = (...cs) => `<div class="chips">${cs.join("")}</div>`;
const caption = s => `<p class="caption">${s}</p>`;
const title = s => `<div class="figtitle">${s}</div>`;
const table = (head, rows) => `<div class="table"><table><thead><tr>${
  head.map(v => `<th scope="col">${v}</th>`).join("")
}</tr></thead><tbody>${
  rows.map(([label, ...cells]) => `<tr><th scope="row">${label}</th>${cells.map(c => {
    const [v, style] = Array.isArray(c) ? c : [c, ""];
    return `<td class="${style}">${v}</td>`;
  }).join("")}</tr>`).join("")
}</tbody></table></div>`;
const bars = series => {
  const scale = Math.max(1, ...series.map(([_, x]) => Math.abs(x)));
  return `<div class="bars">${series.map(([label, x, value]) => {
    const extent = 50 * Math.abs(x) / scale;
    const start = x < 0 ? 50 - extent : 50;
    return `<span>${label}</span><div class="track"><i class="${x < 0 ? "negative" : ""}"
      style="left:${start}%;width:${extent}%"></i></div><b class="mono">${value ?? x}</b>`;
  }).join("")}</div>`;
};
const lesson = (name, proof, note, initial, controls, draw) =>
  ({name, proof, note, initial, controls, draw});

function gpu({row, col, bit}, rows) {
  const rec = rows.find(d => d[0] === row && d[1] === col);
  const [, , flat, tile] = rec;
  const showBits = (label, slot) => {
    const scale = rows[slot][4 + bit] - 126;
    const bits = rows[slot].slice(4).reverse().map((code, i) => {
      const b = 8 - i;
      const classes = [code === 128 ? "on" : "", b === bit ? "selected" : ""].join(" ");
      return `<span><small>b${b}</small><b class="${classes}">${code - 127}</b></span>`;
    });
    return `<div><div class="legend">${label}<strong>${t("slot", "地址")} ${slot} · ×${scale}</strong></div>
      <div class="bits">${bits.join("")}</div></div>`;
  };
  const same = flat === tile;
  const tell = rows[flat][4 + bit] !== rows[tile][4 + bit];
  const count = rows.filter(d => rows[d[2]][4 + bit] !== d[4 + bit]).length;
  const status = same ? t("The addresses agree.", "两个地址相同。") :
    tell ? t("This bit catches the swap.", "这一位能发现错排。") :
      t("Different addresses, same bit.", "地址不同，这一位却相同。");
  return [
    showBits(t("Row-major", "普通行优先"), flat) + showBits(t("Tiled", "GPU 分块布局"), tile) +
    chips(chip(t("Constant test", "常数输入检出"), "0 / 512"),
      chip(t("This bit", "当前位检出"), count + " / 512"),
      chip(t("All nine", "九组总检出"), rows.filter(d => d[2] !== d[3]).length + " / 512", "good")),
    `<b class="${same || tell ? "good" : "bad"}">${status}</b> ` +
      t("Blue means scale 2 and dark means scale 1 at the selected bit. Try bit 0, then bit 2.",
        "选中位为蓝色时读到缩放值 2，深色时读到 1。试试第 0 位和第 2 位。")
  ];
}

function tensor({q0, q1}, rows) {
  const [, , a, b, c, d, e, f] = rows.find(x => x[0] === q0 && x[1] === q1);
  const winner = (l, r) => l === r ? t("Tie", "平局") : l > r ? "0" : "1";
  const change = winner(a, b) !== winner(e, f);
  return [
    title(`q = [${q0}, ${q1}] &nbsp; K = [[2, 5], [−3, 4]]`) +
    table([t("Computation", "计算"), "0", "1", t("Winner", "胜者")],
      [["q Kᵀ", a, b, winner(a,b)], [t("Swapped strides", "交换步长"), c, d, [winner(c,d), "good"]],
       ["q K", e, f, [winner(e,f), change ? "bad" : ""]]]) +
    bars([["q Kᵀ [0]", a], ["q Kᵀ [1]", b], ["q K [0]", e], ["q K [1]", f]]),
    change ? t("The two multiplications accept the same shape and pick different keys.",
      "两种乘法的形状都合法，胜出的键却不同。") :
      a === e && b === f ? t("Equal scores on this query. Try [1, 0] to expose the axis swap.",
        "这次查询的分数相同。试试 [1, 0]，看看轴交换带来的差异。") :
      t("The scores changed without changing the winner.", "分数改变了，但胜者未变。")
  ];
}

function floating({sign, tick}, rows) {
  const [, , code, rounded, error] = rows.find(x => x[0] === sign && x[1] === tick);
  const grid = [0,4,8,12,16,24,32,48];
  const show = x => (sign ? "−" : "") + x/8;
  const hit = grid.filter(v => Math.abs(tick-v) === error);
  const tickX = x => 26 + x * 8;
  const marks = grid.map(x => `<circle cx="${tickX(x)}" cy="55" r="${x === rounded ? 8 : 5}"
      fill="${x === rounded ? "#1355c6" : "#14213a"}"/>
    <text text-anchor="middle" x="${tickX(x)}" y="86">${x/8}</text>`).join("");
  const plot = `<svg viewBox="0 0 570 94" class="chart" role="img"
      aria-label="${t("Magnitude and nearest E2M1 value", "幅值与最近的 E2M1 值")}"
      fill="#14213a" font-family="monospace" font-size="15">
    <path d="M26 55 H540" stroke="#8490a6" stroke-width="2"/>
    <path d="M${tickX(tick)} 30 V55 H${tickX(rounded)}" stroke="#b4370c" stroke-width="3" fill="none"/>
    ${marks}<text text-anchor="middle" x="${tickX(tick)}" y="22" fill="#b4370c">${tick/8}</text>
  </svg>`;
  return [
    title(t("Magnitude on the E2M1 grid", "E2M1 幅值网格")) + plot +
    chips(chip(t("Before", "输入"), show(tick)), chip(t("After", "舍入后"), show(rounded), "good"),
      chip(t("Bits", "编码"), code.toString(2).padStart(4, "0"))) +
    caption(t("Absolute error", "绝对误差") + " = " + error + " / 8"),
    hit.length === 2 ? t("Midpoint. The code ending in 0 wins the tie.", "恰好处于中点，选择末位为 0 的编码。") :
    tick > 48 ? t("The magnitude saturates at 6.", "幅值饱和到 6。") :
    t("Compare 20 ticks with 21. Two consecutive ties at 2.5 keep the accumulator at 2.",
      "比较第 20 和 21 格。连续两次遇到中点 2.5，累加器都会停在 2。")
  ];
}

function attention({s, u, mask}, rows) {
  const [, , , peak, mass, moment, na, nm] = rows.find(r => r[0] === s && r[1] === u && r[2] === mask);
  const ratio = (x,y) => y ? +(x/y).toFixed(4) : "—";
  const differs = moment*na !== mass*nm;
  const left = t("Rebased", "对齐后"), right = t("Naive", "直接相加");
  return [
    title(t("Values 4 and −2 · common denominator scale 64", "词元取值 4 和 −2 · 公共定点因子 64")) +
    table([t("Merge", "合并"), t("Moment", "分子"), t("Mass", "分母"), t("Mean", "均值")], [
      [left, moment, mass, [ratio(moment,mass), mass ? "good" : ""]],
      [right, nm, na, [ratio(nm,na), differs ? "bad" : ""]]
    ]) + (mass ? bars([[left,moment/mass,ratio(moment,mass)],[right,nm/na,ratio(nm,na)]]) : "") +
    caption(t("Peak", "最大分数") + " = " + peak + t(" · means shown to four decimals", " · 均值最多显示四位小数")),
    !mass ? t("All tokens are masked. The ratio is undefined.", "没有有效词元，商未定义。") :
      differs ? t("Both chunks are correct alone. Their sums need a common scale.", "两个分块单独看都正确，合并时需要对齐尺度。") :
        t("The means agree here. Try both tokens with different scores.", "当前均值相同。让两个词元都有效，再设置不同分数。")
  ];
}

function compiler({x}, rows) {
  const [, src, shift, safe, nested] = rows.find(r => r[0] === x);
  const near = rows.filter(r => Math.abs(r[0] - x) <= 2);
  return [
    chips(chip(t("Source", "源除法"), src), chip(t("Shift", "直接右移"), shift, src !== shift ? "bad" : ""),
      chip(t("Lowered", "安全改写"), safe, "good")) +
    table(["x", "÷2", "x ≫ 1", t("With guard", "带修正")], near.map(([a,b,c,d]) =>
      [a === x ? "→ " + a : a, b, [c, b !== c ? "bad" : ""], [d, "good"]])) +
    caption(t("Nested expression", "嵌套表达式") + " · trunc((trunc(x / 2) − 2) / 2) = " + nested),
    src !== shift ? t("Negative and odd. Add one before shifting.", "输入为负奇数，右移前需要先加一。") :
      t("Here a direct shift agrees. A compiler needs a proof covering every allowed input.", "当前输入可以直接右移。编译器需要证明所有允许的输入都满足条件。")
  ];
}

function ring({n, stride, k}, rows) {
  const group = rows.filter(r => r[0] === n && r[1] === stride && r[2] === k);
  const expected = 2**n - 1;
  const ok = group.every(r => r[5] === expected);
  function xy(i) {
    const angle = i * 2 * Math.PI / n - Math.PI / 2;
    const radius = n > 1 ? 96 : 0;
    return [130 + radius*Math.cos(angle), 130 + radius*Math.sin(angle)];
  }
  const links = group.map(([, , , i]) => {
    const [x, y] = xy(i), [u, v] = xy((i + stride)%n);
    if (x === u && y === v) return "";
    const d = Math.hypot(x-u, y-v);
    const offset = t => [u + (x-u)*t/d, v + (y-v)*t/d].join(" ");
    return `<path d="M${offset(24)} L${offset(d-28)}" stroke="#6484be" stroke-width="2" marker-end="url(#tip)"/>`;
  }).join("");
  const nodes = group.map(([, , , i, , total]) => {
    const [x, y] = xy(i);
    return `<g transform="translate(${x} ${y})"><circle r="23" fill="${ok ? "#086b57" : "#14213a"}"/>
      <text y="-4" fill="#cbddff" font-size="11">r${i}</text>
      <text y="12" font-size="15" fill="white">${total}</text></g>`;
  }).join("");
  const graph = `<svg role="img" aria-label="${t("Ranks and local totals", "节点和总和")}" viewBox="0 0 260 260" text-anchor="middle" font-family="monospace">
    <defs><marker id="tip" markerWidth="5" markerHeight="6" refX="4" refY="3" orient="auto"><path d="M0 0 L5 3 L0 6 z" fill="#6484be"/></marker></defs>
    ${links}${nodes}</svg>`;
  return [
    title(t("Target at every rank", "每个节点的目标值") + " = " + expected) +
    `<div class="ring">${graph}${table([t("Rank","节点"), t("Token","本轮数据"), t("Total","总和")],
      group.map(([, , , i, token, total]) => [i, token, total]))}</div>` +
    caption(t("Each rank i receives from i + stride modulo n. The first token at rank i is 2ⁱ.", "节点 i 从 (i + 步长) mod n 接收数据。初始值为 2ⁱ。")),
    k < n-1 ? t("Another packet arrives in the next round.", "下一轮还会收到新的数据项。") :
    ok ? t("All ranks have the expected sum.", "所有节点都得到预期总和。") :
      t("These cycles never visit every rank. Try stride 1.", "这些环路无法覆盖全部节点。试试步长一。")
  ];
}

function diff({x, y}, rows) {
  const [, , g, bad, f, dx, dy, seed] = rows.find(r => r[0] === x && r[1] === y);
  return [
    title(t("First graph · x² + x", "第一张图 · x² + x")) +
    table([t("Leaf", "叶节点"), t("Add", "累加"), t("Overwrite", "覆盖")], [
      ["x · _", x, x], ["_ · x", 2*x, x], ["+ x", [g, "good"], [bad, g === bad ? "" : "bad"]]
    ]) +
    title(t("Second graph · xy + x²y", "第二张图 · xy + x²y")) +
    chips(chip("f(x,y)",f), chip("∂f/∂x",dx), chip("∂f/∂y",dy)) +
    caption("5 − 3 · ∂f/∂x = " + seed),
    g === bad ? t("At zero the omitted contributions vanish. Try a nonzero input.", "零点处被遗漏的贡献也为零，试试非零输入。") :
      t("The two product leaves share an input index. Preserve both contributions.", "乘法的两个叶节点引用同一个输入下标，必须保留二者的贡献。")
  ];
}

function cache({p0,p1,p2,owner,lane,spare}, rows) {
  const pages = [p0,p1,p2];
  const r = rows.find(d => [p0,p1,p2,owner,lane,spare].every((v,i) => v === d[i]));
  const accepted = r[6];
  const collision = pages.filter(p => p === pages[owner]).length > 1;
  const fields = pages.map((p,i) => {
    const after = i === owner && collision && accepted ? spare : p;
    const cell = j => [r[7+2*i+j], i === owner && j === lane && accepted ? "good" : ""];
    return [i === owner ? "→ " + i : i, p, after, cell(0), cell(1)];
  });
  return [
    title(t("Write 77 into owner","将 77 写入所有者") + " " + owner + t(", lane ","，位置 ") + lane) +
    table([t("Owner","所有者"), t("Old page","原页面"), t("New page","新页面"),"a","b"], fields) +
    caption(t("Pages 0, 1, 2 initially hold [10, 11], [12, 13], [14, 15]. A rejected write displays the original view.",
      "页面 0、1、2 的初值为 [10, 11]、[12, 13]、[14, 15]。拒绝写入时显示原视图。")),
    !accepted ? t("Rejected. Another owner still reads the proposed spare.", "拒绝写入。仍有其他所有者使用候选备用页。") :
    collision ? t("Copied. Redirect only the writing owner.", "先复制页面。只有写入者的映射改变。") :
      t("In place. The writer is the only owner of this page.", "原地写入。写入者独占此页。")
  ];
}

function plan() {
  return [
    lesson(t("GPU layout", "GPU 布局"), "LowerBound.lean",
      t("Each address has a distinct nine-bit label. Recovering the read at each cell requires at least nine fixed binary probes when arbitrary address maps are allowed.",
        "为每个地址分配唯一的九位标签。允许任意固定读址映射时，要在每个位置还原读址，至少需要九组固定的二值输入。"),
      {row:1, col:0, bit:2}, [
        ["row",t("Row","行"),0,127], ["col",t("Column","列"),0,3], ["bit",t("Probe bit","测试位"),0,8]
      ], gpu),
    lesson(t("Tensor views", "张量视图"), "AttentionScore.lean",
      t("Swapping the dimensions and strides implements transpose for every matrix view. For a square matrix the scores agree for all queries exactly when the matrix is symmetric.",
        "对任意矩阵视图，交换维度和步长实现转置。对方阵，两种乘法对所有查询给出相同分数，当且仅当矩阵对称。"),
      {q0:1, q1:0}, [["q0","q₀",-4,4], ["q1","q₁",-4,4]], tensor),
    lesson(t("FP4 rounding", "FP4 舍入"), "E2M1.lean",
      t("Every eighth-step input rounds to a nearest magnitude, with even codes preferred at ties. Try 20 ticks (2.5) and 24 ticks (3) to compare adding halves individually and together.",
        "对任意八分之一格输入，输出都是最近的幅值。中点取偶数编码。比较 20 格和 24 格，观察两次单加 0.5 与一次加 1 的区别。"),
      {sign:0, tick:20}, [["sign",t("Sign bit","符号位"),0,1], ["tick",t("Ticks of ⅛","格数（⅛）"),0,64]], floating),
    lesson(t("Online attention", "在线注意力"), "Online.lean",
      t("With exact power-of-two weights, aligning peaks preserves the weighted mean for every grouping of a token sequence. The mask selects neither token (0), the left (1), the right (2) or both (3).",
        "使用精确的二次幂权重时，只要按峰值对齐，同一序列的任意树形分组都给出相同结果。掩码 0、1、2、3 分别表示全遮住、保留左侧、保留右侧、保留两者。"),
      {s:0, u:2, mask:3}, [
        ["s",t("Left score","左侧分数"),0,6], ["u",t("Right score","右侧分数"),0,6], ["mask",t("Mask","掩码"),0,3]
      ], attention),
    lesson(t("Compiler passes", "编译优化"), "Half.lean",
      t("The shift is exact for nonnegative or even inputs. A recursive compiler uses sign and parity analysis to prove when it can omit the correction over unbounded integers.",
        "非负数或偶数可直接右移。递归编译器分析符号和奇偶性，在无界整数上证明何时可以省去修正。"),
      {x:-3}, [["x",t("Signed input","带符号输入"),-128,128]], compiler),
    lesson(t("Ring all-reduce", "环形全归约"), "Ring.lean",
      t("For any positive ring size n and arbitrary integer data, stride 1 visits every contributor once after n − 1 rounds. Change the stride or stop early to test the assumptions.",
        "对任意正节点数 n 及整数输入，步长为 1 时，经过 n − 1 轮，每个节点的数据恰好计入一次。更换步长或提前停止，测试这些条件。"),
      {n:4, stride:2, k:3}, [
        ["n",t("Rank count","节点数"),1,8], ["stride",t("Stride","步长"),0,3], ["k",t("Rounds","轮数"),0,7]
      ], ring),
    lesson(t("Autodiff", "自动微分"), "Reverse.lean",
      t("For polynomial expressions, reverse accumulation gives the exact linear coefficient with arbitrary seed and initial gradient. The second graph starts with 5 at x and uses seed −3.",
        "对多项式表达式，任意种子和初始梯度下的反向累加都满足一次项公式。第二张图在 x 处的初始梯度为 5，种子为 −3。"),
      {x:3, y:1}, [["x","x",-6,6], ["y","y",-6,6]], diff),
    lesson(t("KV page sharing", "KV 页面共享"), "Pages.lean",
      t("Every accepted sequential write history matches logical updates to a private store. Change the page map to compare a shared page, an occupied spare and a single owner.",
        "任意被接受的顺序写入历史都等价于更新各自独立的逻辑存储。调整页面映射，比较共享页、备用页已占用和独占页三种情况。"),
      {p0:0, p1:0, p2:2, owner:0, lane:1, spare:1}, [
        ...[0,1,2].map(i => ["p" + i, t("Page of " + i,"所有者 " + i + " 的页"),0,2]),
        ["owner",t("Writer","写入者"),0,2], ["lane",t("Lane","位置"),0,1], ["spare",t("Spare","备用页"),0,2]
      ], cache)
  ];
}

function refresh(lesson) {
  if ("k" in state) {
    el("in-k").max = state.n - 1;
    state.k = Math.min(state.k, state.n - 1);
  }
  for (const [key] of lesson.controls) {
    el("out-" + key).value = state[key];
    el("in-" + key).value = state[key];
  }
  const [figure, summary] = lesson.draw(state, samples[active].rows);
  el("figure").innerHTML = figure;
  el("summary").innerHTML = summary;
}

function start() {
  const [slug, language] = location.hash.slice(1).split("/");
  zh = language === "zh";
  const lessons = plan();
  const id = Math.max(0, samples.findIndex(item => item.name === slug));
  const entry = samples[id], lesson = lessons[id];
  const route = i => "#" + samples[i].name + (zh ? "/zh" : "");
  if (active !== id) {
    active = id;
    state = {...lesson.initial};
    window.scrollTo(0,0);
  }
  document.documentElement.lang = t("en", "zh-CN");
  document.title = entry.name + " · Lean Factory Academy";
  el("language").textContent = t("中文", "English");
  el("language").onclick = () => {location.hash = "#" + entry.name + t("/zh", "");};
  el("contents").textContent = t("Experiments", "实验目录");
  el("choose").textContent = t("Explore", "选择实验");
  el("lessons").innerHTML = lessons.map((l,i) =>
    `<a href="${route(i)}" ${i === id ? 'aria-current="page"' : ""}><span>${pad(i+1)}</span>${l.name}</a>`
  ).join("");
  el("mobile-picker").innerHTML = lessons.map((l,i) =>
    `<option value="${i}">${pad(i+1)} · ${l.name}</option>`
  ).join("");
  el("mobile-picker").value = id;
  el("mobile-picker").onchange = e => {location.hash = route(+e.target.value);};
  el("scope").textContent = t(
    "Follow recorded Lean evaluations offline. Open the source to see why the result holds beyond these examples.",
    "离线浏览 Lean 求值记录。打开章节源码，看看证明如何覆盖样例之外的输入。");
  el("position").textContent = pad(id+1) + " / " + pad(lessons.length) + "  ·  " + entry.name +
    "  ·  " + entry.rows.length + t(" rows", " 条记录");
  el("question").textContent = zh ? entry.questionZh : entry.question;
  el("parameters").textContent = t("Try an input", "调整输入");
  el("reset").textContent = t("Reset", "重置");
  el("reset").onclick = () => {
    state = {...lesson.initial};
    refresh(lesson);
  };
  el("inputs").innerHTML = lesson.controls.map(([key, label, min, max]) =>
    `<div><div class="row"><label for="in-${key}">${label}</label><output id="out-${key}" for="in-${key}"></output></div>
    <input type="range" id="in-${key}" min="${min}" max="${max}"></div>`
  ).join("");
  for (const [key] of lesson.controls) {
    el("in-" + key).oninput = e => {state[key] = e.target.valueAsNumber; refresh(lesson);};
  }
  el("proof-label").textContent = t("What the proof covers", "证明覆盖范围");
  el("scope-note").textContent = lesson.note;
  el("proof").href = entry.name + "/" + lesson.proof;
  el("proof").textContent = t("Lean source ↗", "Lean 源码 ↗");
  el("guide").href = entry.name + t("/README.md", "/README.zh-CN.md");
  el("guide").textContent = t("Exercise & guide ↗", "练习与导读 ↗");
  el("command").textContent = "lake exe academy " + entry.name + " --samples";
  const next = (id + 1) % lessons.length;
  el("next").href = route(next);
  el("next").textContent = lessons[next].name + " →";
  refresh(lesson);
}

window.addEventListener("hashchange", start);
start();
