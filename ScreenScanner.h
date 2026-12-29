#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DominoScanResult : NSObject
@property (nonatomic, strong, nullable) UIImage *snapshot;
/// Ready-to-use state dictionary for DominoEngine (mine, played, ends, handCounts).
@property (nonatomic, strong, nullable) NSDictionary *detectedState;
/// Maps tile index (NSNumber 0..27) -> NSValue(CGRect) in UIKit screen points.
@property (nonatomic, strong) NSDictionary<NSNumber *, NSValue *> *handTileRects;
/// Screen-point rect for open end 0 (or CGRectZero if board is empty).
@property (nonatomic, assign) CGRect end0Rect;
/// Screen-point rect for open end 1 (or CGRectZero if board is empty).
@property (nonatomic, assign) CGRect end1Rect;
/// Geographic Arabic direction label for open end 0 (e.g. "جهة الأعلى", "جهة اليسار").
@property (nonatomic, copy, nullable) NSString *end0Label;
/// Geographic Arabic direction label for open end 1 (e.g. "جهة الأسفل", "جهة اليمين").
@property (nonatomic, copy, nullable) NSString *end1Label;
/// Pip value of open end 0 (-1 if empty).
@property (nonatomic, assign) NSInteger end0Value;
/// Pip value of open end 1 (-1 if empty).
@property (nonatomic, assign) NSInteger end1Value;
/// Compact debug preview showing detected hand & board tiles.
@property (nonatomic, copy) NSString *debugSummary;
/// Brief status string.
@property (nonatomic, copy) NSString *statusMessage;
@end

@interface ScreenScanner : NSObject

+ (instancetype)sharedScanner;

/// Captures a high-resolution (scale >= 2.0) UIImage snapshot of the primary app UIWindow.
/// Must be called on the main thread.
- (nullable UIImage *)captureMainWindowSnapshot;

/// Captures the screen and runs pixel-level CoreGraphics domino recognition on a background queue.
/// Completion is invoked on the main queue.
- (void)scanScreenWithCompletion:(void (^)(DominoScanResult *result))completion;

@end

NS_ASSUME_NONNULL_END
