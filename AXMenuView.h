//
//  AXMenuView.h
//  Small ImGui-style floating panel: ESP on/off switch + status.
//

#import <UIKit/UIKit.h>

@class AXESPController;

NS_ASSUME_NONNULL_BEGIN

@interface AXMenuView : UIView

@property (nonatomic, strong, readonly) AXESPController *controller;

- (void)presentInWindow:(UIWindow *)window;
- (void)dismiss;

@end

NS_ASSUME_NONNULL_END
