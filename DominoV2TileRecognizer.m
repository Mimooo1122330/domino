#import "DominoV2TileRecognizer.h"
#import "DominoV2Calibration.h"
#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { int x0, y0, x1, y1; } V2Rect;
typedef struct { V2Rect rect; int a, b; float confidence; } V2Tile;

static int TileIndex(int a, int b) { return (int)DominoV2TileIndex(a, b); }

static BOOL NeutralPixel(int r, int g, int b) {
    int hi = MAX(r, MAX(g, b));
    int lo = MIN(r, MIN(g, b));
    return r > 42 && (hi - lo) < 38 && abs(g-r) < 31 && abs(b-r) < 31;
}

static int PipCount(const uint8_t *gray, int W, int H, V2Rect r, BOOL firstHalf) {
    int w = r.x1-r.x0, h = r.y1-r.y0;
    int x0=r.x0, y0=r.y0, x1=r.x1, y1=r.y1;
    if (h >= w) {
        if (firstHalf) y1 = y0 + h/2; else y0 = y0 + h/2;
    } else {
        if (firstHalf) x1 = x0 + w/2; else x0 = x0 + w/2;
    }
    x0 += MAX(1, (x1-x0)/10); x1 -= MAX(1, (x1-x0)/10);
    y0 += MAX(1, (y1-y0)/10); y1 -= MAX(1, (y1-y0)/10);
    if (x1-x0 < 5 || y1-y0 < 5) return -1;
    int hist[256] = {0};
    for (int y=y0; y<y1; y++) for (int x=x0; x<x1; x++) hist[gray[y*W+x]]++;
    int total=(x1-x0)*(y1-y0), acc=0, bg=0;
    for (int i=0; i<256; i++) { acc += hist[i]; if (acc >= (total*3)/4) { bg=i; break; } }
    if (bg < 32) return -1;
    int threshold = MAX(8, (int)(bg*0.62f));
    int rw=x1-x0, rh=y1-y0, n=rw*rh;
    uint8_t *seen=calloc((size_t)n,1); int *queue=malloc((size_t)n*sizeof(int));
    if (!seen || !queue) { free(seen); free(queue); return -1; }
    int count=0;
    for (int yy=0; yy<rh; yy++) for (int xx=0; xx<rw; xx++) {
        int start=yy*rw+xx;
        if (seen[start] || gray[(y0+yy)*W+x0+xx] >= threshold) continue;
        int head=0, tail=0, area=0, minx=xx,maxx=xx,miny=yy,maxy=yy;
        seen[start]=1; queue[tail++]=start;
        while (head<tail) {
            int p=queue[head++], py=p/rw, px=p%rw; area++;
            minx=MIN(minx,px); maxx=MAX(maxx,px); miny=MIN(miny,py); maxy=MAX(maxy,py);
            const int dx[4]={-1,1,0,0}, dy[4]={0,0,-1,1};
            for (int k=0;k<4;k++) { int nx=px+dx[k], ny=py+dy[k];
                if(nx<0||ny<0||nx>=rw||ny>=rh) continue;
                int q=ny*rw+nx;
                if(!seen[q] && gray[(y0+ny)*W+x0+nx] < threshold) { seen[q]=1; queue[tail++]=q; }
            }
        }
        int bw=maxx-minx+1,bh=maxy-miny+1;
        float fill=(float)area/(float)(bw*bh);
        if (area >= MAX(3,total/120) && area <= total/5 && bw >= 2 && bh >= 2 && fill >= .28f) count++;
    }
    free(seen); free(queue);
    return count > 6 ? 6 : count;
}

static int DetectRects(const uint8_t *mask, int W, int H, CGRect region, V2Rect *out, int maxOut) {
    int x0=MAX(0,(int)CGRectGetMinX(region)), y0=MAX(0,(int)CGRectGetMinY(region));
    int x1=MIN(W,(int)CGRectGetMaxX(region)), y1=MIN(H,(int)CGRectGetMaxY(region));
    int rw=x1-x0, rh=y1-y0; if(rw<=0||rh<=0) return 0;
    uint8_t *seen=calloc((size_t)rw*rh,1); int *queue=malloc((size_t)rw*rh*sizeof(int));
    if(!seen||!queue) { free(seen); free(queue); return 0; }
    int count=0;
    for(int y=0;y<rh;y++) for(int x=0;x<rw;x++) {
        int start=y*rw+x; if(seen[start]||!mask[(y0+y)*W+x0+x]) continue;
        int head=0,tail=0,minx=x,maxx=x,miny=y,maxy=y,area=0;
        seen[start]=1;queue[tail++]=start;
        while(head<tail){int p=queue[head++],py=p/rw,px=p%rw;area++;minx=MIN(minx,px);maxx=MAX(maxx,px);miny=MIN(miny,py);maxy=MAX(maxy,py);
            const int dx[4]={-1,1,0,0},dy[4]={0,0,-1,1};
            for(int k=0;k<4;k++){int nx=px+dx[k],ny=py+dy[k];if(nx<0||ny<0||nx>=rw||ny>=rh)continue;int q=ny*rw+nx;if(!seen[q]&&mask[(y0+ny)*W+x0+nx]){seen[q]=1;queue[tail++]=q;}}
        }
        int bw=maxx-minx+1,bh=maxy-miny+1,shortSide=MIN(bw,bh),longSide=MAX(bw,bh);
        float ratio=(float)longSide/(float)MAX(1,shortSide), fill=(float)area/(float)(bw*bh);
        if(count<maxOut && shortSide>=MAX(10,(int)(MIN(W,H)*.018f)) && ratio>=1.15f && ratio<=3.2f && fill>=.35f)
            out[count++]=(V2Rect){x0+minx,y0+miny,x0+maxx+1,y0+maxy+1};
    }
    free(seen);free(queue);return count;
}

@implementation DominoV2TileRecognizer

- (DominoV2ScanState *)recognizeImage:(CGImageRef)image calibration:(DominoV2Calibration)c {
    DominoV2ScanState *state=[DominoV2ScanState new];
    state.hand=@[]; state.board=@[]; state.handCounts=@[]; state.confidence=0;
    int W=(int)CGImageGetWidth(image), H=(int)CGImageGetHeight(image);
    if(![DominoV2Calibrator isCalibrationUsable:c] || W<160 || H<160){ state.diagnostic=@"معايرة أو صورة غير صالحة"; state.valid=NO; return state; }
    size_t pixels=(size_t)W*H; uint8_t *rgba=calloc(pixels*4,1), *gray=malloc(pixels), *mask=calloc(pixels,1);
    if(!rgba||!gray||!mask){free(rgba);free(gray);free(mask);state.diagnostic=@"ذاكرة غير كافية";return state;}
    CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB(); CGContextRef ctx=CGBitmapContextCreate(rgba,W,H,8,W*4,cs,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);CGColorSpaceRelease(cs);
    if(!ctx){free(rgba);free(gray);free(mask);state.diagnostic=@"تعذر إنشاء سياق الصورة";return state;}
    CGContextDrawImage(ctx,CGRectMake(0,0,W,H),image);CGContextRelease(ctx);
    for(size_t i=0;i<pixels;i++){int r=rgba[i*4],g=rgba[i*4+1],b=rgba[i*4+2];gray[i]=(uint8_t)((r*77+g*150+b*29)>>8);mask[i]=NeutralPixel(r,g,b);}
    V2Rect handRects[12], boardRects[32];
    int handN=DetectRects(mask,W,H,c.hand,handRects,12), boardN=DetectRects(mask,W,H,c.board,boardRects,32);
    NSMutableArray *hand=[NSMutableArray array], *board=[NSMutableArray array]; NSMutableSet *used=[NSMutableSet set]; float confSum=0;
    for(int i=0;i<handN;i++){int a=PipCount(gray,W,H,handRects[i],YES),b=PipCount(gray,W,H,handRects[i],NO),idx=TileIndex(a,b);if(idx<0)continue;DominoV2TileObservation*t=[DominoV2TileObservation new];t.tileIndex=idx;t.pipA=a;t.pipB=b;t.rect=CGRectMake(handRects[i].x0/c.scale,handRects[i].y0/c.scale,(handRects[i].x1-handRects[i].x0)/c.scale,(handRects[i].y1-handRects[i].y0)/c.scale);t.confidence=(a>=0&&b>=0)?.92f:.35f;t.zone=@"hand";if(![used containsObject:@(idx)]){[used addObject:@(idx)];[hand addObject:t];confSum+=t.confidence;}}
    for(int i=0;i<boardN;i++){int a=PipCount(gray,W,H,boardRects[i],YES),b=PipCount(gray,W,H,boardRects[i],NO),idx=TileIndex(a,b);if(idx<0)continue;DominoV2TileObservation*t=[DominoV2TileObservation new];t.tileIndex=idx;t.pipA=a;t.pipB=b;t.rect=CGRectMake(boardRects[i].x0/c.scale,boardRects[i].y0/c.scale,(boardRects[i].x1-boardRects[i].x0)/c.scale,(boardRects[i].y1-boardRects[i].y0)/c.scale);t.confidence=(a>=0&&b>=0)?.90f:.35f;t.zone=@"board";if(![used containsObject:@(idx)]){[used addObject:@(idx)];[board addObject:t];}}
    state.hand=[hand copy];state.board=[board copy];state.confidence=hand.count?(confSum/hand.count):0;

    // Derive open ends from the board adjacency graph. Each tile contributes
    // two geometric endpoints; an endpoint is closed when it touches another
    // tile. We only accept exactly two graph endpoints instead of guessing from
    // the two farthest rectangles.
    if (board.count == 1) {
        DominoV2TileObservation *only = board.firstObject;
        state.end0 = only.pipA;
        state.end1 = only.pipB;
        state.endsKnown = YES;
    } else if (board.count > 1) {
        NSMutableArray<NSNumber *> *openPips = [NSMutableArray array];
        CGFloat pad = MAX(4.0, (MIN(W, H) * 0.035) / MAX(1.0, c.scale));
        for (DominoV2TileObservation *tile in board) {
            CGRect r = tile.rect;
            BOOL vertical = r.size.height >= r.size.width;
            CGPoint p0 = vertical ? CGPointMake(CGRectGetMidX(r), CGRectGetMinY(r)) : CGPointMake(CGRectGetMinX(r), CGRectGetMidY(r));
            CGPoint p1 = vertical ? CGPointMake(CGRectGetMidX(r), CGRectGetMaxY(r)) : CGPointMake(CGRectGetMaxX(r), CGRectGetMidY(r));
            BOOL connected0 = NO, connected1 = NO;
            for (DominoV2TileObservation *other in board) {
                if (other == tile) continue;
                CGRect o = other.rect;
                CGRect expanded = CGRectInset(o, -pad, -pad);
                if (CGRectContainsPoint(expanded, p0)) connected0 = YES;
                if (CGRectContainsPoint(expanded, p1)) connected1 = YES;
            }
            if (!connected0) [openPips addObject:@(tile.pipA)];
            if (!connected1) [openPips addObject:@(tile.pipB)];
        }
        if (openPips.count == 2) {
            state.end0 = openPips[0].integerValue;
            state.end1 = openPips[1].integerValue;
            state.endsKnown = YES;
        }
    }
    NSMutableArray *counts=[NSMutableArray arrayWithObject:@(hand.count)];
    CGRect oppRegions[3]={c.topOpponent,c.leftOpponent,c.rightOpponent};
    for(int k=0;k<3;k++){V2Rect tmp[8];int n=DetectRects(mask,W,H,oppRegions[k],tmp,8);[counts addObject:@(MIN(7,MAX(0,n)))];}
    state.handCounts=[counts copy];
    free(rgba);free(gray);free(mask);
    DominoV2ValidateState(state); return state;
}
@end
