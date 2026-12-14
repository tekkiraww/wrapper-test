//
//  CheatCore.h
//  Our own cheat core for iOS (TrollStore / platform-application).
//
//  Architecture recovered from Axiom:
//    - process lookup: proc_listallpids + proc_name substring match (cached)
//    - memory access:   mach_vm_read_overwrite / mach_vm_write on the target task port
//  The task port is obtained with task_for_pid (requires the platform-application
//  entitlement, which TrollStore grants).
//

#import <Foundation/Foundation.h>
#import <mach/mach.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    mach_port_t task;       // task port of the target
    pid_t pid;
    uint64_t mainBase;      // __TEXT base of the target's main image
} AXTarget;

/// Find a process PID by substring of its name (e.g. @"Standoff2"). -1 if absent.
int AXFindProcessPID(NSString *name);

/// Attach to a PID: obtain its task port and main image base. Returns 0 on success.
int AXAttach(pid_t pid, AXTarget *out);

/// Detach (release the task port).
void AXDetach(AXTarget *target);

/// Read/write raw memory in the target. Return 0 on success.
int AXReadMemory(AXTarget *target, uint64_t address, void *buffer, size_t size);
int AXWriteMemory(AXTarget *target, uint64_t address, const void *buffer, size_t size);

/// Find a loaded module base by substring of its path (e.g. "UnityFramework").
uint64_t AXModuleBase(AXTarget *target, const char *moduleName);

/// Typed helpers (read a value from the target).
uint64_t AXReadU64(AXTarget *target, uint64_t address);
uint32_t AXReadU32(AXTarget *target, uint64_t address);
uint8_t AXReadU8(AXTarget *target, uint64_t address);
float AXReadF32(AXTarget *target, uint64_t address);
BOOL AXReadOK(AXTarget *target, uint64_t address, void *buffer, size_t size);

NS_ASSUME_NONNULL_END
