//
//  AXMenuView.m
//  Own implementation: minimal dark panel with an ESP toggle.
//

#import "AXMenuView.h"
#import "AXOverlayWindow.h"
#import "ESPController.h"

@interface AXMenuView ()
@property (nonatomic, strong, readwrite) AXESPController *controller;
@property (nonatomic, strong) UISwitch *espSwitch;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) NSTimer *statusTimer;
@property (nonatomic, assign) CGPoint dragStart;
@end

@implementation AXMenuView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, 300, 220)];
    if (self) {
        self.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:0.92];
        self.layer.cornerRadius = 6;
        self.layer.borderWidth = 1;
        self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
        self.controller = [[AXESPController alloc] init];

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 6, 160, 22)];
        title.text = @"Menu";
        title.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightSemibold];
        title.textColor = UIColor.whiteColor;
        [self addSubview:title];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(300 - 38, 2, 34, 28);
        [close setTitle:@"x" forState:UIControlStateNormal];
        [close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:close];

        self.espSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(12, 38, 51, 31)];
        self.espSwitch.transform = CGAffineTransformMakeScale(0.8, 0.8);
        [self.espSwitch addTarget:self action:@selector(toggleESP) forControlEvents:UIControlEventValueChanged];
        [self addSubview:self.espSwitch];

        UILabel *espLabel = [[UILabel alloc] initWithFrame:CGRectMake(72, 42, 160, 22)];
        espLabel.text = @"ESP";
        espLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
        espLabel.textColor = [UIColor colorWithWhite:0.9 alpha:1.0];
        [self addSubview:espLabel];

        self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 76, 276, 136)];
        self.statusLabel.numberOfLines = 0;
        self.statusLabel.text = @"idle";
        self.statusLabel.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
        self.statusLabel.textColor = [UIColor colorWithRed:0.45 green:0.9 blue:0.55 alpha:1.0];
        [self addSubview:self.statusLabel];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)present {
    if (self.superview) {
        return;
    }
    UIWindow *window = UIApplication.sharedApplication.keyWindow;
    if (!window) {
        window = UIApplication.sharedApplication.windows.firstObject;
    }
    self.frame = CGRectMake((window.bounds.size.width - 300) / 2, 48, 300, 220);
    [window addSubview:self];
    __weak typeof(self) weakSelf = self;
    self.statusTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshStatus];
    }];
}

- (void)dismiss {
    [self.statusTimer invalidate];
    self.statusTimer = nil;
    [self.controller stop];
    [self removeFromSuperview];
}

- (void)toggleESP {
    if (self.espSwitch.isOn) {
        [self.controller start];
    } else {
        [self.controller stop];
    }
    [self refreshStatus];
}

- (void)refreshStatus {
    NSString *s = self.controller.status;
    if (self.controller.isRunning) {
        s = [NSString stringWithFormat:@"%@\nenemies: %lu", s, (unsigned long)self.controller.enemyCount];
    }
    self.statusLabel.text = s;
    CGFloat h = MAX(220.0, 84.0 + self.statusLabel.intrinsicContentSize.height);
    CGRect f = self.frame;
    if (fabs(f.size.height - h) > 1.0) {
        f.size.height = h;
        self.frame = f;
        CGRect sf = self.statusLabel.frame;
        sf.size.height = h - 84.0;
        self.statusLabel.frame = sf;
    }
    if (!self.controller.isRunning && self.espSwitch.isOn && ![self.controller.status isEqualToString:@"running"]) {
        self.espSwitch.on = NO;
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:self.superview];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    [pan setTranslation:CGPointZero inView:self.superview];
}

@end
