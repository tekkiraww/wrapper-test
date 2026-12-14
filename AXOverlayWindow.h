//
//  AXOverlayWindow.h
//  System-level overlay window (mirrors Axiom's HUDMainWindow private overrides).
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface AXOverlayWindow : UIWindow

/// One shared overlay window for the menu and the ESP layer.
+ (instancetype)shared;

@end

NS_ASSUME_NONNULL_END
