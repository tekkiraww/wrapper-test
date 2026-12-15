#pragma once
#import <UIKit/UIKit.h>
#import "esp.h"

// ImGui ClickGUI drawn into a Metal layer. Subclasses the cheat's MenuView so
// ESP_View keeps its existing show/hide, centre and hit-test plumbing.
@interface AXImGuiMenuView : MenuView
@end
