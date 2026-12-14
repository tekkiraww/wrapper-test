//
//  ESPController.h
//  Our own ESP loop: attach to the game, resolve the chain every frame,
//  project enemies and feed the overlay renderer.
//

#import <UIKit/UIKit.h>
#import "CheatCore.h"
#import "GameChain.h"
#import "ESPMath.h"
#import "ESPOverlayView.h"

NS_ASSUME_NONNULL_BEGIN

@interface AXESPController : NSObject

@property (nonatomic, readonly, getter=isRunning) BOOL running;
@property (nonatomic, readonly) NSUInteger enemyCount;
@property (nonatomic, readonly) NSString *status;
@property (nonatomic, readonly) NSString *rootNote;

/// Attaches to Standoff2 and starts the per-frame loop. Returns NO on failure.
- (BOOL)start;

/// Stops the loop and detaches.
- (void)stop;

@end

NS_ASSUME_NONNULL_END
