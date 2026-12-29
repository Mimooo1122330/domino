#import <UIKit/UIKit.h>
#import "DominoV2Types.h"

NS_ASSUME_NONNULL_BEGIN

@interface DominoV2TileRecognizer : NSObject
- (DominoV2ScanState *)recognizeImage:(CGImageRef)image
                         calibration:(DominoV2Calibration)calibration;
@end

NS_ASSUME_NONNULL_END
