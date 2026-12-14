// Yattee Y: UX board for the 推荐 page redesign (2026-12-13). Regenerate:
//   node ~/.claude/tools/excalidraw/bin/excalidraw.mjs build docs/ux/recommended.mjs docs/ux/recommended.excalidraw
export default ({ Scene, STROKE, FILL }) => {
  const s = new Scene({ name: "recommended" });
  const G = STROKE.grey;
  const t = (f, x, y, text, size = 14, color) => s.text({ x, y, text, size, color, frame: f });
  const thumb = (f, x, y, w, meta, why) => {
    const h = Math.round(w * 9 / 16);
    s.box({ x, y, w, h, label: "thumbnail", fill: FILL.grey, fontSize: 11, frame: f });
    t(f, x, y + h + 4, "标题两行…", 12);
    t(f, x, y + h + 20, meta, 11, G);
    if (why) s.text({ x, y: y + h + 36, w, text: why, size: 11, color: STROKE.violet, frame: f });
  };
  const row = (f, x, y, title, reason, cards, w = 150, n = 2) => {
    t(f, x, y, title, 17);
    t(f, x + 260, y + 2, "全部 ›", 13, STROKE.blue);
    if (reason) t(f, x, y + 22, reason, 12, G);
    if (n === 2) t(f, x + 2 * (w + 12), y + 80, "→", 18, G);
    for (let i = 0; i < n; i++) thumb(f, x + i * (w + 12), y + 44, w, cards[i % cards.length][0], cards[i % cards.length][1]);
  };

  // ---------- 1. current ----------
  const a = s.frame({ x: 0, y: 0, w: 390, h: 844, name: "1. 现在：推荐（iPhone）" });
  t(a, 20, 40, "推荐", 30);
  s.box({ x: 20, y: 86, w: 350, h: 32, label: "精选 | 背景音乐 | 学点东西 | 故事", fill: FILL.grey, fontSize: 13, frame: a });
  t(a, 20, 130, "Claude 为你挑的 56 条", 13, G);
  for (let i = 0; i < 3; i++) s.box({ x: 20, y: 156 + i * 190, w: 350, h: 176, label: "视频卡片 " + (i + 1), fill: "#ffffff", frame: a });
  t(a, 20, 730, "… 往下还有 50 多条", 13, G);
  s.box({ x: 290, y: 770, w: 80, h: 30, label: "说一句", fill: FILL.grey, fontSize: 12, frame: a });
  s.text({ x: 20, y: 806, w: 350, size: 12, color: STROKE.red, frame: a,
    text: "问题：一长串扫不出重点；四个标签分法不对；说一句、反馈藏得深。" });

  // ---------- 2. proposed iPhone ----------
  const B = 450;
  const b = s.frame({ x: B, y: 0, w: 390, h: 1180, name: "2. 提案：推荐（iPhone，按话题分排，整页往下滚）" });
  t(b, B + 20, 40, "推荐", 30);
  s.box({ x: B + 20, y: 86, w: 350, h: 40, label: "💬 想看点什么？跟 Claude 说一句…", fill: FILL.yellow, textAlign: "left", fontSize: 14, frame: b });
  s.box({ x: B + 20, y: 134, w: 230, h: 26, label: "美国政治和权力内幕 · 长期 ✕", fill: FILL.violet, fontSize: 11, frame: b });
  t(b, B + 20, 166, "↳ 前面放了 4 部 Frontline", 11, STROKE.violet);
  row(b, B + 20, 196, "🇺🇸 美国政治 · 你刚说想看", "Frontline 长纪录片和圈内人访谈，左右都有",
    [["PBS Frontline · 1:54:00", "讲两位候选人怎么一路走上来"], ["The Rest Is Politics · 48:00", "前白宫通讯主任聊幕僚斗争"]]);
  row(b, B + 20, 446, "📖 故事", "你最近常看完的那种长叙事",
    [["二爷故事 · 32:00", "接着上次那条往下讲"], ["Johnny Harris · 21:00", ""]]);
  row(b, B + 20, 676, "🔬 学点东西", "",
    [["Veritasium · 18:00", ""], ["CGP Grey · 9:00", ""]]);
  t(b, B + 20, 880, "🎵 背景音乐（一行窄卡，放最后）", 15);
  for (let i = 0; i < 4; i++) s.box({ x: B + 20 + i * 88, y: 906, w: 80, h: 80, label: "♪", fill: FILL.grey, frame: b });
  s.box({ x: B + 20, y: 1010, w: 350, h: 40, label: "↻ 让 Claude 换一批", fill: "#ffffff", fontSize: 14, frame: b });
  s.box({ x: B, y: 1116, w: 390, h: 64, label: "推荐   ·   我的   ·   搜索", fill: FILL.grey, frame: b });

  // ---------- 3. feedback ----------
  const c = s.frame({ x: 900, y: 0, w: 560, h: 520, name: "3. 反馈：长按卡片 / 排头菜单" });
  s.box({ x: 920, y: 40, w: 200, h: 112, label: "thumbnail（长按）", fill: FILL.grey, fontSize: 12, frame: c });
  const menu = s.box({ x: 1160, y: 30, w: 270, h: 200, fill: "#ffffff", frame: c,
    label: "不感兴趣 ›\n   看过了 / 没兴趣 / 太长 / 标题党\n多来点这种\n稍后看\n为什么推荐这条？", textAlign: "left", fontSize: 14 });
  const card = s.box({ x: 1120, y: 90, w: 1, h: 1, fill: "transparent", stroke: "transparent", frame: c });
  s.arrow({ from: card, to: menu, frame: c });
  t(c, 920, 260, "排头「全部 ›」旁的 ⋯ ：", 15);
  s.box({ x: 920, y: 290, w: 300, h: 110, fill: "#ffffff", frame: c, textAlign: "left", fontSize: 14,
    label: "这个话题多一点\n这个话题少一点\n这周别再推这个话题" });
  s.text({ x: 920, y: 420, w: 520, size: 13, color: G, frame: c,
    text: "每个选择都会变成一句「说一句」交给 Claude，下次重挑时生效，结果写在顶部的紫色小字里。" });

  // ---------- 4. Mac ----------
  const m = s.frame({ x: 900, y: 580, w: 1100, h: 600, name: "4. 提案：Mac / Apple TV（同样的排，卡片更大）" });
  s.box({ x: 900, y: 580, w: 200, h: 600, fill: FILL.grey, frame: m });
  ["🔍 搜索", "✦ 推荐", "◉ 我的"].forEach((x, i) => s.box({ x: 912, y: 620 + i * 48, w: 176, h: 40, label: x, textAlign: "left", fontSize: 15, fill: i === 1 ? FILL.blue : "#ffffff", frame: m }));
  t(m, 1130, 610, "推荐", 28);
  s.box({ x: 1300, y: 612, w: 520, h: 36, label: "💬 想看点什么？跟 Claude 说一句…", fill: FILL.yellow, textAlign: "left", fontSize: 14, frame: m });
  row(m, 1130, 680, "🇺🇸 美国政治 · 你刚说想看", "Frontline 长纪录片和圈内人访谈，左右都有",
    [["PBS Frontline · 1:54:00", "讲两位候选人怎么一路走上来"], ["Pod Save America · 1:02:00", "偏左"], ["The Dispatch · 40:00", "偏右"]], 200, 4);
  row(m, 1130, 920, "📖 故事", "你最近常看完的那种长叙事",
    [["二爷故事 · 32:00", ""], ["Johnny Harris · 21:00", ""]], 200, 4);

  // ---------- 5. questions ----------
  const q = s.frame({ x: 2060, y: 0, w: 420, h: 480, name: "5. 待你决定" });
  s.text({ x: 2080, y: 40, w: 380, size: 15, frame: q, text:
    "1. 每排放几条？iPhone 一屏看到 2 条多一点、Mac 4 条，横滑看更多，「全部 ›」看这个话题全部。\n\n" +
    "2. 话题由 Claude 每次自己定（可能 5–8 排），还是固定几排？\n\n" +
    "3. 推荐理由（紫色小字）每张卡都显示，还是只在排头写一句？\n\n" +
    "4. 背景音乐放最后一排可以吗？\n\n" +
    "在画布上任意位置加文本框写意见，保存后我能读到。" });
  return s.toJSON();
};
