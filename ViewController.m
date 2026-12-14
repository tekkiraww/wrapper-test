#import "ViewController.h"
#import <dlfcn.h>

@interface ViewController ()
@property (nonatomic, assign) void *handle;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIView *overlayHost;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Notes";
    self.view.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1.0];

    UIButton *load = [UIButton buttonWithType:UIButtonTypeSystem];
    [load setTitle:@"Load Axiom" forState:UIControlStateNormal];
    [load addTarget:self action:@selector(loadAxiom) forControlEvents:UIControlEventTouchUpInside];

    UIButton *overlay = [UIButton buttonWithType:UIButtonTypeSystem];
    [overlay setTitle:@"Show overlay" forState:UIControlStateNormal];
    [overlay addTarget:self action:@selector(showOverlay) forControlEvents:UIControlEventTouchUpInside];

    UIButton *menu = [UIButton buttonWithType:UIButtonTypeSystem];
    [menu setTitle:@"Show menu" forState:UIControlStateNormal];
    [menu addTarget:self action:@selector(showMenu) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[load, overlay, menu]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.statusLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.statusLabel];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.statusLabel.topAnchor constraintEqualToAnchor:stack.bottomAnchor constant:24],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
    ]];
}

- (void)setStatus:(NSString *)text {
    self.statusLabel.text = text;
    NSLog(@"[Wrapper] %@", text);
}

- (void)loadAxiom {
    if (self.handle) {
        [self setStatus:@"Already loaded."];
        return;
    }
    NSString *path = [[NSBundle mainBundle] pathForResource:@"libAxiom" ofType:@"dylib"];
    if (!path) {
        path = [[[NSBundle mainBundle] privateFrameworksPath] stringByAppendingPathComponent:@"libAxiom.dylib"];
    }
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        [self setStatus:@"libAxiom.dylib is not in the bundle."];
        return;
    }
    self.handle = dlopen(path.UTF8String, RTLD_NOW | RTLD_LOCAL);
    if (!self.handle) {
        [self setStatus:[NSString stringWithFormat:@"dlopen failed:\n%s", dlerror()]];
        return;
    }
    NSMutableString *found = [NSMutableString stringWithString:@"dlopen OK\n"];
    for (NSString *name in @[@"ESP_View", @"ESPMenuOverlayView", @"RootViewController",
                            @"HUDMainApplicationDelegate", @"MetalContext"]) {
        [found appendFormat:@"%@: %@\n", name, NSClassFromString(name) ? @"found" : @"missing"];
    }
    [self setStatus:found];
}

- (void)showOverlay {
    Class cls = NSClassFromString(@"ESP_View");
    if (!cls) {
        [self setStatus:@"ESP_View not loaded - tap Load Axiom first."];
        return;
    }
    UIView *v = [[cls alloc] initWithFrame:self.view.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
    self.overlayHost = v;
    [self setStatus:@"ESP_View instantiated."];
}

- (void)showMenu {
    Class cls = NSClassFromString(@"ESPMenuOverlayView");
    if (!cls) {
        [self setStatus:@"ESPMenuOverlayView not loaded - tap Load Axiom first."];
        return;
    }
    UIView *v = [[cls alloc] initWithFrame:self.view.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
    self.overlayHost = v;
    [self setStatus:@"ESPMenuOverlayView instantiated."];
}

@end
