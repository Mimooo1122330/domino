#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OverlayWindow : UIWindow

+ (instancetype)sharedOverlay;

/// Attaches the overlay to the active UIWindowScene (if needed) and makes it visible.
- (void)showOverlay;

/// Updates the compact top bar with the best move, secondary details (why/alternates/warnings), and debug preview.
- (void)updateSuggestionText:(NSString *)text
                     details:(nullable NSString *)details
                debugPreview:(nullable NSString *)debugPreview;

@end

NS_ASSUME_NONNULL_END
