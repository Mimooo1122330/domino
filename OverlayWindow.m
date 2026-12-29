#import "OverlayWindow.h"
#import "DominoEngine.h"
#import "ScreenScanner.h"

@interface OverlayRootViewController : UIViewController
@end

@implementation OverlayRootViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
}
- (BOOL)prefersStatusBarHidden {
    return NO;
}
@end

@interface OverlayWindow ()
@property (nonatomic, strong) UIButton *floatingButton;
@property (nonatomic, strong) UIView *topBarView;
@property (nonatomic, strong) UIButton *scanButton;
@property (nonatomic, strong) UIButton *resetButton;
@property (nonatomic, strong) UIButton *teamButton;
@property (nonatomic, strong) UIButton *ruleButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UILabel *suggestionLabel;
@property (nonatomic, strong) UILabel *detailsLabel;
@property (nonatomic, strong) UILabel *debugLabel;
@property (nonatomic, strong, nullable) UIView *handHighlightView;
@property (nonatomic, strong, nullable) UIView *boardHighlightView;
@property (nonatomic, assign) NSUInteger highlightToken;
@property (nonatomic, assign) BOOL isExpanded;
@property (nonatomic, assign) BOOL isComputing;
@property (nonatomic, strong, nullable) NSTimer *scanTimer;
@property (nonatomic, copy, nullable) NSString *lastScanSignature;
@end

@implementation OverlayWindow

+ (nullable UIWindowScene *)activeWindowScene API_AVAILABLE(ios(13.0)) {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            return ws;
        }
        if (!fallback) fallback = ws;
    }
    return fallback;
}

+ (instancetype)sharedOverlay {
    static OverlayWindow *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (@available(iOS 13.0, *)) {
            UIWindowScene *scene = [self activeWindowScene];
            if (scene) {
                instance = [[OverlayWindow alloc] initWithWindowScene:scene];
            } else {
                instance = [[OverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
            }
        } else {
            instance = [[OverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        }
    });
    return instance;
}

- (instancetype)initWithWindowScene:(UIWindowScene *)windowScene API_AVAILABLE(ios(13.0)) {
    self = [super initWithWindowScene:windowScene];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (void)commonInit {
    self.windowLevel = UIWindowLevelAlert + 100.0;
    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;

    OverlayRootViewController *rootVC = [[OverlayRootViewController alloc] init];
    self.rootViewController = rootVC;

    [self setupFloatingButton];
    [self setupTopBarView];
}

- (void)setupFloatingButton {
    CGFloat size = 48.0;
    CGRect bounds = [UIScreen mainScreen].bounds;
    self.floatingButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.floatingButton.frame = CGRectMake(bounds.size.width - size - 12.0, 110.0, size, size);
    self.floatingButton.backgroundColor = [UIColor colorWithRed:0.08 green:0.32 blue:0.23 alpha:0.95];
    self.floatingButton.layer.cornerRadius = size / 2.0;
    self.floatingButton.layer.borderWidth = 2.0;
    self.floatingButton.layer.borderColor = [UIColor colorWithRed:0.95 green:0.76 blue:0.31 alpha:1.0].CGColor;
    self.floatingButton.layer.shadowColor = [UIColor blackColor].CGColor;
    self.floatingButton.layer.shadowOpacity = 0.45;
    self.floatingButton.layer.shadowOffset = CGSizeMake(0, 3);
    self.floatingButton.layer.shadowRadius = 6.0;

    [self.floatingButton setTitle:@"🁢" forState:UIControlStateNormal];
    self.floatingButton.titleLabel.font = [UIFont boldSystemFontOfSize:24.0];
    [self.floatingButton setTitleColor:[UIColor colorWithRed:0.96 green:0.94 blue:0.86 alpha:1.0]
                              forState:UIControlStateNormal];
    [self.floatingButton addTarget:self
                            action:@selector(toggleTopBar)
                  forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                          action:@selector(handleButtonPan:)];
    [self.floatingButton addGestureRecognizer:pan];

    [self.rootViewController.view addSubview:self.floatingButton];
}

- (UIButton *)makePillButtonWithTitle:(NSString *)title bg:(UIColor *)bg fg:(UIColor *)fg action:(SEL)sel {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = bg;
    btn.layer.cornerRadius = 6.0;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:fg forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:11.5];
    btn.titleLabel.adjustsFontSizeToFitWidth = YES;
    btn.titleLabel.minimumScaleFactor = 0.8;
    [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)setupTopBarView {
    CGRect bounds = [UIScreen mainScreen].bounds;
    CGFloat safeTop = 48.0;
    if (@available(iOS 11.0, *)) {
        CGFloat inset = self.safeAreaInsets.top;
        if (inset > 20.0) safeTop = inset;
    }

    CGFloat marginX = 8.0;
    CGFloat width = bounds.size.width - marginX * 2.0;
    CGFloat height = 128.0;

    self.topBarView = [[UIView alloc] initWithFrame:CGRectMake(marginX, safeTop, width, height)];
    self.topBarView.backgroundColor = [UIColor colorWithRed:0.06 green:0.18 blue:0.14 alpha:0.93];
    self.topBarView.layer.cornerRadius = 12.0;
    self.topBarView.layer.borderWidth = 1.2;
    self.topBarView.layer.borderColor = [UIColor colorWithRed:0.95 green:0.76 blue:0.31 alpha:0.85].CGColor;
    self.topBarView.layer.shadowColor = [UIColor blackColor].CGColor;
    self.topBarView.layer.shadowOpacity = 0.45;
    self.topBarView.layer.shadowOffset = CGSizeMake(0, 3);
    self.topBarView.layer.shadowRadius = 8.0;
    self.topBarView.hidden = YES;
    self.topBarView.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;

    // Row 1 (y=6, h=28): Compact control bar [✕] [عادية] [٢×٢] [دور جديد] [فحص الشاشة]
    CGFloat y1 = 6.0, h1 = 26.0, pad = 6.0;
    self.closeButton = [self makePillButtonWithTitle:@"✕"
                                                  bg:[UIColor colorWithWhite:1.0 alpha:0.12]
                                                  fg:[UIColor whiteColor]
                                              action:@selector(toggleTopBar)];
    self.closeButton.frame = CGRectMake(pad, y1, 28.0, h1);
    [self.topBarView addSubview:self.closeButton];

    self.ruleButton = [self makePillButtonWithTitle:@"عادية"
                                                 bg:[UIColor colorWithWhite:1.0 alpha:0.12]
                                                 fg:[UIColor colorWithWhite:0.92 alpha:1.0]
                                             action:@selector(cycleRuleMode)];
    self.ruleButton.frame = CGRectMake(CGRectGetMaxX(self.closeButton.frame) + 5.0, y1, 56.0, h1);
    [self.topBarView addSubview:self.ruleButton];

    self.teamButton = [self makePillButtonWithTitle:@"٢×٢"
                                                 bg:[UIColor colorWithWhite:1.0 alpha:0.12]
                                                 fg:[UIColor colorWithRed:0.95 green:0.76 blue:0.31 alpha:1.0]
                                             action:@selector(cycleTeamMode)];
    self.teamButton.frame = CGRectMake(CGRectGetMaxX(self.ruleButton.frame) + 5.0, y1, 48.0, h1);
    [self.topBarView addSubview:self.teamButton];

    self.resetButton = [self makePillButtonWithTitle:@"دور جديد"
                                                  bg:[UIColor colorWithRed:0.55 green:0.18 blue:0.18 alpha:0.85]
                                                  fg:[UIColor whiteColor]
                                              action:@selector(handleResetSession)];
    self.resetButton.frame = CGRectMake(CGRectGetMaxX(self.teamButton.frame) + 5.0, y1, 62.0, h1);
    [self.topBarView addSubview:self.resetButton];

    CGFloat scanX = CGRectGetMaxX(self.resetButton.frame) + 6.0;
    CGFloat scanW = MAX(72.0, width - scanX - pad);
    self.scanButton = [self makePillButtonWithTitle:@"فحص الشاشة"
                                                 bg:[UIColor colorWithRed:0.95 green:0.76 blue:0.31 alpha:1.0]
                                                 fg:[UIColor colorWithRed:0.08 green:0.12 blue:0.10 alpha:1.0]
                                             action:@selector(handleScanAndCompute)];
    self.scanButton.frame = CGRectMake(scanX, y1, scanW, h1);
    [self.topBarView addSubview:self.scanButton];

    // Row 2 (y=36, h=34): Main bold recommendation
    self.suggestionLabel = [[UILabel alloc] initWithFrame:CGRectMake(8.0, 36.0, width - 16.0, 34.0)];
    self.suggestionLabel.text = @"اضغط «فحص الشاشة» لتحليل يدك والطاولة";
    self.suggestionLabel.textColor = [UIColor colorWithRed:0.98 green:0.90 blue:0.55 alpha:1.0];
    self.suggestionLabel.font = [UIFont boldSystemFontOfSize:13.5];
    self.suggestionLabel.textAlignment = NSTextAlignmentRight;
    self.suggestionLabel.numberOfLines = 2;
    self.suggestionLabel.adjustsFontSizeToFitWidth = YES;
    self.suggestionLabel.minimumScaleFactor = 0.78;
    [self.topBarView addSubview:self.suggestionLabel];

    // Row 3 (y=72, h=22): Reason (why) + alternates + opponent warnings
    self.detailsLabel = [[UILabel alloc] initWithFrame:CGRectMake(8.0, 72.0, width - 16.0, 22.0)];
    self.detailsLabel.text = @"";
    self.detailsLabel.textColor = [UIColor colorWithWhite:0.86 alpha:1.0];
    self.detailsLabel.font = [UIFont systemFontOfSize:10.5];
    self.detailsLabel.textAlignment = NSTextAlignmentRight;
    self.detailsLabel.numberOfLines = 2;
    self.detailsLabel.adjustsFontSizeToFitWidth = YES;
    self.detailsLabel.minimumScaleFactor = 0.78;
    [self.topBarView addSubview:self.detailsLabel];

    // Row 4 (y=96, h=26): Compact Debug Preview of detected hand & board
    self.debugLabel = [[UILabel alloc] initWithFrame:CGRectMake(8.0, 96.0, width - 16.0, 26.0)];
    self.debugLabel.text = @"يدك: — | الأرض: —";
    self.debugLabel.textColor = [UIColor colorWithRed:0.65 green:0.93 blue:0.78 alpha:1.0];
    self.debugLabel.font = [UIFont monospacedSystemFontOfSize:9.5 weight:UIFontWeightMedium];
    self.debugLabel.textAlignment = NSTextAlignmentRight;
    self.debugLabel.numberOfLines = 2;
    self.debugLabel.adjustsFontSizeToFitWidth = YES;
    self.debugLabel.minimumScaleFactor = 0.70;
    self.debugLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    self.debugLabel.layer.cornerRadius = 5.0;
    self.debugLabel.clipsToBounds = YES;
    [self.topBarView addSubview:self.debugLabel];

    UIPanGestureRecognizer *barPan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                             action:@selector(handleTopBarPan:)];
    [self.topBarView addGestureRecognizer:barPan];

    [self.rootViewController.view addSubview:self.topBarView];
}

- (void)showOverlay {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (@available(iOS 13.0, *)) {
            if (!self.windowScene) {
                UIWindowScene *scene = [[self class] activeWindowScene];
                if (scene) {
                    self.windowScene = scene;
                }
            }
        }
        self.frame = [UIScreen mainScreen].bounds;
        self.hidden = NO;
        if (!self.scanTimer) {
            self.scanTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                               target:self
                                                             selector:@selector(autoScanTick:)
                                                             userInfo:nil
                                                              repeats:YES];
        }
    });
}

- (void)toggleTopBar {
    self.isExpanded = !self.isExpanded;
    if (self.isExpanded) {
        self.topBarView.hidden = NO;
        self.topBarView.alpha = 0.0;
        [UIView animateWithDuration:0.16 animations:^{
            self.topBarView.alpha = 1.0;
        }];
    } else {
        [UIView animateWithDuration:0.14 animations:^{
            self.topBarView.alpha = 0.0;
        } completion:^(BOOL finished) {
            self.topBarView.hidden = YES;
        }];
    }
}

- (void)cycleTeamMode {
    DominoEngine *eng = [DominoEngine sharedEngine];
    eng.teamMode = (DominoTeamMode)((eng.teamMode + 1) % 3);
    NSString *title = @"٢×٢";
    if (eng.teamMode == DominoTeamModeDuel1v1) title = @"١×١";
    else if (eng.teamMode == DominoTeamModeSoloFour) title = @"رباعي";
    [self.teamButton setTitle:title forState:UIControlStateNormal];
}

- (void)cycleRuleMode {
    DominoEngine *eng = [DominoEngine sharedEngine];
    eng.gameRule = (eng.gameRule == DominoGameRuleClassic) ? DominoGameRuleAllFives : DominoGameRuleClassic;
    NSString *title = (eng.gameRule == DominoGameRuleAllFives) ? @"أمريكاني" : @"عادية";
    [self.ruleButton setTitle:title forState:UIControlStateNormal];
}

- (void)handleResetSession {
    [[DominoEngine sharedEngine] resetSession];
    self.lastScanSignature = nil;
    [self clearHighlights];
    [self updateSuggestionText:@"تم تصفير الجلسة — دور جديد"
                       details:@"اضغط «فحص الشاشة» عند بداية الدور"
                  debugPreview:@"يدك: — | الأرض: —"];
}

- (void)handleButtonPan:(UIPanGestureRecognizer *)gesture {
    UIView *container = self.rootViewController.view;
    CGPoint translation = [gesture translationInView:container];
    CGPoint center = self.floatingButton.center;
    center.x += translation.x;
    center.y += translation.y;

    CGFloat halfW = self.floatingButton.bounds.size.width / 2.0;
    CGFloat halfH = self.floatingButton.bounds.size.height / 2.0;
    CGRect bounds = container.bounds;
    center.x = MAX(halfW + 6.0, MIN(bounds.size.width - halfW - 6.0, center.x));
    center.y = MAX(halfH + 44.0, MIN(bounds.size.height - halfH - 20.0, center.y));

    self.floatingButton.center = center;
    [gesture setTranslation:CGPointZero inView:container];
}

- (void)handleTopBarPan:(UIPanGestureRecognizer *)gesture {
    UIView *container = self.rootViewController.view;
    CGPoint translation = [gesture translationInView:container];
    CGPoint center = self.topBarView.center;
    center.y += translation.y;

    CGFloat halfH = self.topBarView.bounds.size.height / 2.0;
    CGRect bounds = container.bounds;
    center.y = MAX(halfH + 36.0, MIN(bounds.size.height - halfH - 20.0, center.y));

    self.topBarView.center = center;
    [gesture setTranslation:CGPointZero inView:container];
}

#pragma mark - Visual Highlighting (Touch-Transparent Glowing Frames)

- (void)clearHighlights {
    self.highlightToken++;
    [self.handHighlightView removeFromSuperview];
    self.handHighlightView = nil;
    [self.boardHighlightView removeFromSuperview];
    self.boardHighlightView = nil;
}

- (UIView *)createGlowFrameWithRect:(CGRect)rect color:(UIColor *)color {
    CGRect expanded = CGRectInset(rect, -3.0, -3.0);
    UIView *v = [[UIView alloc] initWithFrame:expanded];
    v.userInteractionEnabled = NO;
    v.backgroundColor = [color colorWithAlphaComponent:0.16];
    v.layer.cornerRadius = 8.0;
    v.layer.borderWidth = 3.5;
    v.layer.borderColor = color.CGColor;
    v.layer.shadowColor = color.CGColor;
    v.layer.shadowOpacity = 0.95;
    v.layer.shadowOffset = CGSizeZero;
    v.layer.shadowRadius = 10.0;
    return v;
}

- (void)showHighlightsForHandRect:(CGRect)handRect boardEndRect:(CGRect)boardEndRect {
    [self clearHighlights];
    NSUInteger token = self.highlightToken;

    if (!CGRectIsEmpty(handRect)) {
        UIColor *greenGlow = [UIColor colorWithRed:0.18 green:0.85 blue:0.45 alpha:1.0];
        self.handHighlightView = [self createGlowFrameWithRect:handRect color:greenGlow];
        [self.rootViewController.view insertSubview:self.handHighlightView belowSubview:self.topBarView];
    }

    if (!CGRectIsEmpty(boardEndRect)) {
        UIColor *goldGlow = [UIColor colorWithRed:0.96 green:0.78 blue:0.25 alpha:1.0];
        self.boardHighlightView = [self createGlowFrameWithRect:boardEndRect color:goldGlow];
        [self.rootViewController.view insertSubview:self.boardHighlightView belowSubview:self.topBarView];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.highlightToken != token) return;
        [UIView animateWithDuration:0.35 animations:^{
            strongSelf.handHighlightView.alpha = 0.0;
            strongSelf.boardHighlightView.alpha = 0.0;
        } completion:^(BOOL finished) {
            if (strongSelf.highlightToken == token) {
                [strongSelf clearHighlights];
            }
        }];
    });
}

#pragma mark - Scan & Compute Pipeline

- (void)autoScanTick:(NSTimer *)timer {
    if (!self.isComputing && !self.hidden) {
        [self handleScanAndCompute];
    }
}

- (void)handleScanAndCompute {
    if (self.isComputing) return;
    self.isComputing = YES;
    self.scanButton.enabled = NO;
    [self clearHighlights];

    // Temporarily hide the overlay window during snapshot capture so nothing obscures the board.
    self.hidden = YES;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        [[ScreenScanner sharedScanner] scanScreenWithCompletion:^(DominoScanResult * _Nonnull scanResult) {
            __strong typeof(weakSelf) innerSelf = weakSelf;
            if (!innerSelf) return;

            innerSelf.hidden = NO;

            NSString *signature = [NSString stringWithFormat:@"%@|%@",
                                   scanResult.debugSummary ?: @"",
                                   scanResult.statusMessage ?: @""];
            BOOL unchanged = [signature isEqualToString:innerSelf.lastScanSignature];
            innerSelf.lastScanSignature = signature;
            if (unchanged) {
                innerSelf.isComputing = NO;
                innerSelf.scanButton.enabled = YES;
                return;
            }

            if (!scanResult.detectedState) {
                innerSelf.isComputing = NO;
                innerSelf.scanButton.enabled = YES;
                [innerSelf updateSuggestionText:@"لم يتم العثور على أحجار في يدك."
                                        details:scanResult.statusMessage
                                   debugPreview:scanResult.debugSummary];
                return;
            }

            [innerSelf updateSuggestionText:@"جاري التحليل (Monte Carlo)..."
                                    details:scanResult.statusMessage
                               debugPreview:scanResult.debugSummary];

            [[DominoEngine sharedEngine] computeBestMoveWithStateDictionary:scanResult.detectedState
                                                                 completion:^(NSDictionary * _Nullable result,
                                                                              NSError * _Nullable error) {
                __strong typeof(weakSelf) finalSelf = weakSelf;
                if (!finalSelf) return;
                finalSelf.isComputing = NO;
                finalSelf.scanButton.enabled = YES;

                if (error || !result) {
                    [finalSelf updateSuggestionText:@"حدث خطأ أثناء الحساب."
                                            details:error.localizedDescription
                                       debugPreview:scanResult.debugSummary];
                    return;
                }

                NSString *mainText = result[@"text"] ?: @"لا يوجد اقتراح";
                NSMutableArray<NSString *> *detailParts = [NSMutableArray array];

                NSString *why = result[@"why"];
                if ([why isKindOfClass:[NSString class]] && why.length > 0) {
                    [detailParts addObject:[NSString stringWithFormat:@"السبب: %@", why]];
                }

                NSArray *topMoves = result[@"topMoves"];
                if ([topMoves isKindOfClass:[NSArray class]] && topMoves.count > 1) {
                    NSMutableArray<NSString *> *alts = [NSMutableArray array];
                    for (NSUInteger i = 1; i < MIN(topMoves.count, (NSUInteger)3); i++) {
                        NSDictionary *m = topMoves[i];
                        NSArray *pips = m[@"pips"];
                        if ([pips isKindOfClass:[NSArray class]] && pips.count == 2) {
                            [alts addObject:[NSString stringWithFormat:@"[%@|%@] %@%%",
                                             pips[1], pips[0], m[@"winRate"] ?: @0]];
                        }
                    }
                    if (alts.count > 0) {
                        [detailParts addObject:[NSString stringWithFormat:@"بدائل: %@",
                                                [alts componentsJoinedByString:@" ، "]]];
                    }
                }

                NSArray *warnings = result[@"warnings"];
                if ([warnings isKindOfClass:[NSArray class]] && warnings.count > 0) {
                    [detailParts addObject:[NSString stringWithFormat:@"⚠ %@",
                                            [warnings componentsJoinedByString:@" • "]]];
                }

                [finalSelf updateSuggestionText:mainText
                                        details:[detailParts componentsJoinedByString:@" | "]
                                   debugPreview:scanResult.debugSummary];

                // Draw glowing green frame on recommended hand tile + glowing gold frame on target board end
                BOOL isPass = [result[@"pass"] boolValue];
                if (!isPass && result[@"tile"] != [NSNull null]) {
                    NSNumber *tileNum = result[@"tile"];
                    NSValue *handVal = scanResult.handTileRects[tileNum];
                    CGRect handRect = handVal ? [handVal CGRectValue] : CGRectZero;

                    NSInteger sideIdx = [result[@"side"] integerValue];
                    CGRect endRect = CGRectZero;
                    if (sideIdx == 0) endRect = scanResult.end0Rect;
                    else if (sideIdx == 1) endRect = scanResult.end1Rect;

                    [finalSelf showHighlightsForHandRect:handRect boardEndRect:endRect];
                }
            }];
        }];
    });
}

- (void)updateSuggestionText:(NSString *)text
                     details:(nullable NSString *)details
                debugPreview:(nullable NSString *)debugPreview {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.suggestionLabel.text = text ?: @"";
        if (details) {
            self.detailsLabel.text = details;
        }
        if (debugPreview) {
            self.debugLabel.text = [NSString stringWithFormat:@" %@ ", debugPreview];
        }
    });
}

#pragma mark - Touch Pass-Through

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = [super hitTest:point withEvent:event];
    if (hitView == self || hitView == self.rootViewController.view ||
        hitView == self.handHighlightView || hitView == self.boardHighlightView) {
        return nil;
    }
    return hitView;
}

@end
