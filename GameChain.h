//
//  GameChain.h
//  Resolves the Unity pointer chain recovered from Axiom.
//

#import <Foundation/Foundation.h>
#import "CheatCore.h"
#import "GameOffsets.h"

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    uint64_t unityBase;
    uint64_t root;
    uint64_t world;
    uint64_t list;
    uint64_t head;
    uint64_t localPlayer;
    uint64_t playerObject;
    uint64_t component;
    uint64_t data;
} AXGameChain;

/// Walk the chain from the UnityFramework base address.
/// Returns 0 on success, negative index of the failed step otherwise.
int AXResolveGameChain(AXTarget *target, uint64_t unityBase, AXGameChain *out);

/// Re-resolve only the local player (cheap, called per frame).
uint64_t AXResolveLocalPlayer(AXTarget *target, uint64_t head);

/// Collect enemy player objects (team filter against the local player).
/// Fills outArray up to maxCount, sets outCount and the local team id.
/// Returns 0 on success.
int AXCollectEnemies(AXTarget *target, uint64_t unityBase,
                     uint64_t *outArray, int maxCount,
                     int *outCount, uint8_t *outLocalTeam);

/// Read a world position from a player object: read64(obj+0x10)+0x44 -> xyz.
int AXReadPosition(AXTarget *target, uint64_t object, float out[3]);

/// Read the view and projection matrices from a component object.
int AXReadMatrices(AXTarget *target, uint64_t component, float view[16], float proj[16]);

/// One-shot diagnostic: scan UnityFramework __DATA for a slot whose value walks
/// the whole recovered chain (root->world->list->head). Returns candidate count,
/// fills outOffsets with (slot - unityBase) values.
int AXScanRootCandidates(AXTarget *target, uint64_t unityBase,
                         uint64_t *outOffsets, int maxCount);

/// Active root-slot offset (from the UnityFramework base). 0 restores default.
void AXSetUnityRootOffset(uint64_t offset);
uint64_t AXUnityRootOffset(void);

typedef struct {
    uint64_t offset;   // slot offset from the UnityFramework base
    int score;         // live plausibility score (see AXScoreRoot)
} AXRootCandidate;

/// Scan UnityFramework writable data for slots whose value walks the recovered
/// chain. Fills out[0..n) sorted by score (desc), returns n.
int AXFindRootSlots(AXTarget *target, uint64_t unityBase,
                    AXRootCandidate *out, int maxCount);

/// Grade how much of the full chain resolves from a candidate root value.
/// Higher is better: world/list/head (+3), local player (+1), team byte (+2),
/// position (+1), object/component (+2), plausible matrices (+3), player
/// array (+2). Max 14.
int AXScoreRoot(AXTarget *target, uint64_t root);

/// All distinct image bases whose region path contains `name` (dedup by path).
/// Fills out[0..n), returns n.
int AXListModuleBases(AXTarget *target, const char *name, uint64_t *out, int maxCount);

/// Best-effort CFBundleShortVersionString of the target app, read from its
/// on-disk Info.plist (our process can read other bundles' files).
NSString * _Nullable AXGameVersionString(pid_t pid);

NS_ASSUME_NONNULL_END
