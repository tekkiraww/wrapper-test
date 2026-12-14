//
//  AXOverlayWindow.m
//  Private UIWindow overrides recovered from Axiom's HUDMainWindow / HUDChamsWindow.
//

#import "AXOverlayWindow.h"

@implementation AXOverlayWindow

+ (instancetype)shared {
    static AXOverlayWindow *window;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        window = [[AXOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        window.windowLevel = 10000002.0;   // above system HUD levels
        window.backgroundColor = UIColor.clearColor;
        UIViewController *root = [[UIViewController alloc] init];
        root.view.backgroundColor = UIColor.clearColor;
        root.view.userInteractionEnabled = NO;   // let touches pass to the game
        window.rootViewController = root;
        window.hidden = NO;
    });
    return window;
}

// Overrides recovered from HUDMainWindow.
- (BOOL)_isSystemWindow {
    return YES;
}

- (BOOL)_isWindowServerHostingManaged {
    return NO;
}

- (BOOL)_usesWindowServerHitTesting {
    return NO;
}

- (BOOL)_ignoresHitTest {
    return NO;
}

- (BOOL)_isSecure {
    return NO;
}

- (BOOL)_shouldCreateContextAsSecure {
    return NO;
}

@end
