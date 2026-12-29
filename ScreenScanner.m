#import "ScreenScanner.h"
#import "DominoV2Calibration.h"
#import "DominoV2TileRecognizer.h"
#import <CoreGraphics/CoreGraphics.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

@implementation DominoScanResult
@end

typedef struct {
    int x0;
    int y0;
    int x1;
    int y1;
    int pipA;
    int pipB;
    BOOL isVertical;
} DetectedTile;

static int DominoTileIndexFromPips(int a, int b) {
    if (a < 0 || a > 6 || b < 0 || b > 6) return -1;
    int lo = a < b ? a : b;
    int hi = a < b ? b : a;
    return lo * 7 - (lo * (lo - 1)) / 2 + (hi - lo);
}

/// Counts circular dark pips (0..6) in a single half-tile rectangle using local 75th-percentile thresholding.
static int CountPipsInRect(const uint8_t *gray, int imgW, int imgH,
                           int x0, int y0, int x1, int y1) {
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > imgW) x1 = imgW;
    if (y1 > imgH) y1 = imgH;

    int w = x1 - x0;
    int h = y1 - y0;
    if (w < 6 || h < 6) return 0;

    int total = w * h;
    int hist[256];
    memset(hist, 0, sizeof(hist));

    for (int y = y0; y < y1; y++) {
        const uint8_t *row = gray + y * imgW;
        for (int x = x0; x < x1; x++) {
            hist[row[x]]++;
        }
    }

    // 75th percentile brightness reliably represents the tile face even with 6 pips.
    int targetCount = (total * 3) / 4;
    int acc = 0;
    int bgLum = 0;
    for (int v = 0; v < 256; v++) {
        acc += hist[v];
        if (acc >= targetCount) {
            bgLum = v;
            break;
        }
    }
    if (bgLum < 38) return 0;

    int thresh = (int)(bgLum * 0.60f);

    uint8_t *vis = (uint8_t *)calloc((size_t)total, 1);
    int *queue = (int *)malloc((size_t)total * sizeof(int));
    if (!vis || !queue) {
        free(vis);
        free(queue);
        return 0;
    }

    int minArea = (int)(total * 0.010f);
    if (minArea < 3) minArea = 3;
    int maxArea = (int)(total * 0.16f);

    int pips = 0;
    static const int dr[4] = {-1, 1, 0, 0};
    static const int dc[4] = {0, 0, -1, 1};

    for (int r = 0; r < h; r++) {
        for (int c = 0; c < w; c++) {
            int idx = r * w + c;
            if (vis[idx]) continue;
            if (gray[(y0 + r) * imgW + (x0 + c)] >= thresh) continue;

            int qHead = 0, qTail = 0;
            queue[qTail++] = idx;
            vis[idx] = 1;

            int area = 0;
            int rMin = r, rMax = r, cMin = c, cMax = c;

            while (qHead < qTail) {
                int cur = queue[qHead++];
                int cr = cur / w;
                int cc = cur % w;
                area++;
                if (cr < rMin) rMin = cr;
                if (cr > rMax) rMax = cr;
                if (cc < cMin) cMin = cc;
                if (cc > cMax) cMax = cc;

                for (int k = 0; k < 4; k++) {
                    int nr = cr + dr[k];
                    int nc = cc + dc[k];
                    if (nr < 0 || nr >= h || nc < 0 || nc >= w) continue;
                    int nIdx = nr * w + nc;
                    if (vis[nIdx]) continue;
                    if (gray[(y0 + nr) * imgW + (x0 + nc)] < thresh) {
                        vis[nIdx] = 1;
                        queue[qTail++] = nIdx;
                    }
                }
            }

            if (area >= minArea && area <= maxArea) {
                int bw = cMax - cMin + 1;
                int bh = rMax - rMin + 1;
                float ar = (float)bw / (float)bh;
                float fill = (float)area / (float)(bw * bh);
                if (ar >= 0.45f && ar <= 2.20f && fill >= 0.42f) {
                    pips++;
                }
            }
        }
    }

    free(vis);
    free(queue);
    return pips > 6 ? 6 : pips;
}

/// Splits a tile bounding box into two halves while ignoring the center ~17% divider/rivet band.
static void ReadTilePips(const uint8_t *gray, int imgW, int imgH, DetectedTile *tile) {
    int w = tile->x1 - tile->x0;
    int h = tile->y1 - tile->y0;
    tile->isVertical = (h >= w);

    if (tile->isVertical) {
        int mx = (int)(w * 0.08f);
        if (mx < 1) mx = 1;
        int my = (int)(h * 0.04f);
        if (my < 1) my = 1;
        int mid = tile->y0 + h / 2;
        int gap = (int)(h * 0.085f); // ~17% total middle band ignored
        if (gap < 2) gap = 2;

        tile->pipA = CountPipsInRect(gray, imgW, imgH,
                                     tile->x0 + mx, tile->y0 + my,
                                     tile->x1 - mx, mid - gap);
        tile->pipB = CountPipsInRect(gray, imgW, imgH,
                                     tile->x0 + mx, mid + gap,
                                     tile->x1 - mx, tile->y1 - my);
    } else {
        int mx = (int)(w * 0.04f);
        if (mx < 1) mx = 1;
        int my = (int)(h * 0.08f);
        if (my < 1) my = 1;
        int mid = tile->x0 + w / 2;
        int gap = (int)(w * 0.085f);
        if (gap < 2) gap = 2;

        tile->pipA = CountPipsInRect(gray, imgW, imgH,
                                     tile->x0 + mx, tile->y0 + my,
                                     mid - gap, tile->y1 - my);
        tile->pipB = CountPipsInRect(gray, imgW, imgH,
                                     mid + gap, tile->y0 + my,
                                     tile->x1 - mx, tile->y1 - my);
    }
}

/// Scans a vertical band [y0Frac..y1Frac] for the horizontal row of vertical player hand tiles.
static int FindHandTilesInBand(const uint8_t *tileMask, const uint8_t *gray, int W, int H,
                               float y0Frac, float y1Frac,
                               DetectedTile *outTiles, int maxTiles,
                               int *outBandY0, int *outBandY1) {
    int ys0 = (int)(H * y0Frac);
    int ys1 = (int)(H * y1Frac);
    if (ys0 < 0) ys0 = 0;
    if (ys1 > H) ys1 = H;
    int xMarginL = (int)(W * 0.04f);
    int xMarginR = (int)(W * 0.96f);
    int spanW = xMarginR - xMarginL;
    if (spanW <= 0 || ys1 <= ys0) return 0;

    int bestStart = ys0, bestEnd = ys0;
    int curStart = -1;
    for (int y = ys0; y < ys1; y++) {
        int cnt = 0;
        const uint8_t *mRow = tileMask + y * W;
        for (int x = xMarginL; x < xMarginR; x++) {
            cnt += mRow[x];
        }
        float frac = (float)cnt / (float)spanW;
        if (frac > 0.12f) {
            if (curStart < 0) curStart = y;
        } else if (curStart >= 0) {
            if ((y - curStart) > (bestEnd - bestStart)) {
                bestStart = curStart;
                bestEnd = y;
            }
            curStart = -1;
        }
    }
    if (curStart >= 0 && (ys1 - curStart) > (bestEnd - bestStart)) {
        bestStart = curStart;
        bestEnd = ys1;
    }

    int hy0 = bestStart;
    int hy1 = bestEnd;
    int handH = hy1 - hy0;
    *outBandY0 = hy0;
    *outBandY1 = hy1;

    if (handH < (int)(H * 0.055f)) return 0;

    int count = 0;
    BOOL inTile = NO;
    int tx0 = 0;
    int minTileW = (int)(handH * 0.30f);
    int maxTileW = (int)(handH * 0.85f);

    for (int x = 0; x <= W; x++) {
        float colFrac = 0.0f;
        if (x < W) {
            int cnt = 0;
            for (int y = hy0; y < hy1; y++) {
                cnt += tileMask[y * W + x];
            }
            colFrac = (float)cnt / (float)handH;
        }

        if (colFrac > 0.45f) {
            if (!inTile) {
                inTile = YES;
                tx0 = x;
            }
        } else if (inTile) {
            inTile = NO;
            int tw = x - tx0;
            if (tw >= minTileW && tw <= maxTileW && count < maxTiles) {
                int ty0 = hy0, ty1 = hy1;
                for (int y = hy0; y < hy1; y++) {
                    int rc = 0;
                    for (int xx = tx0; xx < x; xx++) rc += tileMask[y * W + xx];
                    if ((float)rc / (float)tw > 0.40f) { ty0 = y; break; }
                }
                for (int y = hy1 - 1; y > ty0; y--) {
                    int rc = 0;
                    for (int xx = tx0; xx < x; xx++) rc += tileMask[y * W + xx];
                    if ((float)rc / (float)tw > 0.40f) { ty1 = y + 1; break; }
                }

                DetectedTile t;
                t.x0 = tx0;
                t.y0 = ty0;
                t.x1 = x;
                t.y1 = ty1;
                ReadTilePips(gray, W, H, &t);
                outTiles[count++] = t;
            }
        }
    }
    return count;
}

static CGRect HalfRectForTile(DetectedTile t, BOOL isFirstHalf, CGFloat scale) {
    CGFloat x0 = t.x0 / scale;
    CGFloat y0 = t.y0 / scale;
    CGFloat w  = (t.x1 - t.x0) / scale;
    CGFloat h  = (t.y1 - t.y0) / scale;
    if (t.isVertical) {
        return isFirstHalf
            ? CGRectMake(x0, y0, w, h * 0.5)
            : CGRectMake(x0, y0 + h * 0.5, w, h * 0.5);
    } else {
        return isFirstHalf
            ? CGRectMake(x0, y0, w * 0.5, h)
            : CGRectMake(x0 + w * 0.5, y0, w * 0.5, h);
    }
}

static NSString *GeographicLabelForEnd(CGRect endRect, CGRect otherRect) {
    CGFloat cx = CGRectGetMidX(endRect);
    CGFloat cy = CGRectGetMidY(endRect);
    CGFloat ox = CGRectGetMidX(otherRect);
    CGFloat oy = CGRectGetMidY(otherRect);
    CGFloat dx = cx - ox;
    CGFloat dy = cy - oy;

    if (fabs(dx) > fabs(dy) * 1.8) {
        return dx < 0 ? @"جهة اليسار" : @"جهة اليمين";
    } else if (fabs(dy) > fabs(dx) * 1.8) {
        return dy < 0 ? @"جهة الأعلى" : @"جهة الأسفل";
    } else {
        NSString *vPart = dy < 0 ? @"الأعلى" : @"الأسفل";
        NSString *hPart = dx < 0 ? @"اليسار" : @"اليمين";
        return [NSString stringWithFormat:@"جهة %@/%@", vPart, hPart];
    }
}

@implementation ScreenScanner

+ (instancetype)sharedScanner {
    static ScreenScanner *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ScreenScanner alloc] init];
    });
    return instance;
}

- (nullable UIWindow *)findMainAppWindow {
    Class overlayClass = NSClassFromString(@"OverlayWindow");

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            if (windowScene.activationState != UISceneActivationStateForegroundActive &&
                windowScene.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }
            for (UIWindow *win in windowScene.windows) {
                if (overlayClass && [win isKindOfClass:overlayClass]) continue;
                if (!win.hidden && win.alpha > 0.01 && win.isKeyWindow) {
                    return win;
                }
            }
            for (UIWindow *win in windowScene.windows) {
                if (overlayClass && [win isKindOfClass:overlayClass]) continue;
                if (!win.hidden && win.alpha > 0.01) {
                    return win;
                }
            }
        }
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *win in [UIApplication sharedApplication].windows) {
        if (overlayClass && [win isKindOfClass:overlayClass]) continue;
        if (!win.hidden && win.alpha > 0.01) {
            return win;
        }
    }
    return [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}

- (nullable UIImage *)captureMainWindowSnapshot {
    UIWindow *targetWindow = [self findMainAppWindow];
    if (!targetWindow || CGRectIsEmpty(targetWindow.bounds)) {
        return nil;
    }

    // Use at least 2.0x scale (e.g. 860x1864) so zoomed-out board pips remain crisp and accurate.
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = MAX(2.0, MIN([UIScreen mainScreen].scale, 2.0));
    format.opaque = YES;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:targetWindow.bounds.size
                                                                               format:format];
    UIImage *snapshot = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
        [targetWindow drawViewHierarchyInRect:targetWindow.bounds afterScreenUpdates:NO];
    }];

    return snapshot;
}

- (DominoScanResult *)analyzeCGImage:(CGImageRef)cgImage scale:(CGFloat)scale snapshot:(UIImage *)snapshot {
    DominoScanResult *res = [[DominoScanResult alloc] init];
    res.snapshot = snapshot;
    res.handTileRects = @{};
    res.end0Rect = CGRectZero;
    res.end1Rect = CGRectZero;
    res.end0Value = -1;
    res.end1Value = -1;

    int W = (int)CGImageGetWidth(cgImage);
    int H = (int)CGImageGetHeight(cgImage);
    if (W < 64 || H < 64) {
        res.debugSummary = @"يدك: —\nالأرض: —";
        res.statusMessage = @"صورة الشاشة صغيرة جداً";
        return res;
    }

    size_t pixelCount = (size_t)W * (size_t)H;
    uint8_t *rgba = (uint8_t *)calloc(pixelCount * 4, 1);
    uint8_t *gray = (uint8_t *)malloc(pixelCount);
    uint8_t *tileMask = (uint8_t *)malloc(pixelCount);

    if (!rgba || !gray || !tileMask) {
        free(rgba);
        free(gray);
        free(tileMask);
        res.debugSummary = @"يدك: —\nالأرض: —";
        res.statusMessage = @"تعذّر حجز الذاكرة لمعالجة الصورة";
        return res;
    }

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(rgba, W, H, 8, (size_t)W * 4, colorSpace,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!ctx) {
        free(rgba);
        free(gray);
        free(tileMask);
        res.debugSummary = @"يدك: —\nالأرض: —";
        res.statusMessage = @"تعذّر إنشاء سياق CoreGraphics";
        return res;
    }

    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), cgImage);
    CGContextRelease(ctx);

    // Precompute grayscale & neutral tile mask (separates BOTH dimmed grey & bright cream tiles from teal bg).
    for (size_t i = 0; i < pixelCount; i++) {
        int r = rgba[i * 4 + 0];
        int g = rgba[i * 4 + 1];
        int b = rgba[i * 4 + 2];
        gray[i] = (uint8_t)((r * 77 + g * 150 + b * 29) >> 8);
        tileMask[i] = ((b - r) < 15 && (g - r) < 13 && r > 48) ? 1 : 0;
    }

    // -------------------------------------------------------------------------
    // 1. Bottom Hand Detection: primary 82%..99.5%, fallback 70%..88%
    // -------------------------------------------------------------------------
    DetectedTile handTiles[14];
    int hy0 = (int)(H * 0.82f), hy1 = H;
    int handCount = FindHandTilesInBand(tileMask, gray, W, H, 0.82f, 0.995f, handTiles, 14, &hy0, &hy1);
    if (handCount == 0) {
        handCount = FindHandTilesInBand(tileMask, gray, W, H, 0.70f, 0.88f, handTiles, 14, &hy0, &hy1);
    }

    // -------------------------------------------------------------------------
    // 2. Board Region Detection: 14%..81% (clamped strictly above hand)
    // -------------------------------------------------------------------------
    int by0 = (int)(H * 0.14f);
    int by1 = (int)(H * 0.81f);
    if (handCount > 0 && hy0 - (int)(H * 0.01f) < by1) {
        by1 = hy0 - (int)(H * 0.01f);
    }
    if (by1 <= by0 + 16) by1 = by0 + 16;

    int bH = by1 - by0;
    size_t bPixels = (size_t)W * (size_t)bH;
    uint8_t *boardMask = (uint8_t *)calloc(bPixels, 1);
    uint8_t *boardVis = (uint8_t *)calloc(bPixels, 1);
    int *bQueue = (int *)malloc(bPixels * sizeof(int));

    DetectedTile boardTiles[28];
    int boardCount = 0;

    if (boardMask && boardVis && bQueue) {
        for (int y = 0; y < bH; y++) {
            int imgY = by0 + y;
            for (int x = 0; x < W; x++) {
                size_t pIdx = (size_t)imgY * W + x;
                int r = rgba[pIdx * 4 + 0];
                int g = rgba[pIdx * 4 + 1];
                int b = rgba[pIdx * 4 + 2];
                // Accept both cream tiles and dimmed neutral-grey tiles. The
                // previous bright-only mask discarded the dark tiles visible
                // in the live board screenshot.
                int maxRGB = MAX(r, MAX(g, b));
                int minRGB = MIN(r, MIN(g, b));
                int chroma = maxRGB - minRGB;
                if (r > 48 && chroma < 32 && abs(g - r) < 27 && abs(b - r) < 27) {
                    boardMask[(size_t)y * W + x] = 1;
                }
            }
        }

        int minShortSide = (int)(W * 0.042f);
        if (minShortSide < 14) minShortSide = 14;
        int minBoardArea = (int)(W * H * 0.00045f);
        if (minBoardArea < 160) minBoardArea = 160;

        static const int dr[4] = {-1, 1, 0, 0};
        static const int dc[4] = {0, 0, -1, 1};

        for (int y = 0; y < bH; y++) {
            for (int x = 0; x < W; x++) {
                size_t idx = (size_t)y * W + x;
                if (!boardMask[idx] || boardVis[idx]) continue;

                int qHead = 0, qTail = 0;
                bQueue[qTail++] = (int)idx;
                boardVis[idx] = 1;

                int xMin = x, xMax = x, yMin = y, yMax = y;
                int area = 0;

                while (qHead < qTail) {
                    int cur = bQueue[qHead++];
                    int cy = cur / W;
                    int cx = cur % W;
                    area++;
                    if (cx < xMin) xMin = cx;
                    if (cx > xMax) xMax = cx;
                    if (cy < yMin) yMin = cy;
                    if (cy > yMax) yMax = cy;

                    for (int k = 0; k < 4; k++) {
                        int ny = cy + dr[k];
                        int nx = cx + dc[k];
                        if (ny < 0 || ny >= bH || nx < 0 || nx >= W) continue;
                        size_t nIdx = (size_t)ny * W + nx;
                        if (boardMask[nIdx] && !boardVis[nIdx]) {
                            boardVis[nIdx] = 1;
                            bQueue[qTail++] = (int)nIdx;
                        }
                    }
                }

                int tw = xMax - xMin + 1;
                int th = yMax - yMin + 1;
                int shortSide = tw < th ? tw : th;
                int longSide = tw > th ? tw : th;
                int absY0 = by0 + yMin;

                // Ignore top-left HUD icons (Scores button) and top-right HUD icons
                if (xMax < (int)(W * 0.16f) && (by0 + yMax) < (int)(H * 0.25f)) continue;
                if (xMin > (int)(W * 0.84f) && (by0 + yMax) < (int)(H * 0.25f)) continue;

                if (shortSide >= minShortSide && area >= minBoardArea && boardCount < 28) {
                    float ratio = (float)longSide / (float)shortSide;
                    if (ratio >= 1.35f && ratio <= 2.75f) {
                        DetectedTile bt;
                        bt.x0 = xMin;
                        bt.y0 = absY0;
                        bt.x1 = xMax + 1;
                        bt.y1 = by0 + yMax + 1;
                        ReadTilePips(gray, W, H, &bt);
                        boardTiles[boardCount++] = bt;
                    }
                }
            }
        }
    }

    free(boardMask);
    free(boardVis);
    free(bQueue);
    free(rgba);
    free(gray);
    free(tileMask);

    // -------------------------------------------------------------------------
    // 3. Build Unique Hand & Board Lists (Preventing Impossible Duplicates)
    // -------------------------------------------------------------------------
    NSMutableArray<NSNumber *> *mineIndices = [NSMutableArray array];
    NSMutableSet<NSNumber *> *mineSet = [NSMutableSet set];
    NSMutableDictionary<NSNumber *, NSValue *> *handRectMap = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *handStrs = [NSMutableArray array];

    for (int i = 0; i < handCount; i++) {
        DetectedTile t = handTiles[i];
        [handStrs addObject:[NSString stringWithFormat:@"[%d|%d]", t.pipA, t.pipB]];
        int idx = DominoTileIndexFromPips(t.pipA, t.pipB);
        if (idx >= 0 && ![mineSet containsObject:@(idx)]) {
            [mineSet addObject:@(idx)];
            [mineIndices addObject:@(idx)];
            CGRect ptRect = CGRectMake(t.x0 / scale, t.y0 / scale,
                                       (t.x1 - t.x0) / scale, (t.y1 - t.y0) / scale);
            handRectMap[@(idx)] = [NSValue valueWithCGRect:ptRect];
        }
    }
    res.handTileRects = [handRectMap copy];

    NSMutableArray<NSNumber *> *playedIndices = [NSMutableArray array];
    NSMutableSet<NSNumber *> *playedSet = [NSMutableSet set];
    NSMutableArray<NSString *> *boardStrs = [NSMutableArray array];

    for (int i = 0; i < boardCount; i++) {
        DetectedTile t = boardTiles[i];
        int idx = DominoTileIndexFromPips(t.pipA, t.pipB);
        // Strictly prevent impossible duplicates between mine and played
        if (idx >= 0 && ![mineSet containsObject:@(idx)] && ![playedSet containsObject:@(idx)]) {
            [playedSet addObject:@(idx)];
            [playedIndices addObject:@(idx)];
            [boardStrs addObject:[NSString stringWithFormat:@"[%d|%d]", t.pipA, t.pipB]];
        }
    }

    // -------------------------------------------------------------------------
    // 4. Locate & Geographically Order the Two Open Board Ends
    // -------------------------------------------------------------------------
    typedef struct {
        CGRect rect;
        int pip;
    } OpenEndInfo;

    OpenEndInfo e0 = { CGRectZero, -1 };
    OpenEndInfo e1 = { CGRectZero, -1 };
    BOOL hasEnds = NO;

    if (boardCount == 1) {
        e0.rect = HalfRectForTile(boardTiles[0], YES, scale);
        e0.pip  = boardTiles[0].pipA;
        e1.rect = HalfRectForTile(boardTiles[0], NO, scale);
        e1.pip  = boardTiles[0].pipB;
        hasEnds = YES;
    } else if (boardCount >= 2) {
        OpenEndInfo candidates[56];
        int openCount = 0;

        for (int i = 0; i < boardCount; i++) {
            DetectedTile a = boardTiles[i];
            int tw = a.x1 - a.x0;
            int th = a.y1 - a.y0;
            float shortS = (float)(tw < th ? tw : th);
            // Adjacent tiles can have a visible gap after scaling and dimming.
            // A slightly wider connection tolerance prevents one real chain
            // from being mistaken for three or four separate open ends.
            float pad = shortS * 0.92f;

            float ax = a.isVertical ? (a.x0 + tw * 0.5f) : (float)a.x0;
            float ay = a.isVertical ? (float)a.y0 : (a.y0 + th * 0.5f);
            float bx = a.isVertical ? (a.x0 + tw * 0.5f) : (float)a.x1;
            float by = a.isVertical ? (float)a.y1 : (a.y0 + th * 0.5f);

            BOOL aConn = NO, bConn = NO;
            for (int j = 0; j < boardCount; j++) {
                if (i == j) continue;
                DetectedTile o = boardTiles[j];
                if (ax >= o.x0 - pad && ax <= o.x1 + pad && ay >= o.y0 - pad && ay <= o.y1 + pad) {
                    aConn = YES;
                }
                if (bx >= o.x0 - pad && bx <= o.x1 + pad && by >= o.y0 - pad && by <= o.y1 + pad) {
                    bConn = YES;
                }
            }
            if (!aConn && openCount < 56) {
                candidates[openCount++] = (OpenEndInfo){ HalfRectForTile(a, YES, scale), a.pipA };
            }
            if (!bConn && openCount < 56) {
                candidates[openCount++] = (OpenEndInfo){ HalfRectForTile(a, NO, scale), a.pipB };
            }
        }

        if (openCount == 2) {
            e0 = candidates[0];
            e1 = candidates[1];
            hasEnds = YES;
        } else if (openCount > 2) {
            // More than two open candidates means the visual chain is
            // ambiguous (usually a dim tile or a false positive). Never pick
            // the two farthest candidates: that was the source of wrong ends.
            // The caller will reject this board state and wait for a cleaner
            // frame instead of sending a bad move to the engine.
            hasEnds = NO;
        } else {
            e0.rect = HalfRectForTile(boardTiles[0], YES, scale);
            e0.pip  = boardTiles[0].pipA;
            e1.rect = HalfRectForTile(boardTiles[boardCount - 1], NO, scale);
            e1.pip  = boardTiles[boardCount - 1].pipB;
            hasEnds = YES;
        }
    }

    NSArray<NSNumber *> *endsArray = nil;
    if (hasEnds) {
        // Order geographically: Left before Right (if horizontal), or Top before Bottom (if vertical).
        CGFloat dx = fabs(CGRectGetMidX(e0.rect) - CGRectGetMidX(e1.rect));
        CGFloat dy = fabs(CGRectGetMidY(e0.rect) - CGRectGetMidY(e1.rect));
        BOOL shouldSwap = (dx >= dy)
            ? (CGRectGetMidX(e0.rect) > CGRectGetMidX(e1.rect))
            : (CGRectGetMidY(e0.rect) > CGRectGetMidY(e1.rect));
        if (shouldSwap) {
            OpenEndInfo tmp = e0;
            e0 = e1;
            e1 = tmp;
        }

        res.end0Rect = e0.rect;
        res.end1Rect = e1.rect;
        res.end0Value = e0.pip;
        res.end1Value = e1.pip;
        res.end0Label = GeographicLabelForEnd(e0.rect, e1.rect);
        res.end1Label = GeographicLabelForEnd(e1.rect, e0.rect);
        endsArray = @[@(e0.pip), @(e1.pip)];
    }

    // Balance opponent hand counts consistently
    int remaining = 28 - (int)mineIndices.count - (int)playedIndices.count;
    if (remaining < 0) remaining = 0;
    int opp1 = MIN(7, remaining);
    int opp2 = MIN(7, MAX(0, remaining - opp1));
    int opp3 = MIN(7, MAX(0, remaining - opp1 - opp2));
    if (remaining < 21) {
        opp1 = remaining / 3 + (remaining % 3 > 0 ? 1 : 0);
        opp2 = remaining / 3 + (remaining % 3 > 1 ? 1 : 0);
        opp3 = remaining / 3;
    }

    NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:@{
        @"mine": mineIndices,
        @"played": playedIndices,
        @"handCounts": @[@(mineIndices.count), @(opp1), @(opp2), @(opp3)]
    }];
    if (endsArray) {
        state[@"ends"] = endsArray;
    }
    if (res.end0Label && res.end1Label) {
        state[@"endLabels"] = @[res.end0Label, res.end1Label];
    }

    NSString *handLine = handStrs.count > 0
        ? [NSString stringWithFormat:@"يدك: %@", [handStrs componentsJoinedByString:@" "]]
        : @"يدك: لم يتم العثور على أحجار";
    NSString *boardLine = boardStrs.count > 0
        ? [NSString stringWithFormat:@"الأرض: %@", [boardStrs componentsJoinedByString:@" "]]
        : @"الأرض: فاضية";
    NSString *endsLine = hasEnds
        ? [NSString stringWithFormat:@" | الأطراف: (%d) %@ ، (%d) %@", e0.pip, res.end0Label, e1.pip, res.end1Label]
        : @"";

    res.debugSummary = [NSString stringWithFormat:@"%@\n%@%@", handLine, boardLine, endsLine];
    res.statusMessage = [NSString stringWithFormat:@"دقة %d×%d — يدك: %d | الأرض: %d", W, H, handCount, boardCount];
    // Do not overwrite a running session with an empty or clearly false hand
    // detection. A standard hand contains at most seven tiles.
    BOOL boardIsUnambiguous = (boardCount == 0 || hasEnds);
    res.detectedState = (mineIndices.count >= 1 && mineIndices.count <= 7 && boardIsUnambiguous) ? state : nil;
    if (!res.detectedState) {
        res.statusMessage = [NSString stringWithFormat:@"قراءة غير موثوقة %d×%d — تم تجاهلها", W, H];
    }
    return res;
}

- (void)scanScreenWithCompletion:(void (^)(DominoScanResult *result))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIImage *snapshot = [self captureMainWindowSnapshot];
        if (!snapshot || !snapshot.CGImage) {
            DominoScanResult *empty = [[DominoScanResult alloc] init];
            empty.handTileRects = @{};
            empty.end0Rect = CGRectZero;
            empty.end1Rect = CGRectZero;
            empty.end0Value = -1;
            empty.end1Value = -1;
            empty.debugSummary = @"يدك: —\nالأرض: —";
            empty.statusMessage = @"تعذّر التقاط الشاشة الرئيسية";
            if (completion) completion(empty);
            return;
        }

        CGImageRef cgImage = CGImageRetain(snapshot.CGImage);
        CGFloat scale = snapshot.scale > 0 ? snapshot.scale : 2.0;
        UIWindow *hostWindow = [self findMainAppWindow];

        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            DominoV2Calibration calibration = [DominoV2Calibrator calibrationForWindow:hostWindow
                                                                                imageSize:CGSizeMake(CGImageGetWidth(cgImage), CGImageGetHeight(cgImage))
                                                                                   scale:scale];
            DominoV2TileRecognizer *recognizer = [DominoV2TileRecognizer new];
            DominoV2ScanState *v2 = [recognizer recognizeImage:cgImage calibration:calibration];
            DominoScanResult *result = [[DominoScanResult alloc] init];
            result.snapshot = snapshot;
            result.handTileRects = @{};
            result.end0Value = v2.endsKnown ? v2.end0 : -1;
            result.end1Value = v2.endsKnown ? v2.end1 : -1;
            result.debugSummary = v2.diagnostic ?: @"V2: لا توجد قراءة";
            result.statusMessage = v2.valid ? @"V2: القراءة اجتازت الفحوص" : (v2.diagnostic ?: @"V2: القراءة مرفوضة");

            NSMutableArray<NSNumber *> *mine = [NSMutableArray array];
            NSMutableDictionary<NSNumber *, NSValue *> *rects = [NSMutableDictionary dictionary];
            for (DominoV2TileObservation *tile in v2.hand) {
                [mine addObject:@(tile.tileIndex)];
                rects[@(tile.tileIndex)] = [NSValue valueWithCGRect:tile.rect];
            }
            result.handTileRects = [rects copy];
            NSMutableArray<NSNumber *> *played = [NSMutableArray array];
            for (DominoV2TileObservation *tile in v2.board) [played addObject:@(tile.tileIndex)];
            if (v2.endsKnown) {
                result.end0Label = @"طرف V2";
                result.end1Label = @"طرف V2";
            }
            if (v2.valid) {
                NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:@{
                    @"mine": mine,
                    @"played": played,
                    @"handCounts": v2.handCounts ?: @[]
                }];
                if (v2.endsKnown) state[@"ends"] = @[@(v2.end0), @(v2.end1)];
                if (v2.endsKnown) state[@"endLabels"] = @[@"طرف V2", @"طرف V2"];
                result.detectedState = state;
            }
            CGImageRelease(cgImage);

            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(result);
            });
        });
    });
}

@end
