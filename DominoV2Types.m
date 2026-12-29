#import "DominoV2Types.h"

@implementation DominoV2TileObservation
@end

@implementation DominoV2ScanState
@end

NSInteger DominoV2TileIndex(NSInteger a, NSInteger b) {
    if (a < 0 || a > 6 || b < 0 || b > 6) return -1;
    NSInteger lo = MIN(a, b);
    NSInteger hi = MAX(a, b);
    return lo * 7 - (lo * (lo - 1)) / 2 + (hi - lo);
}

static BOOL AddObservation(NSMutableSet<NSNumber *> *seen,
                           DominoV2TileObservation *tile,
                           NSMutableArray<NSString *> *errors,
                           NSString *zone) {
    if (tile.tileIndex < 0 || tile.tileIndex >= 28) {
        [errors addObject:[NSString stringWithFormat:@"%@: حجر خارج مجموعة 28", zone]];
        return NO;
    }
    NSNumber *key = @(tile.tileIndex);
    if ([seen containsObject:key]) {
        [errors addObject:[NSString stringWithFormat:@"%@: حجر مكرر [%ld|%ld]", zone, (long)tile.pipA, (long)tile.pipB]];
        return NO;
    }
    if (tile.confidence < 0.70f) {
        [errors addObject:[NSString stringWithFormat:@"%@: ثقة منخفضة %.0f%%", zone, tile.confidence * 100.0f]];
        return NO;
    }
    [seen addObject:key];
    return YES;
}

BOOL DominoV2ValidateState(DominoV2ScanState *state) {
    NSMutableArray<NSString *> *errors = [NSMutableArray array];
    NSMutableSet<NSNumber *> *seen = [NSMutableSet set];
    for (DominoV2TileObservation *tile in state.hand) AddObservation(seen, tile, errors, @"اليد");
    for (DominoV2TileObservation *tile in state.board) AddObservation(seen, tile, errors, @"الطاولة");
    if (state.hand.count < 1 || state.hand.count > 7) {
        [errors addObject:@"عدد أحجار اليد غير منطقي"];
    }
    if (state.board.count > 0 && !state.endsKnown) {
        [errors addObject:@"أطراف الطاولة غير مؤكدة"];
    }
    if (state.endsKnown && (state.end0 < 0 || state.end0 > 6 || state.end1 < 0 || state.end1 > 6)) {
        [errors addObject:@"قيمة طرف خارج المدى 0..6"];
    }
    state.validationErrors = [errors copy];
    state.valid = errors.count == 0;
    state.diagnostic = state.valid
        ? [NSString stringWithFormat:@"قراءة سليمة: اليد %lu، الطاولة %lu، ثقة %.0f%%", (unsigned long)state.hand.count, (unsigned long)state.board.count, state.confidence * 100.0f]
        : [NSString stringWithFormat:@"قراءة مرفوضة: %@", [errors componentsJoinedByString:@"؛ "]];
    state.signature = DominoV2StateSignature(state);
    return state.valid;
}

NSString *DominoV2StateSignature(DominoV2ScanState *state) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (DominoV2TileObservation *tile in state.hand) [parts addObject:[NSString stringWithFormat:@"h%ld", (long)tile.tileIndex]];
    for (DominoV2TileObservation *tile in state.board) [parts addObject:[NSString stringWithFormat:@"b%ld", (long)tile.tileIndex]];
    [parts addObject:[NSString stringWithFormat:@"e%ld,%ld", (long)state.end0, (long)state.end1]];
    return [parts componentsJoinedByString:@"|"];
}
