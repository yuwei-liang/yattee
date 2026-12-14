// Yattee Y: UX board for the 我的 tab (2026-12-11). Regenerate:
//   node ~/.claude/tools/excalidraw/bin/excalidraw.mjs build docs/ux/mine-tab.mjs docs/ux/mine-tab.excalidraw
export default ({ Scene, STROKE, FILL, FONT }) => {
  const s = new Scene({ name: "mine-tab" });
  const G = STROKE.grey;

  // ---------- helpers ----------
  const phone = (x, title) => s.frame({ x, y: 0, w: 390, h: 844, name: title });
  const listRow = (f, x, y, w, h, label) =>
    s.box({ x, y, w, h, label, fill: "#ffffff", textAlign: "left", fontSize: 16, frame: f });
  const header = (f, x, y, t) => s.text({ x, y, text: t, size: 14, color: G, frame: f });
  const card = (f, x, y, w, meta) => {
    s.box({ x, y, w, h: Math.round(w * 9 / 16), label: "thumbnail", fill: FILL.grey, fontSize: 12, frame: f });
    s.box({ x, y: y + Math.round(w * 9 / 16) - 4, w: Math.round(w * 0.6), h: 4, fill: "#e03131", stroke: "#e03131", fillStyle: "solid", frame: f });
    s.text({ x, y: y + Math.round(w * 9 / 16) + 6, text: "标题两行…", size: 13, frame: f });
    s.text({ x, y: y + Math.round(w * 9 / 16) + 26, text: meta, size: 12, color: G, frame: f });
  };
  const tile = (f, x, y, w, h, label) =>
    s.box({ x, y, w, h, label, fill: FILL.blue, textAlign: "left", fontSize: 16, frame: f });

  // ---------- 1. current ----------
  const a = phone(0, "1. 现在：我的（iPhone）");
  s.text({ x: 20, y: 40, text: "我的", size: 30, frame: a });
  header(a, 20, 90, "看过和存下的");
  ["▶ 继续观看", "◷ 历史", "🔖 书签", "☰ 播放列表", "↓ 下载", "👥 订阅的频道"].forEach((t, i) =>
    listRow(a, 20, 112 + i * 44, 350, 44, t));
  header(a, 20, 390, "工具");
  ["文字稿", "unspin"].forEach((t, i) => listRow(a, 20, 412 + i * 44, 350, 44, t));
  ["发日志给 Claude", "设置", "视频源"].forEach((t, i) => listRow(a, 20, 520 + i * 44, 350, 44, t));
  s.box({ x: 0, y: 780, w: 390, h: 64, label: "推荐   ·   我的   ·   搜索", fill: FILL.grey, frame: a });
  s.text({ x: 20, y: 680, w: 350, size: 14, color: STROKE.red, frame: a,
    text: "问题：历史要点两下才到；11 行一样高一样密，扫不出重点；看过什么、在哪看的，这一页看不到。" });

  // ---------- 2. proposed iPhone ----------
  const B = 450;
  const b = phone(B, "2. 提案：我的（iPhone）");
  s.text({ x: B + 20, y: 40, text: "我的", size: 30, frame: b });
  header(b, B + 20, 92, "最近看过");
  s.text({ x: B + 280, y: 92, text: "全部历史 ›", size: 14, color: STROKE.blue, frame: b });
  card(b, B + 20, 116, 170, "iPhone · 14:32");
  card(b, B + 202, 116, 170, "Apple TV · 昨天 21:10");
  s.text({ x: B + 376, y: 150, text: "→", size: 18, color: G, frame: b });
  header(b, B + 20, 272, "看过和存下的");
  const T = [["▶ 继续观看   3", "◷ 历史   128"], ["🔖 书签   23", "☰ 播放列表   4"], ["↓ 下载   7", "👥 频道   40"]];
  T.forEach((r, i) => r.forEach((t, j) => tile(b, B + 20 + j * 181, 296 + i * 100, 169, 88, t)));
  header(b, B + 20, 600, "工具");
  ["文字稿            1 进行中", "unspin"].forEach((t, i) => listRow(b, B + 20, 622 + i * 56, 350, 56, t));
  s.box({ x: B + 0, y: 780, w: 390, h: 64, label: "推荐   ·   我的   ·   搜索", fill: FILL.grey, frame: b });
  s.text({ x: B + 20, y: 740, text: "↓ 下面：发日志 / 设置 / 视频源（行高 56）", size: 13, color: G, frame: b });

  // ---------- 3. Mac ----------
  const m = s.frame({ x: 900, y: 0, w: 1100, h: 700, name: "3. 提案：Mac（侧边栏 + 三列）" });
  s.box({ x: 900, y: 0, w: 220, h: 700, fill: FILL.grey, frame: m });
  ["🔍 搜索", "✦ 推荐", "◉ 我的"].forEach((t, i) =>
    s.box({ x: 912, y: 40 + i * 48, w: 196, h: 40, label: t, textAlign: "left", fontSize: 16,
      fill: i === 2 ? FILL.blue : "#ffffff", frame: m }));
  s.text({ x: 1150, y: 30, text: "我的", size: 28, frame: m });
  header(m, 1150, 84, "最近看过");
  s.text({ x: 1870, y: 84, text: "全部历史 ›", size: 14, color: STROKE.blue, frame: m });
  [0, 1, 2].forEach(i => card(m, 1150 + i * 234, 108, 220, ["Mac · 14:32", "iPhone · 11:05", "Apple TV · 昨天"][i]));
  header(m, 1150, 300, "看过和存下的");
  const TM = ["▶ 继续观看   3", "◷ 历史   128", "🔖 书签   23", "☰ 播放列表   4", "↓ 下载   7", "👥 频道   40"];
  TM.forEach((t, i) => tile(m, 1150 + (i % 3) * 270, 324 + Math.floor(i / 3) * 100, 256, 88, t));
  header(m, 1150, 540, "工具 · 设置（宽松列表）");
  ["文字稿", "unspin", "设置"].forEach((t, i) => listRow(m, 1150, 562 + i * 44, 790, 44, t));

  // ---------- 4. Apple TV ----------
  const t = s.frame({ x: 900, y: 760, w: 1100, h: 620, name: "4. 提案：Apple TV（遥控器焦点）" });
  s.box({ x: 1300, y: 780, w: 300, h: 44, label: "推荐   我的   搜索", fill: FILL.grey, frame: t });
  header(t, 940, 850, "最近看过（左右滑，焦点放大）");
  [0, 1, 2].forEach(i => card(t, 940 + i * 340, 876, 320, ["Apple TV · 21:10", "Mac · 14:32", "iPhone · 11:05"][i]));
  s.box({ x: 934, y: 870, w: 332, h: 192, fill: "transparent", stroke: STROKE.blue, frame: t });
  header(t, 940, 1110, "看过和存下的（三列方格，↓ 进入）");
  ["▶ 继续观看", "◷ 历史", "🔖 书签", "☰ 播放列表", "👥 频道"].forEach((x, i) =>
    tile(t, 940 + (i % 3) * 340, 1134 + Math.floor(i / 3) * 110, 320, 96, x));

  // ---------- 5. flow ----------
  const fl = s.frame({ x: 0, y: 920, w: 840, h: 460, name: "5. 流程：从「我的」出去" });
  const mine = s.box({ x: 30, y: 1110, w: 150, h: 70, label: "我的", fill: FILL.blue, frame: fl });
  const recent = s.box({ x: 260, y: 970, w: 200, h: 70, label: "最近看过 卡片", fill: FILL.yellow, frame: fl });
  const all = s.box({ x: 260, y: 1110, w: 200, h: 70, label: "全部历史 ›", fill: FILL.yellow, frame: fl });
  const tl = s.box({ x: 260, y: 1250, w: 200, h: 70, label: "方格（书签…）", fill: FILL.yellow, frame: fl });
  const player = s.box({ x: 580, y: 970, w: 220, h: 70, label: "播放器（接着看）", fill: FILL.green, frame: fl });
  const hist = s.box({ x: 580, y: 1110, w: 220, h: 70, label: "历史：今天 / 昨天 / 日期", fill: FILL.green, frame: fl });
  const page = s.box({ x: 580, y: 1250, w: 220, h: 70, label: "对应页面（一层）", fill: FILL.green, frame: fl });
  s.arrow({ from: mine, to: recent, frame: fl }); s.arrow({ from: mine, to: all, frame: fl }); s.arrow({ from: mine, to: tl, frame: fl });
  s.arrow({ from: recent, to: player, label: "1 次点击", frame: fl });
  s.arrow({ from: all, to: hist, label: "1 次点击", frame: fl });
  s.arrow({ from: tl, to: page, label: "1 次点击", frame: fl });
  s.text({ x: 30, y: 1340, w: 780, size: 13, color: STROKE.red, frame: fl,
    text: "已修：方格原来是同一行里的多个 NavigationLink，一次点击会把几个页面都推进去（历史→频道→下载）。现在每格是独立按钮。" });

  // ---------- 6. open questions ----------
  const q = s.frame({ x: 2060, y: 0, w: 420, h: 520, name: "6. 待你决定" });
  s.text({ x: 2080, y: 40, w: 380, size: 15, frame: q, text:
    "1. 最近看过：10 个够吗？看完的也放进来，还是只放没看完的？\n\n" +
    "2. 方格数字：继续观看 / 历史 / 书签 显示数量有用吗，还是只要图标+名字？\n\n" +
    "3. 发日志给 Claude：放在设置旁边，还是挪进设置里？\n\n" +
    "4. 推荐页要不要也放一排「继续观看」？那样我的页的继续观看方格就可以去掉。\n\n" +
    "在画布上任意位置加一个文本框写意见，保存后我能读到。" });
  return s.toJSON();
};
