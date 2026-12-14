//
//  ESPController.m
//  Own implementation. All offsets come from Axiom's disassembly (GameOffsets.h).
//

#import "ESPController.h"
#import "AXOverlayWindow.h"
#import "GameChain.h"

#include <math.h>

@interface AXESPController ()
@property (nonatomic, strong) AXESPOverlayView *overlay;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, assign) uint64_t unityBase;
@property (nonatomic, readwrite) BOOL running;
@property (nonatomic, readwrite) NSUInteger enemyCount;
@property (nonatomic, readwrite) NSString *status;
@property (nonatomic, readwrite) NSString *rootNote;
@property (nonatomic, strong) NSMutableArray<AXPlayerDrawInfo *> *drawInfos;
@end

@implementation AXESPController {
    AXTarget _target;
    BOOL _diagDone;
    NSString *_diagExtra;
}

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
        self.status = @"Standoff2 is not running\n(proc_listallpids found no match)";
        return NO;
    }
    AXTarget t = {0};
    int rc = AXAttach(pid, &t);
    if (rc != 0) {
        self.status = [NSString stringWithFormat:@"attach failed rc=%d\n(task_for_pid)", rc];
        return NO;
    }
    uint64_t unity = AXModuleBase(&t, AX_GAME_MODULE_NAME);
    if (!unity) {
        AXDetach(&t);
        self.status = @"UnityFramework not found\nin the process image list";
        return NO;
    }
    _target = t;
    self.unityBase = unity;

    // Locate the root global for the installed game version (it moves between
    // versions), validating candidates against the rest of the chain.
    int score = 0;
    uint64_t slot = AXFindRootSlot(&t, unity, &score);
    if (slot) {
        AXSetUnityRootOffset(slot);
        self.rootNote = [NSString stringWithFormat:@"root slot %#llx score %d", slot, score];
    } else {
        AXSetUnityRootOffset(0);
        self.rootNote = [NSString stringWithFormat:@"root scan empty (best %d), using %#llx",
                         score, (unsigned long long)kAXOffUnityRoot];
    }

    UIWindow *window = [AXOverlayWindow shared];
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
    if (_target.task != MACH_PORT_NULL) {
        AXDetach(&_target);
    }
    self.running = NO;
    self.status = @"stopped";
}

- (void)tick {
    NSMutableString *log = [NSMutableString string];
    [log appendFormat:@"pid %d task %#x\n", _target.pid, _target.task];
    if (self.rootNote) {
        [log appendFormat:@"%@\n", self.rootNote];
    }

    AXGameChain chain = {0};
    int rc = AXResolveGameChain(&_target, self.unityBase, &chain);
    if (rc != 0) {
        static const char *stepNames[] = {"unity", "root", "world", "list", "head", "local", "object", "component"};
        int idx = -rc - 1;
        const char *step = (idx >= 0 && idx < 8) ? stepNames[idx] : "?";
        [log appendFormat:@"chain stopped at %s (rc %d)\nunity %#llx\n", step, rc, self.unityBase];
        // raw diagnostics
        uint32_t magic = AXReadU32(&_target, self.unityBase);
        uint64_t raw = 0;
        int rrc = AXReadMemory(&_target, self.unityBase + AXUnityRootOffset(), &raw, 8);
        uint64_t rawMain = 0;
        int rrcMain = AXReadMemory(&_target, _target.mainBase + AXUnityRootOffset(), &rawMain, 8);
        [log appendFormat:@"magic %#x (want feedfacf)\nroot raw %#llx rrc %d\nmain %#llx raw %#llx rrc %d",
                         magic, raw, rrc, _target.mainBase, rawMain, rrcMain];
        if (!_diagDone) {
            _diagDone = YES;
            NSString *ver = AXGameVersionString(_target.pid);
            _diagExtra = [NSString stringWithFormat:@"\ngame ver %@", ver ?: @"?"];
        }
        if (_diagExtra) {
            [log appendString:_diagExtra];
        }
        self.status = log;
        return;
    }
    [log appendFormat:@"chain ok\nhead %#llx local %#llx\n", chain.head, chain.localPlayer];

    float view[16] = {0};
    float proj[16] = {0};
    int mrc = AXReadMatrices(&_target, chain.component, view, proj);
    if (mrc != 0) {
        [log appendFormat:@"matrices failed rc=%d", mrc];
        self.status = log;
        return;
    }
    float mvp[16];
    AXMatrixMultiply(proj, view, mvp);

    float localPos[3] = {0};
    BOOL haveLocal = (AXReadPosition(&_target, chain.localPlayer, localPos) == 0);

    uint64_t enemies[128] = {0};
    int count = 0;
    uint8_t localTeam = 0;
    int erc = AXCollectEnemies(&_target, self.unityBase, enemies, 128, &count, &localTeam);
    if (erc != 0) {
        [log appendFormat:@"enemies failed rc=%d", erc];
        self.status = log;
        return;
    }
    self.enemyCount = (NSUInteger)count;
    [log appendFormat:@"team %d enemies %d\n", localTeam, count];

    CGFloat w = self.overlay.bounds.size.width;
    CGFloat h = self.overlay.bounds.size.height;
    [self.drawInfos removeAllObjects];
    int projected = 0;
    for (int i = 0; i < count; i++) {
        float pos[3] = {0};
        if (AXReadPosition(&_target, enemies[i], pos) != 0) {
            continue;
        }
        float screen[2] = {0};
        if (!AXWorldToScreen(mvp, pos, (float)w, (float)h, screen)) {
            continue;
        }
        projected++;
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
    [log appendFormat:@"projected %d", projected];
    self.status = log;
    [self.overlay updatePlayers:self.drawInfos];
}

@end
