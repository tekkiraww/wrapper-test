//
//  GameChain.m
//  Our own implementation of the chain; offsets taken from Axiom's disassembly.
//

#import "GameChain.h"

#include <string.h>

int AXResolveGameChain(AXTarget *target, uint64_t unityBase, AXGameChain *out) {
    if (!target || !out) {
        return -1;
    }
    memset(out, 0, sizeof(*out));
    out->unityBase = unityBase;
    if (!AXIsValidPointer(unityBase)) {
        return -1;
    }
    uint64_t root = AXReadU64(target, unityBase + kAXOffUnityRoot);
    if (!AXIsValidPointer(root)) {
        return -2;
    }
    out->root = root;

    uint64_t world = AXReadU64(target, root + kAXOffRootToWorld);
    if (!AXIsValidPointer(world)) {
        return -3;
    }
    out->world = world;

    uint64_t list = AXReadU64(target, world + kAXOffWorldToList);
    if (!AXIsValidPointer(list)) {
        return -4;
    }
    out->list = list;

    uint64_t head = AXReadU64(target, list);
    if (!AXIsValidPointer(head)) {
        return -5;
    }
    out->head = head;

    uint64_t local = AXResolveLocalPlayer(target, head);
    if (!local) {
        return -6;
    }
    out->localPlayer = local;

    uint64_t obj = AXReadU64(target, local + kAXOffLocalToObject);
    if (!AXIsValidPointer(obj)) {
        return -7;
    }
    out->playerObject = obj;

    uint64_t comp = AXReadU64(target, obj + kAXOffObjectToComponent);
    if (!AXIsValidPointer(comp)) {
        return -8;
    }
    out->component = comp;

    out->data = AXReadU64(target, comp + kAXOffComponentData);
    return 0;
}

uint64_t AXResolveLocalPlayer(AXTarget *target, uint64_t head) {
    if (!AXIsValidPointer(head)) {
        return 0;
    }
    uint64_t p = AXReadU64(target, head + kAXOffListToLocal);
    if (!AXIsValidPointer(p)) {
        p = AXReadU64(target, head + kAXOffListToLocalAlt);
    }
    return AXIsValidPointer(p) ? p : 0;
}

int AXCollectEnemies(AXTarget *target, uint64_t unityBase,
                     uint64_t *outArray, int maxCount,
                     int *outCount, uint8_t *outLocalTeam) {
    // Recovered from collectSkeletonCacheForScreenSize:... (Axiom 1.1.0).
    if (outCount) {
        *outCount = 0;
    }
    AXGameChain chain = {0};
    int rc = AXResolveGameChain(target, unityBase, &chain);
    if (rc != 0) {
        return rc;
    }
    uint64_t local = chain.localPlayer;
    uint8_t localTeam = AXReadU8(target, local + kAXOffTeamId);
    if (outLocalTeam) {
        *outLocalTeam = localTeam;
    }

    uint64_t arrayObject = AXReadU64(target, chain.head + kAXOffHeadToArray);
    if (!AXIsValidPointer(arrayObject)) {
        return -10;
    }
    uint8_t header[0x50] = {0};
    if (!AXReadOK(target, arrayObject, header, sizeof(header))) {
        return -11;
    }
    uint64_t entries = 0;
    int32_t count = 0;
    memcpy(&entries, header + kAXOffArrayData, 8);
    memcpy(&count, header + kAXOffArrayCount, 4);
    if (count <= 0 || !AXIsValidPointer(entries)) {
        return -12;
    }

    int n = 0;
    for (int i = 0; i < count && n < maxCount; i++) {
        uint64_t entry = entries + kAXOffArrayEntries + (uint64_t)i * kAXOffEntryStride;
        uint64_t obj = AXReadU64(target, entry + kAXOffEntryObject);
        if (!AXIsValidPointer(obj) || obj == local) {
            continue;
        }
        uint8_t team = AXReadU8(target, obj + kAXOffTeamId);
        if (team == localTeam) {
            continue;
        }
        outArray[n++] = obj;
    }
    if (outCount) {
        *outCount = n;
    }
    return 0;
}

int AXReadPosition(AXTarget *target, uint64_t object, float out[3]) {
    // Recovered from FUN_1000bcfec.
    if (!out) {
        return -1;
    }
    uint64_t p = AXReadU64(target, object + kAXOffPositionPtr);
    if (!AXIsValidPointer(p)) {
        return -2;
    }
    float v[3] = {0};
    if (!AXReadOK(target, p + kAXOffPosition, v, sizeof(v))) {
        return -3;
    }
    if (v[0] == 0.0f && v[1] == 0.0f && v[2] == 0.0f) {
        return -4;
    }
    out[0] = v[0];
    out[1] = v[1];
    out[2] = v[2];
    return 0;
}

int AXReadMatrices(AXTarget *target, uint64_t component, float view[16], float proj[16]) {
    // Recovered from FUN_10016f6c0: one 0x80-byte read at +0x70 covers both
    // matrices (view at +0x70, projection at +0xB0), with per-matrix fallback.
    float both[32] = {0};
    if (AXReadOK(target, component + kAXOffMatrices, both, sizeof(both))) {
        memcpy(view, both, 64);
        memcpy(proj, both + 16, 64);
        return 0;
    }
    if (!AXReadOK(target, component + kAXOffMatrixProj, proj, 64)) {
        return -2;
    }
    if (!AXReadOK(target, component + kAXOffMatrices, view, 64)) {
        return -3;
    }
    return 0;
}

#pragma mark - Diagnostics

extern kern_return_t mach_vm_region(vm_map_t target_task, mach_vm_address_t *address,
                                   mach_vm_size_t *size, vm_region_flavor_t flavor,
                                   vm_region_info_t info, mach_msg_type_number_t *infoCnt,
                                   mach_port_t *object_name);
int proc_regionfilename(int pid, uint64_t address, void *buffer, uint32_t buffersize);
#define AX_PATH_MAX (4 * 1024)

// Does this candidate root walk the whole chain? Mirrors FUN_1000dc288 checks.
static BOOL AXChainWalks(AXTarget *t, uint64_t root) {
    if (!AXIsValidPointer(root)) {
        return NO;
    }
    uint64_t world = AXReadU64(t, root + kAXOffRootToWorld);
    if (!AXIsValidPointer(world)) {
        return NO;
    }
    uint64_t list = AXReadU64(t, world + kAXOffWorldToList);
    if (!AXIsValidPointer(list)) {
        return NO;
    }
    uint64_t head = AXReadU64(t, list);
    return AXIsValidPointer(head);
}

int AXScanRootCandidates(AXTarget *target, uint64_t unityBase,
                         uint64_t *outOffsets, int maxCount) {
    if (!target || !outOffsets || maxCount <= 0) {
        return 0;
    }
    int found = 0;
    mach_vm_address_t addr = unityBase;
    uint64_t limit = unityBase + 0x14000000ULL;   // generous image span
    static uint8_t buf[0x4000];
    while (addr < limit && found < maxCount) {
        mach_vm_size_t size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t cnt = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t obj = MACH_PORT_NULL;
        kern_return_t kr = mach_vm_region(target->task, &addr, &size, VM_REGION_BASIC_INFO_64,
                                          (vm_region_info_t)&info, &cnt, &obj);
        if (kr != KERN_SUCCESS) {
            break;
        }
        if (obj != MACH_PORT_NULL) {
            mach_port_deallocate(mach_task_self(), obj);
        }
        char path[AX_PATH_MAX] = {0};
        BOOL isUnity = proc_regionfilename(target->pid, addr, path, sizeof(path)) > 0 &&
                       strstr(path, "UnityFramework") != NULL;
        BOOL writable = (info.protection & VM_PROT_WRITE) != 0;
        if (isUnity && writable && size <= 0x2000000ULL) {
            for (uint64_t off = 0; off < size && found < maxCount; off += sizeof(buf)) {
                size_t chunk = (size_t)MIN((uint64_t)sizeof(buf), size - off);
                if (!AXReadOK(target, addr + off, buf, chunk)) {
                    continue;
                }
                for (size_t i = 0; i + 8 <= chunk; i += 8) {
                    uint64_t v;
                    memcpy(&v, buf + i, 8);
                    if (AXChainWalks(target, v)) {
                        outOffsets[found++] = (addr + off + i) - unityBase;
                        if (found >= maxCount) {
                            break;
                        }
                    }
                }
            }
        }
        addr += size;
    }
    return found;
}

NSString *AXGameVersionString(pid_t pid) {
    int proc_pidpath(int pid, void *buffer, uint32_t buffersize);
    char exe[AX_PATH_MAX] = {0};
    if (proc_pidpath(pid, exe, sizeof(exe)) <= 0) {
        return nil;
    }
    NSString *exeStr = [NSString stringWithUTF8String:exe];
    NSString *bundle = [exeStr stringByDeletingLastPathComponent];
    NSString *plist = [bundle stringByAppendingPathComponent:@"Info.plist"];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:plist];
    NSString *v = d[@"CFBundleShortVersionString"];
    if (![v isKindOfClass:[NSString class]]) {
        v = d[@"CFBundleVersion"];
    }
    return [v isKindOfClass:[NSString class]] ? v : nil;
}
