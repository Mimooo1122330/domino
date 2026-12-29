#import "DominoEngine.h"
#import "EngineJS.h"
#import <JavaScriptCore/JavaScriptCore.h>

static NSString *const kDominoBridgeShimJS = @""
"var window = undefined;\n"
"var Worker = undefined;\n"
"var localStorage = {\n"
"  getItem: function() { return null; },\n"
"  setItem: function() {},\n"
"  removeItem: function() {}\n"
"};\n"
"var document = {\n"
"  getElementById: function() { return {}; },\n"
"  querySelectorAll: function() { return []; },\n"
"  addEventListener: function() {},\n"
"  createElement: function() { return { style: {} }; },\n"
"  documentElement: { style: { setProperty: function() {} } }\n"
"};\n";

static NSString *const kDominoComputeWrapperJS = @""
"let SESSION = { playedMask: 0, ev: [], voids: [0, 0, 0, 0], lastMineCount: 0, lastEnds: null };\n"
"\n"
"function resetSession() {\n"
"  SESSION = { playedMask: 0, ev: [], voids: [0, 0, 0, 0], lastMineCount: 0, lastEnds: null };\n"
"}\n"
"\n"
"function playerNames() {\n"
"  return cfg.team == 2 ? ['أنا', 'الخصم'] : ['أنا', 'اليمين', 'قصادي', 'الشمال'];\n"
"}\n"
"\n"
"function voidsOf(p) {\n"
"  return [0, 1, 2, 3, 4, 5, 6].filter(v => S.h[p] && S.h[p].length && S.h[p].every(m => (m >> v) & 1));\n"
"}\n"
"\n"
"function whyMove(m) {\n"
"  const N = playerNames();\n"
"  const v = m[2].slice(0, 2).map(val);\n"
"  const r = [];\n"
"  const g = gain(m[2]);\n"
"  if (g) r.push('تكسب ' + g + ' نقطة');\n"
"  if (T[m[0]][0] == T[m[0]][1]) r.push('تتخلص من دبل');\n"
"  const k = bits(S.mine & ~(1 << m[0])).filter(i => v.some(x => T[i].includes(x))).length;\n"
"  if (k > 1) r.push('ماسك الأطراف بـ' + k + ' أحجار');\n"
"  const d = [1, 2, 3].filter(p => p < S.h.length && !(cfg.team == 1 && p == 2) && v.every(x => voidsOf(p).includes(x)));\n"
"  if (d.length) r.push('بتدقق ' + d.map(p => N[p]).join(' و'));\n"
"  return r.join('، ') || 'أعلى متوسط نقط في التوزيعات';\n"
"}\n"
"\n"
"function warnOpponents(has, sum) {\n"
"  if (sum <= 0) return [];\n"
"  const N = playerNames();\n"
"  const uAll = unseen();\n"
"  const out = [];\n"
"  for (let p = 1; p < S.h.length; p++) {\n"
"    const vs = voidsOf(p);\n"
"    let best = 1, bv = -1;\n"
"    for (let v = 0; v < 7; v++) {\n"
"      const u = uAll.filter(i => T[i].includes(v));\n"
"      if (!u.length || vs.includes(v)) continue;\n"
"      const q = 1 - u.reduce((x, i) => x * (1 - has[i][p] / sum), 1);\n"
"      if (q < best) { best = q; bv = v; }\n"
"    }\n"
"    if (best < 0.28 && bv >= 0) {\n"
"      out.push(N[p] + ' غالباً بدون ' + NM[bv]);\n"
"    }\n"
"  }\n"
"  return out.slice(0, 2);\n"
"}\n"
"\n"
"function computeBestMove(stateJson) {\n"
"  try {\n"
"    const state = (typeof stateJson === 'string') ? JSON.parse(stateJson) : (stateJson || {});\n"
"    cfg = Object.assign({ team: 1, block: 0, start: 0, draw: 1, game: 0, spin: 1 }, state.cfg || {});\n"
"    const mineArr = Array.isArray(state.mine) ? state.mine : [];\n"
"    const playedArr = Array.isArray(state.played) ? state.played : [];\n"
"    const mineMask = mineArr.reduce((m, i) => m | (1 << i), 0);\n"
"    const playedMask = playedArr.reduce((m, i) => m | (1 << i), 0) & ~mineMask;\n"
"    const E = (Array.isArray(state.ends) && state.ends.length > 0) ? state.ends.slice() : null;\n"
"    const endLabels = Array.isArray(state.endLabels) ? state.endLabels : null;\n"
"\n"
"    // Auto-reset stateful session if a new round started\n"
"    if (playedArr.length === 0 || (SESSION.playedMask && (playedMask & SESSION.playedMask) !== SESSION.playedMask)) {\n"
"      resetSession();\n"
"    }\n"
"\n"
"    // Track newly played tiles between scans into SESSION.ev\n"
"    const newlyPlayed = playedMask & ~SESSION.playedMask;\n"
"    if (newlyPlayed) {\n"
"      const newTiles = bits(newlyPlayed);\n"
"      const numP = (cfg.team == 2) ? 2 : 4;\n"
"      newTiles.forEach((tileIdx, k) => {\n"
"        const actor = (k % (numP - 1)) + 1;\n"
"        SESSION.ev.push([actor, tileIdx, SESSION.lastEnds]);\n"
"      });\n"
"      SESSION.playedMask = playedMask;\n"
"    }\n"
"    SESSION.lastEnds = E ? E.slice() : null;\n"
"    SESSION.lastMineCount = mineArr.length;\n"
"\n"
"    const defaultPlayers = (cfg.team == 2) ? 2 : 4;\n"
"    let counts = Array.isArray(state.handCounts) && state.handCounts.length >= defaultPlayers\n"
"      ? state.handCounts.slice(0, defaultPlayers)\n"
"      : Array.from({ length: defaultPlayers }, (_, p) => (p === 0 ? mineArr.length : 7));\n"
"    counts[0] = mineArr.length;\n"
"    const totalRemaining = 28 - bits(mineMask | playedMask).length;\n"
"    if (cfg.team == 2) {\n"
"      counts[1] = Math.min(7, Math.max(1, totalRemaining - (cfg.draw ? Math.max(0, totalRemaining - 7) : 0)));\n"
"    }\n"
"\n"
"    const h = counts.map((c, p) => Array(Math.max(0, c | 0)).fill(SESSION.voids[p] || 0));\n"
"    S = {\n"
"      mine: mineMask,\n"
"      played: playedMask,\n"
"      E: E,\n"
"      sc: counts.map(() => 0),\n"
"      turn: 0,\n"
"      pass: 0,\n"
"      h: h,\n"
"      log: [],\n"
"      ev: SESSION.ev.slice(),\n"
"      chain: [[], [], [], []],\n"
"      c: -1,\n"
"      over: ''\n"
"    };\n"
"\n"
"    const ms = moves(S.mine, S.E);\n"
"    if (!ms.length) {\n"
"      return JSON.stringify({\n"
"        ok: true,\n"
"        pass: true,\n"
"        tile: null,\n"
"        pips: null,\n"
"        side: -1,\n"
"        winRate: 0,\n"
"        avgScore: 0,\n"
"        topMoves: [],\n"
"        warnings: [],\n"
"        text: 'باص — لا توجد حركة متاحة الآن'\n"
"      });\n"
"    }\n"
"\n"
"    // Live analysis is strictly time-bounded. The previous code enumerated\n"
"    // every possible deal before applying its sample limit.\n"
"    const oldCap = CAP;\n"
"    const oldDeadline = (typeof DEADLINE === 'number') ? DEADLINE : 0;\n"
"    const budgetMs = (typeof state.budgetMs === 'number' && state.budgetMs > 0)\n"
"      ? Math.min(4000, state.budgetMs) : 3200;\n"
"    CAP = (typeof state.cap === 'number' && state.cap > 0) ? Math.min(12000, state.cap) : 3000;\n"
"    const maxSamples = (typeof state.samples === 'number' && state.samples > 0)\n"
"      ? Math.min(32, state.samples) : 16;\n"
"    DEADLINE = Date.now() + budgetMs;\n"
"\n"
"    const st = ms.map(() => ({ s: 0, w: 0 }));\n"
"    const has = T.map(() => [0, 0, 0, 0]);\n"
"    const uList = unseen();\n"
"    let totalWeight = 0;\n"
"    let evaluated = 0;\n"
"\n"
"    // Exact enumeration is for the offline analyzer only; never run it from\n"
"    // the live scanner because it can exceed the deadline before solve().\n"
"    const exactDeals = null;\n"
"    if (exactDeals && exactDeals.length) {\n"
"      const limit = Math.min(exactDeals.length, Math.max(maxSamples, 80));\n"
"      for (let k = 0; k < limit; k++) {\n"
"        const H = exactDeals[k];\n"
"        const w = weight(H);\n"
"        const vals = solve(H, ms);\n"
"        vals.forEach((v, idx) => {\n"
"          st[idx].s += v * w;\n"
"          if (v > 0) st[idx].w += w;\n"
"        });\n"
"        for (const i of uList) {\n"
"          for (let p = 1; p < H.length; p++) {\n"
"            if ((H[p] >>> i) & 1) has[i][p] += w;\n"
"          }\n"
"        }\n"
"        totalWeight += w;\n"
"        evaluated++;\n"
"      }\n"
"    } else {\n"
"      for (let k = 0; k < maxSamples && Date.now() < DEADLINE; k++) {\n"
"        const H = deal();\n"
"        if (!H) break;\n"
"        const w = weight(H);\n"
"        const vals = solve(H, ms);\n"
"        vals.forEach((v, idx) => {\n"
"          st[idx].s += v * w;\n"
"          if (v > 0) st[idx].w += w;\n"
"        });\n"
"        for (const i of uList) {\n"
"          for (let p = 1; p < H.length; p++) {\n"
"            if ((H[p] >>> i) & 1) has[i][p] += w;\n"
"          }\n"
"        }\n"
"        totalWeight += w;\n"
"        evaluated++;\n"
"      }\n"
"    }\n"
"    CAP = oldCap;\n"
"    DEADLINE = oldDeadline;\n"
"\n"
"    const formatMove = (m, winRate, avgScore) => {\n"
"      const tileIdx = m[0];\n"
"      const sideIdx = m[1];\n"
"      const [a, b] = T[tileIdx];\n"
"      const pct = Math.round(winRate * 100);\n"
"      const targetPip = S.E ? val(S.E[sideIdx]) : -1;\n"
"      const dirLabel = (S.E && endLabels && endLabels[sideIdx]) ? endLabels[sideIdx] : (S.E ? ('جهة ' + side(sideIdx)) : 'البداية');\n"
"      const headline = S.E\n"
"        ? ('العب [' + b + '|' + a + '] على طرف (' + targetPip + ') ' + dirLabel + ' — نسبة الكسب ' + pct + '%')\n"
"        : ('ابدأ بـ [' + b + '|' + a + '] (' + NM[b] + '-' + NM[a] + ') — نسبة الكسب ' + pct + '%');\n"
"      return {\n"
"        tile: tileIdx,\n"
"        pips: [a, b],\n"
"        side: sideIdx,\n"
"        targetPip: targetPip,\n"
"        dirLabel: dirLabel,\n"
"        winRate: pct,\n"
"        avgScore: Number(avgScore.toFixed(1)),\n"
"        why: whyMove(m),\n"
"        text: headline\n"
"      };\n"
"    };\n"
"\n"
"    if (evaluated === 0 || totalWeight <= 0) {\n"
"      const fm = formatMove(ms[0], 0.5, 0);\n"
"      return JSON.stringify(Object.assign({ ok: true, pass: false, samples: 0, topMoves: [fm], warnings: [] }, fm));\n"
"    }\n"
"\n"
"    const ranked = ms\n"
"      .map((m, idx) => [m, st[idx].w / totalWeight, st[idx].s / totalWeight])\n"
"      .sort((a, b) => rank(b[0], b[1], b[2]) - rank(a[0], a[1], a[2]));\n"
"\n"
"    const topMoves = ranked.slice(0, 3).map(r => formatMove(r[0], r[1], r[2]));\n"
"    const warnings = warnOpponents(has, totalWeight);\n"
"    const best = topMoves[0];\n"
"\n"
"    return JSON.stringify(Object.assign({\n"
"      ok: true,\n"
"      pass: false,\n"
"      samples: evaluated,\n"
"      topMoves: topMoves,\n"
"      warnings: warnings\n"
"    }, best));\n"
"  } catch (err) {\n"
"    return JSON.stringify({\n"
"      ok: false,\n"
"      error: String(err),\n"
"      topMoves: [],\n"
"      warnings: [],\n"
"      text: 'خطأ في المحرك: ' + String(err)\n"
"    });\n"
"  }\n"
"}\n";

@interface DominoEngine ()
@property (nonatomic, strong) JSContext *jsContext;
@property (nonatomic, strong) dispatch_queue_t engineQueue;
@end

@implementation DominoEngine

+ (instancetype)sharedEngine {
    static DominoEngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DominoEngine alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _teamMode = DominoTeamModePairs2v2;
        _gameRule = DominoGameRuleClassic;
        _engineQueue = dispatch_queue_create("com.domino.assistant.engine", DISPATCH_QUEUE_SERIAL);
        dispatch_sync(_engineQueue, ^{
            [self setupJSContext];
        });
    }
    return self;
}

- (void)setupJSContext {
    self.jsContext = [[JSContext alloc] init];
    self.jsContext.exceptionHandler = ^(JSContext *context, JSValue *exception) {
        NSLog(@"[DominoAssistant] JSContext Exception: %@", exception);
    };

    [self.jsContext evaluateScript:kDominoBridgeShimJS];
    NSString *engineSource = [NSString stringWithUTF8String:kDominoEngineJS];
    [self.jsContext evaluateScript:engineSource];
    [self.jsContext evaluateScript:kDominoComputeWrapperJS];
}

- (void)resetSession {
    dispatch_async(self.engineQueue, ^{
        if (!self.jsContext) {
            [self setupJSContext];
        }
        JSValue *fn = self.jsContext[@"resetSession"];
        if (fn && !fn.isUndefined) {
            [fn callWithArguments:@[]];
        }
    });
}

- (NSString *)currentModeLabel {
    NSString *teamStr = @"٢×٢";
    if (self.teamMode == DominoTeamModeDuel1v1) teamStr = @"١×١";
    else if (self.teamMode == DominoTeamModeSoloFour) teamStr = @"رباعي";
    NSString *ruleStr = (self.gameRule == DominoGameRuleAllFives) ? @"أمريكاني" : @"عادية";
    return [NSString stringWithFormat:@"%@ • %@", teamStr, ruleStr];
}

- (NSString *)computeBestMoveWithStateJSON:(NSString *)stateJSON {
    __block NSString *resultString = @"{\"ok\":false,\"text\":\"لم يتم تهيئة المحرك\"}";
    dispatch_sync(self.engineQueue, ^{
        if (!self.jsContext) {
            [self setupJSContext];
        }
        JSValue *fn = self.jsContext[@"computeBestMove"];
        if (fn && !fn.isUndefined) {
            JSValue *ret = [fn callWithArguments:@[stateJSON ?: @"{}"]];
            if (ret && !ret.isUndefined && !ret.isNull) {
                resultString = [ret toString];
            }
        }
    });
    return resultString;
}

- (void)computeBestMoveWithStateDictionary:(NSDictionary *)stateDict
                                completion:(void (^)(NSDictionary * _Nullable result, NSError * _Nullable error))completion {
    DominoTeamMode mode = self.teamMode;
    DominoGameRule rule = self.gameRule;

    dispatch_async(self.engineQueue, ^{
        NSMutableDictionary *merged = [NSMutableDictionary dictionaryWithDictionary:(stateDict ?: @{})];
        NSMutableDictionary *cfgDict = [NSMutableDictionary dictionaryWithDictionary:(merged[@"cfg"] ?: @{})];
        cfgDict[@"team"] = @(mode);
        cfgDict[@"game"] = @(rule);
        if (!cfgDict[@"block"]) cfgDict[@"block"] = @0;
        if (!cfgDict[@"start"]) cfgDict[@"start"] = @0;
        if (!cfgDict[@"draw"])  cfgDict[@"draw"]  = @1;
        if (!cfgDict[@"spin"])  cfgDict[@"spin"]  = @1;
        merged[@"cfg"] = cfgDict;
        if (!merged[@"samples"]) merged[@"samples"] = @16;
        if (!merged[@"budgetMs"]) merged[@"budgetMs"] = @3200;
        if (!merged[@"cap"]) merged[@"cap"] = @3000;

        NSError *jsonErr = nil;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:merged options:0 error:&jsonErr];
        if (!jsonData || jsonErr) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, jsonErr);
            });
            return;
        }

        NSString *stateJSON = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
        if (!self.jsContext) {
            [self setupJSContext];
        }

        JSValue *fn = self.jsContext[@"computeBestMove"];
        JSValue *ret = [fn callWithArguments:@[stateJSON ?: @"{}"]];
        NSString *outStr = (ret && !ret.isUndefined && !ret.isNull) ? [ret toString] : nil;

        NSDictionary *parsed = nil;
        NSError *parseErr = nil;
        if (outStr.length > 0) {
            NSData *outData = [outStr dataUsingEncoding:NSUTF8StringEncoding];
            id obj = [NSJSONSerialization JSONObjectWithData:outData options:0 error:&parseErr];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                parsed = (NSDictionary *)obj;
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(parsed, parseErr);
            }
        });
    });
}

@end
