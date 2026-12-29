#import <UIKit/UIKit.h>
#import "DominoV2Types.h"

NS_ASSUME_NONNULL_BEGIN

@interface DominoV2Calibrator : NSObject
+ (DominoV2Calibration)calibrationForWindow:(UIWindow *)window imageSize:(CGSize)imageSize scale:(CGFloat)scale;
+ (BOOL)isCalibrationUsable:(DominoV2Calibration)calibration;
@end

NS_ASSUME_NONNULL_END
