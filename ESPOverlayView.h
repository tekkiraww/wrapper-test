//
//  ESPOverlayView.h
//  Our own ESP renderer: draws player boxes, names, distance and health.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface AXPlayerDrawInfo : NSObject
@property (nonatomic) CGRect box;       // screen-space rect of the player
@property (nonatomic, copy) NSString *name;
@property (nonatomic) float distance;   // meters
@property (nonatomic) float health;     // 0..1
@property (nonatomic) BOOL visible;
@end

@interface AXESPOverlayView : UIView

@property (nonatomic, strong) UIColor *boxColor;
@property (nonatomic, strong) UIColor *nameColor;
@property (nonatomic, strong) UIColor *healthColor;

/// Replaces the player list and redraws. Thread-safe (hops to main).
- (void)updatePlayers:(NSArray<AXPlayerDrawInfo *> *)players;

@end

NS_ASSUME_NONNULL_END
