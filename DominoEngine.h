#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, DominoTeamMode) {
    DominoTeamModeSoloFour = 0, // رباعي فردي
    DominoTeamModePairs2v2 = 1, // شراكة ٢ ضد ٢
    DominoTeamModeDuel1v1  = 2  // ١ ضد ١
};

typedef NS_ENUM(NSInteger, DominoGameRule) {
    DominoGameRuleClassic  = 0, // العادية
    DominoGameRuleAllFives = 1  // الأمريكاني (أزنيف)
};

@interface DominoEngine : NSObject

@property (nonatomic, assign) DominoTeamMode teamMode;
@property (nonatomic, assign) DominoGameRule gameRule;

+ (instancetype)sharedEngine;

/// Resets stateful session history (S.ev, observed plays, opponent voids) for a fresh round.
- (void)resetSession;

/// Short Arabic label describing the current mode (e.g. "٢×٢ • عادية").
- (NSString *)currentModeLabel;

/// Synchronously evaluates the best moves for a JSON state string on the engine's serial queue.
- (NSString *)computeBestMoveWithStateJSON:(NSString *)stateJSON;

/// Asynchronously evaluates top 2-3 moves, win rates, why(), and warn() on a background queue.
- (void)computeBestMoveWithStateDictionary:(NSDictionary *)stateDict
                                completion:(void (^)(NSDictionary * _Nullable result, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
