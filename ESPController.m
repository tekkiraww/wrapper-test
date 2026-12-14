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
- (void)updateRootSlot;
@end

@implementation AXESPController {
    AXTarget _target;
    AXRootCandidate _cands[8];
    int _candCount;
    BOOL _diagDone;
    NSString *_diagExtra;
    NSString *_basesNote;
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
    // versions). We keep every plausible slot and re-pick the best one live,
    // because scores change as a match loads.
    _candCount = AXFindRootSlots(&t, unity, _cands, 8);
    AXSetUnityRootOffset(_candCount > 0 ? _cands[0].offset : 0);

    // Cross-check: read Axiom's fixed offset from every UnityFramework image
    // in the process. If one of them walks the chain, it wins over the scan.
    uint64_t bases[4] = {0};
    int nb = AXListModuleBases(&t, "UnityFramework", bases, 4);
    NSMutableString *bn = [NSMutableString string];
    for (int i = 0; i < nb; i++) {
        uint64_t raw = AXReadU64(&t, bases[i] + kAXOffUnityRoot);
        int sc = AXScoreRoot(&t, raw);
        [bn appendFormat:@"u%d %#llx raw %#llx s%d\n", i, bases[i], raw, sc];
        if (sc >= 6) {
            _candCount = 0;   // fixed offset works: prefer it over the scan
            AXSetUnityRootOffset(kAXOffUnityRoot);
            [bn appendString:@"using Axiom offset\n"];
            break;
        }
    }
    _basesNote = bn;
    [self updateRootSlot];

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

- (void)updateRootSlot {
    if (_candCount <= 0) {
        AXSetUnityRootOffset(0);
        self.rootNote = @"no root candidates";
        return;
    }
    int bestScore = -1;
    int bestIdx = 0;
    for (int i = 0; i < _candCount; i++) {
        uint64_t root = AXReadU64(&_target, self.unityBase + _cands[i].offset);
        int s = AXScoreRoot(&_target, root);
        _cands[i].score = s;
        if (s > bestScore) {
            bestScore = s;
            bestIdx = i;
        }
    }
    AXSetUnityRootOffset(_cands[bestIdx].offset);
    uint64_t bestRoot = AXReadU64(&_target, self.unityBase + _cands[bestIdx].offset);
    NSMutableString *note = [NSMutableString stringWithFormat:@"root %#llx=%#llx s%d |",
                             _cands[bestIdx].offset, bestRoot, bestScore];
    for (int i = 0; i < _candCount && i < 4; i++) {
        [note appendFormat:@" %#llx:%d", _cands[i].offset, _cands[i].score];
    }
    self.rootNote = note;
}

- (void)tick {
    NSMutableString *log = [NSMutableString string];
    [log appendFormat:@"pid %d task %#x\n", _target.pid, _target.task];
    [self updateRootSlot];
    if (_basesNote) {
        [log appendString:_basesNote];
    }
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
    [log appendFormat:@"chain ok head %#llx\nlocal %#llx\n", chain.head, chain.localPlayer];

    // ---- diagnostics: field dump of head and local ----------------------
    // Marks a pointer whose target looks like a player array (count @+0x20)
    // or a player object (team byte @+0x79), so the real offsets are visible.
    NSMutableString *hd = [NSMutableString stringWithString:@"h:"];
    int hshown = 0;
    for (int off = 0; off <= 0xF8 && hshown < 12; off += 8) {
        uint64_t v = AXReadU64(&_target, chain.head + off);
        if (!AXIsValidPointer(v)) {
            continue;
        }
        int32_t c20 = (int32_t)AXReadU32(&_target, v + 0x20);
        uint64_t d18 = AXReadU64(&_target, v + 0x18);
        uint8_t tm = AXReadU8(&_target, v + 0x79);
        [hd appendFormat:@" %x=%llx", off, v];
        if (c20 > 0 && c20 < 200 && AXIsValidPointer(d18)) {
            [hd appendFormat:@"(A c%d)", c20];
        } else if (tm < 16) {
            [hd appendFormat:@"(P t%d)", tm];
        }
        hshown++;
    }
    [log appendFormat:@"%@\n", hd];

    NSMutableString *ld = [NSMutableString stringWithString:@"l:"];
    int lshown = 0;
    for (int off = 0; off <= 0xF8 && lshown < 10; off += 8) {
        uint64_t v = AXReadU64(&_target, chain.localPlayer + off);
        if (!AXIsValidPointer(v)) {
            continue;
        }
        uint8_t tm = AXReadU8(&_target, v + 0x79);
        [ld appendFormat:@" %x=%llx", off, v];
        if (tm < 16) {
            [ld appendFormat:@"(P t%d)", tm];
        }
        lshown++;
    }
    [log appendFormat:@"%@\n", ld];

    // ---- diagnostics: local -> 0xE8 -> 0x20 -> 0x10 (camera data) -------
    uint64_t e8 = AXReadU64(&_target, chain.localPlayer + kAXOffLocalToObject);
    uint64_t e8_20 = AXIsValidPointer(e8) ? AXReadU64(&_target, e8 + kAXOffObjectToComponent) : 0;
    uint64_t dat = AXIsValidPointer(e8_20) ? AXReadU64(&_target, e8_20 + kAXOffComponentData) : 0;
    uint64_t l68 = AXReadU64(&_target, chain.head + kAXOffListToLocalAlt);
    uint64_t l70 = AXReadU64(&_target, chain.head + kAXOffListToLocal);
    [log appendFormat:@"E8 %#llx 20 %#llx 10 %#llx\nl68 %#llx l70 %#llx\n", e8, e8_20, dat, l68, l70];

    // ---- diagnostics: matrices at data+0x70 / +0xB0 ---------------------
    float view[16] = {0};
    float proj[16] = {0};
    int mrc = -1;
    if (AXIsValidPointer(dat)) {
        float both[32] = {0};
        if (AXReadOK(&_target, dat + kAXOffMatrices, both, sizeof(both))) {
            memcpy(view, both, 64);
            memcpy(proj, both + 16, 64);
            mrc = 0;
        }
    } else {
        mrc = AXReadMatrices(&_target, chain.component, view, proj);
    }
    [log appendFormat:@"mrc %d\nv %.2f %.2f %.2f %.2f\np %.2f %.2f %.2f %.2f\n", mrc,
                     view[0], view[1], view[2], view[3], proj[0], proj[1], proj[2], proj[3]];

    // ---- diagnostics: project the first array found on head -------------
    CGFloat w = self.overlay.bounds.size.width;
    CGFloat h = self.overlay.bounds.size.height;
    float mvpPV[16];
    float mvpVP[16];
    AXMatrixMultiply(proj, view, mvpPV);   // proj * view
    AXMatrixMultiply(view, proj, mvpVP);   // view * proj
    uint64_t bestArr = 0;
    int32_t bestCnt = 0;
    for (int off = 0; off <= 0xF8; off += 8) {
        uint64_t v = AXReadU64(&_target, chain.head + off);
        if (!AXIsValidPointer(v)) {
            continue;
        }
        int32_t c20 = (int32_t)AXReadU32(&_target, v + 0x20);
        uint64_t d18 = AXReadU64(&_target, v + 0x18);
        if (c20 > bestCnt && c20 < 200 && AXIsValidPointer(d18)) {
            bestCnt = c20;
            bestArr = v;
        }
    }
    if (bestArr) {
        uint64_t entries = AXReadU64(&_target, bestArr + kAXOffArrayData);
        [log appendFormat:@"arr %#llx cnt %d ent %#llx\n", bestArr, bestCnt, entries];
        for (int i = 0; i < bestCnt && i < 3; i++) {
            uint64_t entry = entries + kAXOffArrayEntries + (uint64_t)i * kAXOffEntryStride;
            uint64_t obj = AXReadU64(&_target, entry + kAXOffEntryObject);
            if (!AXIsValidPointer(obj)) {
                continue;
            }
            uint8_t tm = AXReadU8(&_target, obj + kAXOffTeamId);
            float pos[3] = {0};
            int prc = AXReadPosition(&_target, obj, pos);
            float sp[2] = {0};
            int okPV = AXWorldToScreen(mvpPV, pos, (float)w, (float)h, sp) &&
                       sp[0] > -50 && sp[0] < w + 50 && sp[1] > -50 && sp[1] < h + 50;
            float sp2[2] = {0};
            int okVP = AXWorldToScreen(mvpVP, pos, (float)w, (float)h, sp2) &&
                       sp2[0] > -50 && sp2[0] < w + 50 && sp2[1] > -50 && sp2[1] < h + 50;
            [log appendFormat:@"%d %#llx t%d p%d %.1f,%.1f,%.1f\nPV%d %.0f,%.0f VP%d %.0f,%.0f\n",
                             i, obj, tm, prc, pos[0], pos[1], pos[2], okPV, sp[0], sp[1], okVP, sp2[0], sp2[1]];
        }
    }
    self.status = log;
}

@end
