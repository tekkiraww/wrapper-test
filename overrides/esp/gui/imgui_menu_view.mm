#import "imgui_menu_view.h"

#include "clickgui.h"

#import "imgui.h"
#import "imgui_impl_metal.h"

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import "UIView+SecureView.h"

extern volatile bool esp_screenshot_safe;

static __weak AXImGuiMenuView *gMenuView = nil;

// Called from the ClickGUI (C++ land) when the Overlay toggle changes.
extern "C" void AXGUISetCaptureHidden(bool hidden) {
    AXImGuiMenuView *v = gMenuView;
    if (v && v.superview) {
        [v.superview hideViewFromCapture:hidden];
    }
}

// Called from the ClickGUI's close button.
extern "C" void AXGUIHideMenu(void) {
    AXImGuiMenuView *v = gMenuView;
    if (v) {
        v.hidden = YES;
    }
}

@interface AXImGuiMenuView () {
    Leon::State _state;
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    CADisplayLink *_link;
    CFTimeInterval _lastTime;
    BOOL _ready;
    BOOL _touchActive;
    UILabel *_debugLabel;
    id _tapObserver;
}
@end

@implementation AXImGuiMenuView

+ (Class)layerClass {
    return [CAMetalLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        // The UIKit menu built by MenuView is not used: this view renders the
        // ImGui ClickGUI instead.
        for (UIView *v in [self.subviews copy]) {
            [v removeFromSuperview];
        }
        for (UIGestureRecognizer *g in [self.gestureRecognizers copy]) {
            [self removeGestureRecognizer:g];
        }
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;
        gMenuView = self;

        _device = MTLCreateSystemDefaultDevice();
        if (!_device) {
            return self;
        }
        _queue = [_device newCommandQueue];
        CAMetalLayer *layer = (CAMetalLayer *)self.layer;
        layer.device = _device;
        layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
        layer.framebufferOnly = YES;
        layer.opaque = NO;

        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGuiIO &io = ImGui::GetIO();
        io.IniFilename = nullptr;
        io.DisplaySize = ImVec2(frame.size.width, frame.size.height);
        ImGui_ImplMetal_Init(_device);
        ImGui::StyleColorsDark();
        _ready = YES;

        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(onFrame:)];
        [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];

        // Debug aid: shows how many taps the HID gesture monitor recognised.
        _debugLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 8, 240, 22)];
        _debugLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
        _debugLabel.textColor = [UIColor colorWithRed:1 green:0.4 blue:0.4 alpha:1];
        _debugLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
        _debugLabel.hidden = YES;
        [self addSubview:_debugLabel];
        __weak AXImGuiMenuView *weakSelf = self;
        _tapObserver = [[NSNotificationCenter defaultCenter] addObserverForName:@"PWTapDebug"
                                                                        object:nil
                                                                         queue:NSOperationQueue.mainQueue
                                                                    usingBlock:^(NSNotification *n) {
            AXImGuiMenuView *s = weakSelf;
            if (!s) return;
            NSNumber *c = n.userInfo[@"count"];
            NSNumber *f = n.userInfo[@"fingers"];
            NSNumber *ok = n.userInfo[@"ok"];
            s->_debugLabel.text = [NSString stringWithFormat:@"tap %@ f%@ ok%@", c, f, ok];
            s->_debugLabel.hidden = NO;
            [NSObject cancelPreviousPerformRequestsWithTarget:s selector:@selector(hideDebug) object:nil];
            [s performSelector:@selector(hideDebug) withObject:nil afterDelay:1.5];
        }];
    }
    return self;
}

- (void)hideDebug {
    _debugLabel.hidden = YES;
}

- (void)dealloc {
    if (_tapObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:_tapObserver];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.superview) {
        CGRect b = self.superview.bounds;
        if (!CGRectEqualToRect(self.frame, b)) {
            self.frame = b;
        }
    }
    CGFloat scale = UIScreen.mainScreen.scale;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.contentsScale = scale;
    layer.drawableSize = CGSizeMake(self.bounds.size.width * scale,
                                   self.bounds.size.height * scale);
}

// The ClickGUI panel occupies the middle of the screen; touches outside it
// belong to the game.
- (CGRect)panelRect {
    CGSize size = self.bounds.size;
    const float w = 560, h = 328;
    float s = MIN(1.f, MIN((size.width - 12) / w, (size.height - 12) / h));
    if (s <= 0) {
        return CGRectZero;
    }
    CGFloat pw = w * s, ph = h * s;
    return CGRectMake((size.width - pw) / 2, (size.height - ph) / 2, pw, ph);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint([self panelRect], point);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return nil;
    }
    if (!CGRectContainsPoint([self panelRect], point)) {
        return nil;
    }
    return self;
}

#pragma mark - Touch -> ImGui

- (void)pushPoint:(CGPoint)point down:(BOOL)down {
    ImGuiIO &io = ImGui::GetIO();
    io.AddMousePosEvent(point.x, point.y);
    if (down != _touchActive) {
        _touchActive = down;
        io.AddMouseButtonEvent(0, down);
    }
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    UITouch *t = touches.anyObject;
    if (t) {
        [self pushPoint:[t locationInView:self] down:YES];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];
    UITouch *t = touches.anyObject;
    if (t) {
        ImGuiIO &io = ImGui::GetIO();
        CGPoint p = [t locationInView:self];
        io.AddMousePosEvent(p.x, p.y);
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    UITouch *t = touches.anyObject;
    [self pushPoint:t ? [t locationInView:self] : CGPointZero down:NO];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
    [self pushPoint:CGPointZero down:NO];
}

#pragma mark - Frame

- (void)onFrame:(CADisplayLink *)link {
    if (!_ready || self.hidden || self.alpha < 0.01 || !self.window) {
        _lastTime = 0;
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval dt = _lastTime > 0 ? now - _lastTime : 1.0 / 60.0;
    _lastTime = now;

    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) {
        return;
    }
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;

    ImGuiIO &io = ImGui::GetIO();
    io.DisplaySize = ImVec2(self.bounds.size.width, self.bounds.size.height);
    io.DeltaTime = (float)MAX(dt, 1.0 / 240.0);

    ImGui_ImplMetal_NewFrame(pass);
    ImGui::NewFrame();
    Leon::Draw(_state);
    ImGui::Render();

    id<MTLCommandBuffer> cb = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:pass];
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), cb, enc);
    [enc endEncoding];
    [cb presentDrawable:drawable];
    [cb commit];
}

@end
