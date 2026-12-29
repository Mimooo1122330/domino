#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    CGRect hand;
    CGRect board;
    CGRect topOpponent;
    CGRect leftOpponent;
    CGRect rightOpponent;
    CGSize imageSize;
    CGFloat scale;
    BOOL landscape;
} DominoV2Calibration;

@interface DominoV2TileObservation : NSObject
@property (nonatomic, assign) NSInteger tileIndex;
@property (nonatomic, assign) NSInteger pipA;
@property (nonatomic, assign) NSInteger pipB;
@property (nonatomic, assign) CGRect rect;
@property (nonatomic, assign) float confidence;
@property (nonatomic, copy) NSString *zone;
@end

@interface DominoV2ScanState : NSObject
@property (nonatomic, copy) NSArray<DominoV2TileObservation *> *hand;
@property (nonatomic, copy) NSArray<DominoV2TileObservation *> *board;
@property (nonatomic, assign) NSInteger end0;
@property (nonatomic, assign) NSInteger end1;
@property (nonatomic, copy) NSArray<NSNumber *> *handCounts;
@property (nonatomic, assign) BOOL endsKnown;
@property (nonatomic, assign) BOOL valid;
@property (nonatomic, assign) float confidence;
@property (nonatomic, copy) NSArray<NSString *> *validationErrors;
@property (nonatomic, copy) NSString *diagnostic;
@property (nonatomic, copy) NSString *signature;
@end

FOUNDATION_EXPORT NSInteger DominoV2TileIndex(NSInteger a, NSInteger b);
FOUNDATION_EXPORT BOOL DominoV2ValidateState(DominoV2ScanState *state);
FOUNDATION_EXPORT NSString *DominoV2StateSignature(DominoV2ScanState *state);

NS_ASSUME_NONNULL_END
