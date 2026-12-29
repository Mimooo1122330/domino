#ifndef ENGINE_JS_H
#define ENGINE_JS_H

static const char *kDominoEngineJS = R"(
const T = [];
for (let a = 0; a < 7; a++) {
  for (let b = a; b < 7; b++) {
    T.push([a, b]);
  }
}

let cfg = { team: 1, block: 0, start: 0, draw: 1, game: 0, spin: 1 };
let S = null;
let W = [0.3, 0.3, 0.3, 0.3];

const bits = m => {
  const r = [];
  for (let i = 0; i < 28; i++) {
    if ((m >>> i) & 1) r.push(i);
  }
  return r;
};

const pips = m => bits(m).reduce((s, i) => s + T[i][0] + T[i][1], 0);
const same = (p, q) => p == q || (cfg.team == 1 && p % 2 == q % 2);
const typ = c => (c / 7) | 0;
const val = c => c % 7;
const locked = (E, k) => typ(E[k]) == 3 && (typ(E[0]) == 2 || typ(E[1]) == 2);

function moves(h, E) {
  const r = [];
  for (const i of bits(h)) {
    const [a, b] = T[i];
    if (!E) {
      r.push([i, 0, cfg.game && a == b ? (cfg.spin ? [14 + a, 14 + a, 21 + a, 21 + a] : [14 + a, 14 + a]) : [a, b]]);
      continue;
    }
    const seen = [];
    E.forEach((c, k) => {
      const v = val(c);
      if (locked(E, k) || seen.includes(c) || (a != v && b != v)) return;
      seen.push(c);
      const F = E.slice();
      F[k] = (a == v ? b : a) + (cfg.game && a == b ? 7 : 0);
      r.push([i, k, F]);
    });
  }
  return r;
}

function gain(E) {
  if (!cfg.game) return 0;
  const s = typ(E[0]) == 2 && typ(E[1]) == 2
    ? 2 * val(E[0])
    : E.reduce((x, c) => x + (typ(c) == 3 ? 0 : typ(c) ? 2 * val(c) : val(c)), 0);
  return s % 5 ? 0 : s;
}

const endMask = E => (E ? E.reduce((m, c, k) => (locked(E, k) ? m : m | (1 << val(c))), 0) : 0);

function outVal(H, w) {
  let s = 0;
  for (let p = 0; p < H.length; p++) {
    if (!same(p, w)) s += pips(H[p]);
  }
  if (cfg.game) s = 5 * Math.round(s / 5);
  return same(w, 0) ? s : -s;
}

function blockVal(H) {
  const v = H.map(pips);
  let a, b;
  if (cfg.team == 1 && cfg.block) {
    a = v[0] + v[2];
    b = v[1] + v[3];
  } else {
    a = b = 999;
    for (let p = 0; p < H.length; p++) {
      if (same(p, 0)) a = Math.min(a, v[p]);
      else b = Math.min(b, v[p]);
    }
  }
  if (a == b) return 0;
  const w = [...H.keys()].filter(p => same(p, 0) == (a < b)).sort((x, y) => v[x] - v[y])[0];
  return outVal(H, w);
}

let tt, nodes;
let CAP = 60000;
let DEADLINE = 0;

function ab(H, E, p, pass, al, be, B, k0, d) {
  if (++nodes > CAP) throw 'cap';
  if (DEADLINE && Date.now() >= DEADLINE) throw 'budget';
  if (d <= 0) {
    const v = H.map(pips);
    return cfg.team == 1
      ? v[1] + v[3] - v[0] - v[2]
      : v.slice(1).reduce((x, y) => x + y) / (v.length - 1) - v[0];
  }
  let m = moves(H[p], E);
  const q = (p + 1) % H.length;
  if (!m.length && k0 < B.length) {
    H = H.slice();
    while (!m.length && k0 < B.length) {
      H[p] |= 1 << B[k0++];
      m = moves(H[p], E);
    }
  }
  if (!m.length) return pass == H.length - 1 ? blockVal(H) : ab(H, E, q, pass + 1, al, be, B, k0, d - 1);
  const k = H.join() + ';' + E + ';' + p + ',' + k0 + ',' + d + ',' + pass;
  const e = tt.get(k);
  if (e) {
    if (e[0] == 0) return e[1];
    if (e[0] > 0 && e[1] >= be) return e[1];
    if (e[0] < 0 && e[1] <= al) return e[1];
  }
  const w = x => gain(x[2]) * 20 + T[x[0]][0] + T[x[0]][1];
  m.sort((x, y) => w(y) - w(x));
  const max = same(p, 0), a0 = al, b0 = be;
  let best = max ? -999 : 999;
  for (const [i, , F] of m) {
    const G = H.slice();
    G[p] &= ~(1 << i);
    const g = max ? gain(F) : -gain(F);
    const v = g + (G[p] ? ab(G, F, q, 0, al - g, be - g, B, k0, d - 1) : outVal(G, p));
    if (max) {
      best = Math.max(best, v);
      al = Math.max(al, v);
    } else {
      best = Math.min(best, v);
      be = Math.min(be, v);
    }
    if (al >= be) break;
  }
  tt.set(k, [best <= a0 ? -1 : best >= b0 ? 1 : 0, best]);
  return best;
}

function solve(H, ms) {
  let out = null;
  nodes = 0;
  for (const d of [8, 12, 16]) {
    try {
      tt = new Map();
      out = ms.map(([i, , F]) => {
        const G = H.slice();
        G[0] &= ~(1 << i);
        const g = gain(F);
        return g + (G[0] ? ab(G, F, 1, 0, -999, 999, H.B, 0, d) : outVal(G, 0));
      });
    } catch (e) {
      if (e != 'cap' && e != 'budget') throw e;
      break;
    }
  }
  return out || ms.map(m => gain(m[2]));
}

function unseen() {
  const used = S.played | S.mine;
  return T.map((_, i) => i).filter(i => !((used >>> i) & 1));
}

const fits = (v, i) => !((v >> T[i][0]) & 1) && !((v >> T[i][1]) & 1);
const can = (p, i) => S.h[p].some(v => fits(v, i));
const stock = () => (cfg.team == 2 && cfg.draw ? unseen().length - S.h[1].length : 0);

function deal() {
  const sl = [];
  S.h.forEach((a, p) => p && a.forEach(v => sl.push([p, v])));
  const ones = v => v.toString(2).split('1').length;
  sl.sort((a, b) => ones(b[1]) - ones(a[1]));
  for (let n = 0; n < 200; n++) {
    const H = S.h.map((_, p) => (p ? 0 : S.mine));
    const u = unseen();
    let ok = 1;
    for (const [p, v] of sl) {
      const c = u.filter(i => fits(v, i));
      if (!c.length) {
        ok = 0;
        break;
      }
      const i = c[(Math.random() * c.length) | 0];
      H[p] |= 1 << i;
      u.splice(u.indexOf(i), 1);
    }
    if (ok) {
      H.B = cfg.team == 2 && cfg.draw ? u.sort(() => Math.random() - 0.5) : [];
      return H;
    }
  }
  return null;
}

const nums = p => S.ev.filter(e => e[0] == p).flatMap(e => T[e[1]]);

function signal(p, m, n) {
  const ends = m[2].slice(0, 2).map(val);
  const own = S.ev.slice(0, n).filter(e => e[0] == p).flatMap(e => T[e[1]]);
  const pal = cfg.team == 1 ? S.ev.slice(0, n).filter(e => e[0] == (p + 2) % 4).flatMap(e => T[e[1]]) : [];
  return ends.reduce((x, v) => x + (own.includes(v) ? 0.25 : 0) + (pal.includes(v) ? 0.35 : 0), 0);
}

function worth(h, m) {
  const i = m[0], [a, b] = T[i], rest = bits(h & ~(1 << i)), E = m[2];
  const ctl = E.reduce((x, c) => x + rest.filter(j => T[j][0] == val(c) || T[j][1] == val(c)).length, 0) / E.length;
  return gain(E) * 0.3 + (a + b) * 0.15 + (a == b ? 0.9 : 0) + ctl * 0.7;
}

function weight(H) {
  const h = H.slice();
  let w = 1;
  for (let n = S.ev.length - 1; n >= 0; n--) {
    const [p, i, E] = S.ev[n];
    if (!p) continue;
    h[p] |= 1 << i;
    const ms = moves(h[p], E);
    if (ms.length < 2) continue;
    let tot = 0, got = 0;
    for (const m of ms) {
      const x = Math.exp((worth(h[p], m) + signal(p, m, n)) / 1.2);
      tot += x;
      if (m[0] == i) got = Math.max(got, x);
    }
    w *= 0.9 * got / tot + 0.1 / ms.length;
  }
  return w;
}

function bias(m, h, w, pal) {
  const [a, b] = T[m[0]], rest = bits(h & ~(1 << m[0])), e = m[2].slice(0, 2).map(val);
  return w[0] * (a == b)
    + w[1] * (a + b) / 12
    + w[2] * rest.filter(i => e.some(v => T[i].includes(v))).length / 6
    + w[3] * e.filter(v => pal.includes(v)).length / 2;
}

const rank = (m, w, s) => (cfg.game ? s : w * 20 + s * 0.2) + bias(m, S.mine, W, cfg.team == 1 ? nums(2) : []);

function every() {
  const u = unseen();
  const c = S.h.map((a, p) => (p ? a.length : 0));
  const free = u.length - c.reduce((x, y) => x + y, 0);
  if (free < 0) return null;
  const f = n => (n < 2 ? 1 : n * f(n - 1));
  if (f(u.length) / c.reduce((x, n) => x * f(n), f(free)) > 3000) return null;
  const out = [];
  const H = c.map((_, p) => (p ? 0 : S.mine));
  const left = c.slice();
  let fr = free;
  const bone = [];
  const ok = p => {
    const t = bits(H[p]);
    for (const s of S.h[p].slice().sort((a, b) => b - a)) {
      const j = t.findIndex(i => fits(s, i));
      if (j < 0) return 0;
      t.splice(j, 1);
    }
    return 1;
  };
  (function go(k) {
    if (k == u.length) {
      if (H.every((_, p) => !p || ok(p))) {
        const X = H.slice();
        X.B = cfg.team == 2 && cfg.draw ? bone.slice().sort(() => Math.random() - 0.5) : [];
        out.push(X);
      }
      return;
    }
    const i = u[k];
    for (let p = 1; p < H.length; p++) {
      if (left[p] && can(p, i)) {
        left[p]--;
        H[p] |= 1 << i;
        go(k + 1);
        H[p] &= ~(1 << i);
        left[p]++;
      }
    }
    if (fr) {
      fr--;
      bone.push(i);
      go(k + 1);
      bone.pop();
      fr++;
    }
  })(0);
  return out.length ? out : null;
}

const side = k => ['شمال', 'يمين', 'فوق', 'تحت'][k] || 'البداية';
const NM = ['بلاطة', 'يك', 'دو', 'سه', 'جهار', 'بنج', 'شيش'];
const res = m => {
  const a = val(m[2][0]), b = val(m[2][1]);
  return a == b ? `${NM[a]} يمين وشمال` : `شمال ${NM[a]} ويمين ${NM[b]}`;
};
)";

#endif /* ENGINE_JS_H */
