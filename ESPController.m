//
//  ESPController.m
//  Own implementation. All offsets come from Axiom's disassembly (GameOffsets.h).
//

#import "ESPController.h"

#include <math.h>

#import <QuartzCore/QuartzCore.h>

@interface AXESPController ()
@property (nonatomic, strong) AXESPOverlayView *overlay;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, assign) AXTarget target;
@property (nonatomic, assign) uint64_t unityBase;
@property (nonatomic, readwrite) BOOL running;
@property (nonatomic, readwrite) NSUInteger enemyCount;
@property (nonatomic, readwrite) NSString *status;
@property (nonatomic, strong) NSMutableArray<AXPlayerDrawInfo *> *drawInfos;
@end

@implementation AXESPController

- (instancetype)init {
    self = [super init];
    if (self) {
        _status = @"idle";
        _drawInfos = [NSMutableArray array];
    }
    return self;
}

- (BOOL)start {
    if (self.running) {
        return YES;
    }
    int pid = AXFindProcessPID(@AX_GAME_PROCESS_NAME);
    if (pid <= 0) {
        self.status = @"Standoff2 is not running";
        return NO;
    }
    AXTarget t = {0};
    int rc = AXAttach(pid, &t);
    if (rc != 0) {
        self.status = [NSString stringWithFormat:@"attach failed (%d)", rc];
        return NO;
    }
    uint64_t unity = AXModuleBase(&t, AX_GAME_MODULE_NAME);
    if (!unity) {
        AXDetach(&t);
        self.status = @"UnityFramework not found";
        return NO;
    }
    self.target = t;
    self.unityBase = unity;

    UIWindow *window = UIApplication.sharedApplication.keyWindow;
    if (!window) {
        window = UIApplication.sharedApplication.windows.firstObject;
    }
    self.overlay = [[AXESPOverlayView alloc] initWithFrame:window.bounds];
    self.overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [window addSubview:self.overlay];

    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    self.running = YES;
    self.status = @"running";
    return YES;
}

- (void)stop {
    [self.link invalidate];
    self.link = nil;
    [self.overlay removeFromSuperview];
    self.overlay = nil;
    if (self.target.task != MACH_PORT_NULL) {
        AXDetach(&self.target);
    }
    self.running = NO;
    self.status = @"stopped";
}

- (void)tick {
    AXGameChain chain = {0};
    if (AXResolveGameChain(&self.target, self.unityBase, &chain) != 0) {
        return;
    }
    float view[16] = {0};
    float proj[16] = {0};
    if (AXReadMatrices(&self.target, chain.component, view, proj) != 0) {
        return;
    }
    float mvp[16];
    AXMatrixMultiply(proj, view, mvp);

    float localPos[3] = {0};
    BOOL haveLocal = (AXReadPosition(&self.target, chain.localPlayer, localPos) == 0);

    uint64_t enemies[128] = {0};
    int count = 0;
    uint8_t localTeam = 0;
    if (AXCollectEnemies(&self.target, self.unityBase, enemies, 128, &count, &localTeam) != 0) {
        return;
    }
    self.enemyCount = (NSUInteger)count;

    CGFloat w = self.overlay.bounds.size.width;
    CGFloat h = self.overlay.bounds.size.height;
    [self.drawInfos removeAllObjects];
    for (int i = 0; i < count; i++) {
        float pos[3] = {0};
        if (AXReadPosition(&self.target, enemies[i], pos) != 0) {
            continue;
        }
        float screen[2] = {0};
        if (!AXWorldToScreen(mvp, pos, (float)w, (float)h, screen)) {
            continue;
        }
        float dist = 0;
        if (haveLocal) {
            float dx = pos[0] - localPos[0];
            float dy = pos[1] - localPos[1];
            float dz = pos[2] - localPos[2];
            dist = sqrtf(dx * dx + dy * dy + dz * dz);
        }
        CGFloat boxH = h / MAX(dist, 1.0f) * 40.0;
        CGRect box = CGRectMake(screen[0] - boxH * 0.25, screen[1] - boxH, boxH * 0.5, boxH);
        AXPlayerDrawInfo *info = [[AXPlayerDrawInfo alloc] init];
        info.box = box;
        info.name = [NSString stringWithFormat:@"player %d", i];
        info.distance = dist;
        info.health = 1.0f;
        info.visible = YES;
        [self.drawInfos addObject:info];
    }
    [self.overlay updatePlayers:self.drawInfos];
}

@end
