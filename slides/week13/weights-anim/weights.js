function (el, d) {
  // Every respondent as a square. Squares are grouped by vote (Clinton, then
  // everyone else, then Trump) and packed left to right in rows ("shelves").
  // A square's area is proportional to its weight, so each color's share of
  // the inked area is its weighted share of the vote, which the bar on top
  // also shows.
  //   stage 0   unweighted: every square the same size
  //   1         raked to the targets: squares grow or shrink with their weight
  //   2         times the probability of voting: the likely voter estimate
  // Data (one entry per respondent, already sorted by group and weight):
  // d.grp (0 Clinton, 1 other or undecided, 2 Trump), d.vote, d.gender, d.age,
  // d.race, d.party, d.region, d.educ, d.ts (turnout score), d.likely (0/1),
  // d.w (one array of weights per stage, each with mean 1), d.label (one per
  // stage), d.truth (actual Clinton - Trump margin). One stage per .wt-step
  // fragment; stepping backwards runs the transition in reverse. Hover over a
  // square for that respondent's profile.
  var NS = 'http://www.w3.org/2000/svg';
  var W = 1000, H = 580;
  var BLUE = '#0479a8', RED = '#c5050c', GREY = '#b9b9b9', INK = '#333333', BG = '#f7f7f7';
  var COL = [BLUE, GREY, RED];
  var BAR_Y = 34, BAR_H = 36;                 // the vote share bar
  var GX = 0, GY = 84, GW = W, GH = H - GY;   // the area the squares fill
  var GAP = 0.12;                             // share of each slot left empty
  var n = d.grp.length, S = d.w.length, DUR = 1800;

  function mk(tag, attrs, parent) {
    var e = document.createElementNS(NS, tag);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function clamp(t) { return t < 0 ? 0 : t > 1 ? 1 : t; }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function ease(t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; }
  function pm(x) { return (x >= 0 ? 'Clinton +' : 'Trump +') + Math.abs(x).toFixed(1); }

  // ---- Layout: shelf packing with side proportional to sqrt(weight) ---------
  // The largest scale at which every row fits inside the grid area, found by
  // bisection. Rows are centered horizontally
  function pack(w, c) {
    var x = 0, y = 0, rowH = 0, rows = [], row = [], pos = new Array(n);
    for (var i = 0; i < n; i++) {
      var s = c * Math.sqrt(w[i]);
      if (x + s > GW && row.length) { rows.push({ items: row, w: x, y: y }); y += rowH; x = 0; rowH = 0; row = []; }
      pos[i] = { x: x, y: y, s: s };
      row.push(i); x += s; rowH = Math.max(rowH, s);
    }
    rows.push({ items: row, w: x, y: y });
    return { pos: pos, rows: rows, h: y + rowH };
  }
  function layout(w) {
    var lo = 0, hi = 200, best = null;
    for (var it = 0; it < 40; it++) {
      var c = (lo + hi) / 2, p = pack(w, c);
      if (p.h <= GH) { lo = c; best = p; } else hi = c;
    }
    best.rows.forEach(function (r) {
      var off = (GW - r.w) / 2;
      r.items.forEach(function (i) { best.pos[i].x += off; });
    });
    var top = (GH - best.h) / 2;
    return best.pos.map(function (p) { return { x: GX + p.x, y: GY + top + p.y, s: p.s }; });
  }
  var LAY = d.w.map(layout);

  // Weighted shares and the Clinton - Trump margin under weights w
  function shares(w) {
    var t = [0, 0, 0], tot = 0;
    for (var i = 0; i < n; i++) { t[d.grp[i]] += w[i]; tot += w[i]; }
    return t.map(function (v) { return v / tot; });
  }

  // ---- Drawing ---------------------------------------------------------------
  var svg = mk('svg', { viewBox: '0 0 ' + W + ' ' + H, role: 'img',
                        'aria-label': 'Each respondent as a square, sized by their survey weight',
                        style: 'width: 100%; height: auto; max-height: 560px; display: block; margin: 0 auto; overflow: visible; font-family: inherit;' }, el);
  var stageTxt = mk('text', { x: 0, y: 22, 'font-size': 20, fill: INK }, svg);
  var marginTxt = mk('text', { x: W, y: 22, 'font-size': 20, 'font-weight': 700, fill: INK, 'text-anchor': 'end' }, svg);
  var truthTxt = mk('tspan', { 'font-weight': 400, fill: '#777' }, null);

  var barC = mk('rect', { y: BAR_Y, height: BAR_H, fill: BLUE }, svg);
  var barO = mk('rect', { y: BAR_Y, height: BAR_H, fill: GREY }, svg);
  var barT = mk('rect', { y: BAR_Y, height: BAR_H, fill: RED }, svg);
  var lab = { 'font-size': 17, 'font-weight': 600, y: BAR_Y + BAR_H / 2 + 6 };
  var labC = mk('text', Object.assign({ fill: '#fff' }, lab), svg);
  var labO = mk('text', Object.assign({ fill: INK, 'text-anchor': 'middle' }, lab), svg);
  var labT = mk('text', Object.assign({ fill: '#fff', 'text-anchor': 'end' }, lab), svg);

  var gUnits = mk('g', {}, svg);
  var rects = [];
  for (var i = 0; i < n; i++) rects.push(mk('rect', { fill: COL[d.grp[i]] }, gUnits));

  // Tooltip, drawn in SVG coordinates so reveal's slide scaling doesn't matter
  var tip = mk('g', { 'pointer-events': 'none', visibility: 'hidden' }, svg);
  var tipBox = mk('rect', { rx: 4, fill: '#fff', stroke: '#999', 'stroke-width': 1, width: 290 }, tip);
  var tipTxt = mk('text', { 'font-size': 18, fill: INK }, tip);
  var hl = mk('rect', { fill: 'none', stroke: INK, 'stroke-width': 2.5, 'pointer-events': 'none', visibility: 'hidden' }, svg);

  var cur = 0, curW = d.w[0], curPos = LAY[0], hover = -1;

  function render(pos, w, stageA, stageB, e) {
    for (var i = 0; i < n; i++) {
      var p = pos[i], g = p.s * GAP / 2;
      rects[i].setAttribute('x', p.x + g);
      rects[i].setAttribute('y', p.y + g);
      rects[i].setAttribute('width', Math.max(0, p.s - 2 * g));
      rects[i].setAttribute('height', Math.max(0, p.s - 2 * g));
    }
    var sh = shares(w), xC = sh[0] * W, xT = (1 - sh[2]) * W;
    barC.setAttribute('x', 0); barC.setAttribute('width', xC);
    barO.setAttribute('x', xC); barO.setAttribute('width', Math.max(0, xT - xC));
    barT.setAttribute('x', xT); barT.setAttribute('width', W - xT);
    labC.setAttribute('x', 10); labC.textContent = 'Clinton ' + (100 * sh[0]).toFixed(1) + '%';
    labT.setAttribute('x', W - 10); labT.textContent = 'Trump ' + (100 * sh[2]).toFixed(1) + '%';
    labO.setAttribute('x', (xC + xT) / 2); labO.textContent = 'Other ' + (100 * sh[1]).toFixed(0) + '%';
    marginTxt.textContent = pm(100 * (sh[0] - sh[2]));
    var last = S - 1, tOn = stageA === stageB ? +(stageA === last) : stageB === last ? e : stageA === last ? 1 - e : 0;
    if (tOn > 0) {
      truthTxt.textContent = '   (actual result: ' + pm(d.truth) + ')';
      truthTxt.setAttribute('fill-opacity', tOn);
      marginTxt.appendChild(truthTxt);
    }
    var lbl = e < 0.5 ? d.label[stageA] : d.label[stageB];
    stageTxt.textContent = lbl;
    stageTxt.setAttribute('fill-opacity', Math.abs(1 - 2 * e) * 0.6 + 0.4);
    if (hover >= 0) placeHL(hover, pos);
  }

  function placeHL(i, pos) {
    var p = pos[i];
    hl.setAttribute('x', p.x); hl.setAttribute('y', p.y);
    hl.setAttribute('width', Math.max(4, p.s)); hl.setAttribute('height', Math.max(4, p.s));
  }

  function showTip(i) {
    hover = i;
    var lines = [
      [d.vote[i] === 'Clinton' || d.vote[i] === 'Trump' ? d.vote[i] + ' voter' : 'Vote: ' + d.vote[i], true],
      [d.gender[i] + ', age ' + d.age[i] + ', ' + d.race[i]],
      ['Registered ' + (d.party[i] === 'Other' ? 'with no major party' : d.party[i])],
      ['Region: ' + d.region[i]],
      ['Education: ' + d.educ[i]],
      ['Turnout score ' + d.ts[i].toFixed(2) + (d.likely[i] ? '; says likely to vote' : '; not a self-reported likely voter')],
      ['Weight: ' + curW[i].toFixed(2) + ' (average 1)', true]
    ];
    while (tipTxt.firstChild) tipTxt.removeChild(tipTxt.firstChild);
    lines.forEach(function (l, k) {
      var t = mk('tspan', { x: 10, dy: k === 0 ? 0 : 23 }, tipTxt);
      if (l[1]) t.setAttribute('font-weight', 700);
      t.textContent = l[0];
    });
    var bw = 10;
    tip.setAttribute('visibility', 'visible');
    for (var c = tipTxt.firstChild; c; c = c.nextSibling) bw = Math.max(bw, c.getComputedTextLength() + 20);
    var bh = 23 * lines.length + 14;
    tipBox.setAttribute('width', bw); tipBox.setAttribute('height', bh);
    var p = curPos[i], x = p.x + p.s + 10, y = p.y - 10;
    if (x + bw > W) x = p.x - bw - 10;
    if (x < 0) x = 0;
    y = Math.max(0, Math.min(H - bh, y));
    tip.setAttribute('transform', 'translate(' + x + ',' + y + ')');
    tipBox.setAttribute('x', 0); tipBox.setAttribute('y', 0);
    tipTxt.setAttribute('y', 26);
    placeHL(i, curPos);
    hl.setAttribute('visibility', 'visible');
  }
  function hideTip() {
    hover = -1;
    tip.setAttribute('visibility', 'hidden');
    hl.setAttribute('visibility', 'hidden');
  }
  rects.forEach(function (r, i) {
    r.addEventListener('mouseenter', function () { showTip(i); });
    r.addEventListener('mouseleave', hideTip);
  });

  // ---- Stepping (stage = visible .wt-step fragments) ------------------------
  var raf = null, shown = -1;
  function goTo(s, animate) {
    s = Math.max(0, Math.min(S - 1, s));
    if (raf) { cancelAnimationFrame(raf); raf = null; }
    if (s === shown && !animate) return;
    var prev = shown < 0 ? s : shown;
    shown = s;
    hideTip();
    if (!animate || prev === s || Math.abs(s - prev) !== 1) {
      cur = s; curW = d.w[s]; curPos = LAY[s];
      render(LAY[s], d.w[s], s, s, 0);
      return;
    }
    var A = LAY[prev], B = LAY[s], wA = d.w[prev], wB = d.w[s], t0 = null;
    var pos = new Array(n), w = new Array(n);
    raf = requestAnimationFrame(function frame(now) {
      if (t0 === null) t0 = now;
      var f = Math.min(1, (now - t0) / DUR), e = ease(f);
      for (var i = 0; i < n; i++) {
        // squares start moving in order, so the change sweeps across the grid
        var ei = ease(clamp((f - 0.35 * i / (n - 1)) / 0.65));
        pos[i] = { x: lerp(A[i].x, B[i].x, ei), y: lerp(A[i].y, B[i].y, ei), s: lerp(A[i].s, B[i].s, ei) };
        w[i] = lerp(wA[i], wB[i], ei);
      }
      render(pos, w, prev, s, e);
      if (f < 1) raf = requestAnimationFrame(frame);
      else { raf = null; cur = s; curW = wB; curPos = B; }
    });
  }

  var slide = el.closest('section');
  function fragmentStage() {
    return slide ? slide.querySelectorAll('.fragment.wt-step.visible').length : 0;
  }
  function onThisSlide() {
    return window.Reveal && Reveal.getCurrentSlide && Reveal.getCurrentSlide() === slide;
  }
  ['fragmentshown', 'fragmenthidden'].forEach(function (type) {
    document.addEventListener(type, function () {
      if (onThisSlide()) goTo(fragmentStage(), true);
    });
  });
  ['ready', 'slidechanged'].forEach(function (type) {
    document.addEventListener(type, function (e) {
      if (e.currentSlide === slide) { shown = -1; goTo(fragmentStage(), false); }
    });
  });
  goTo(fragmentStage(), false);
}
