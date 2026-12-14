//
//  GameOffsets.h
//  Pointer-chain offsets recovered from Axiom 1.1.0 (Standoff 2, Unity/IL2CPP).
//  Sources: FUN_1000dc288, FUN_1000dc45c, FUN_1000bbd4c.
//
//  Resolved chain (every step is a 64-bit read in the target task):
//
//     UnityFramework base
//       + 0xA0CDEE0          -> root
//       + 0x58               -> world
//       + 0xB8               -> list object
//       [deref]              -> list head
//       + 0x70  (or 0x68)    -> local player object   (FUN_1000dc45c)
//       + 0xE8               -> player component      (FUN_1000bbd4c)
//       + 0x20               -> component child
//       + 0x10               -> data / transform
//

#ifndef AXIOM_GAME_OFFSETS_H
#define AXIOM_GAME_OFFSETS_H

#include <stdint.h>

// Names decrypted from Axiom's data section.
#define AX_GAME_PROCESS_NAME "Standoff2"
#define AX_GAME_MODULE_NAME  "UnityFramework"

static const uint64_t kAXOffUnityRoot        = 0xA0CDEE0;
static const uint64_t kAXOffRootToWorld      = 0x58;
static const uint64_t kAXOffWorldToList      = 0xB8;
static const uint64_t kAXOffListToLocal      = 0x70;
static const uint64_t kAXOffListToLocalAlt   = 0x68;
static const uint64_t kAXOffLocalToObject    = 0xE8;
static const uint64_t kAXOffObjectToComponent = 0x20;
static const uint64_t kAXOffComponentData    = 0x10;

// Team id byte inside a player object (compared to filter enemies).
static const uint64_t kAXOffTeamId          = 0x79;
// Position: read64(object + 0x10) + 0x44 -> Vector3 (3 floats).
static const uint64_t kAXOffPositionPtr     = 0x10;
static const uint64_t kAXOffPosition        = 0x44;
// View / projection matrices on the component (two 4x4 float matrices).
static const uint64_t kAXOffMatrices        = 0x70;
static const uint64_t kAXOffMatrixProj      = 0xB0;
// From the list head to the array object holding players.
static const uint64_t kAXOffHeadToArray     = 0x28;
// Array header layout (0x50 bytes) and entry stride.
static const uint64_t kAXOffArrayData       = 0x18;
static const uint64_t kAXOffArrayCount      = 0x20;
static const uint64_t kAXOffArrayEntries    = 0x20;
static const uint64_t kAXOffEntryStride     = 0x18;
static const uint64_t kAXOffEntryObject     = 0x10;
//   p >= 0x1001 && p < 0x80000000000
static inline int AXIsValidPointer(uint64_t p) {
    return p >= 0x1001 && p < 0x80000000000ULL;
}

#endif
