#import "DominoV2Calibration.h"

@implementation DominoV2Calibrator

+ (DominoV2Calibration)calibrationForWindow:(UIWindow *)window imageSize:(CGSize)imageSize scale:(CGFloat)scale {
    CGSize points = window.bounds.size;
    BOOL landscape = points.width > points.height;
    CGFloat w = imageSize.width;
    CGFloat h = imageSize.height;
    DominoV2Calibration c = {0};
    c.imageSize = imageSize;
    c.scale = scale > 0.0 ? scale : 1.0;
    c.landscape = landscape;

    // Ratios are anchored to the host window, not a hard-coded pixel size.
    // The broad regions are narrowed by the recognizer's connected components.
    if (landscape) {
        c.hand = CGRectMake(0.02*w, 0.70*h, 0.96*w, 0.29*h);
        c.board = CGRectMake(0.08*w, 0.14*h, 0.84*w, 0.52*h);
        c.topOpponent = CGRectMake(0.25*w, 0.02*h, 0.50*w, 0.18*h);
        c.leftOpponent = CGRectMake(0.00*w, 0.18*h, 0.18*w, 0.52*h);
        c.rightOpponent = CGRectMake(0.82*w, 0.18*h, 0.18*w, 0.52*h);
    } else {
        c.hand = CGRectMake(0.02*w, 0.70*h, 0.96*w, 0.29*h);
        c.board = CGRectMake(0.04*w, 0.14*h, 0.92*w, 0.54*h);
        c.topOpponent = CGRectMake(0.18*w, 0.02*h, 0.64*w, 0.18*h);
        c.leftOpponent = CGRectMake(0.00*w, 0.20*h, 0.18*w, 0.48*h);
        c.rightOpponent = CGRectMake(0.82*w, 0.20*h, 0.18*w, 0.48*h);
    }
    return c;
}

+ (BOOL)isCalibrationUsable:(DominoV2Calibration)c {
    if (c.imageSize.width < 160.0 || c.imageSize.height < 160.0) return NO;
    return !CGRectIsEmpty(c.hand) && !CGRectIsEmpty(c.board) && c.scale > 0.0;
}

@end
