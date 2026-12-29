#import <UIKit/UIKit.h>
#import "DominoEngine.h"
#import "OverlayWindow.h"

static void DominoAssistantSetupOverlay(void) {
    static BOOL didScheduleObserver = NO;
    if (!didScheduleObserver) {
        didScheduleObserver = YES;
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification * _Nonnull note) {
            [[OverlayWindow sharedOverlay] showOverlay];
        }];
    }

    // Warm up JavaScriptCore engine in the background.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        (void)[DominoEngine sharedEngine];
    });

    [[OverlayWindow sharedOverlay] showOverlay];
}

__attribute__((constructor))
static void DominoAssistantEntry(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        DominoAssistantSetupOverlay();
    });
}
