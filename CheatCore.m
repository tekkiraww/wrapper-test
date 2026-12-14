//
//  CheatCore.m
//  Own implementation of the attach/read/write primitives.
//

#import "CheatCore.h"

#include <string.h>
#include <mach/vm_region.h>

// mach_vm_* are not exposed by the iOS SDK header (<mach/mach_vm.h> errors
// out), but the functions exist in libsystem_kernel.
extern kern_return_t mach_vm_read_overwrite(vm_map_t target_task, mach_vm_address_t address,
                                           mach_vm_size_t size, mach_vm_address_t data,
                                           mach_vm_size_t *outsize);
extern kern_return_t mach_vm_write(vm_map_t target_task, mach_vm_address_t address,
                                  vm_offset_t data, mach_msg_type_number_t dataCnt);
extern kern_return_t mach_vm_region(vm_map_t target_task, mach_vm_address_t *address,
                                   mach_vm_size_t *size, vm_region_flavor_t flavor,
                                   vm_region_info_t info, mach_msg_type_number_t *infoCnt,
                                   mach_port_t *object_name);

// libproc is private on iOS: declare the used functions instead of including
// the macOS-only <libproc.h>.
#include <sys/types.h>
int proc_listallpids(void *buffer, int buffersize);
int proc_name(int pid, void *buffer, uint32_t buffersize);
int proc_pidpath(int pid, void *buffer, uint32_t buffersize);
int proc_regionfilename(int pid, uint64_t address, void *buffer, uint32_t buffersize);
#define PROC_PIDPATHINFO_MAXSIZE (4 * 1024)

// task_for_pid is private on iOS as well.
extern kern_return_t task_for_pid(mach_port_t target_tport, int pid, mach_port_t *t);

#pragma mark - Process lookup

int AXFindProcessPID(NSString *name) {
    const char *needle = name.UTF8String;
    if (!needle || !*needle) {
        return -1;
    }
    int count = proc_listallpids(NULL, 0);
    if (count <= 0) {
        return -1;
    }
    int capacity = count + 64;   // processes can spawn while we look
    pid_t *pids = calloc((size_t)capacity, sizeof(pid_t));
    if (!pids) {
        return -1;
    }
    int got = proc_listallpids(pids, capacity * (int)sizeof(pid_t));
    int found = -1;
    for (int i = 0; i < got; i++) {
        pid_t pid = pids[i];
        if (pid <= 0) {
            continue;
        }
        char namebuf[256] = {0};
        if (proc_name(pid, namebuf, sizeof(namebuf)) > 0 && strstr(namebuf, needle)) {
            found = pid;
            break;
        }
    }
    free(pids);
    return found;
}

#pragma mark - Attach / detach

int AXAttach(pid_t pid, AXTarget *out) {
    if (pid <= 0 || !out) {
        return -1;
    }
    mach_port_t task = MACH_PORT_NULL;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &task);
    if (kr != KERN_SUCCESS || task == MACH_PORT_NULL) {
        return (int)kr;
    }
    out->task = task;
    out->pid = pid;

    // Main image base: first executable region belonging to the target's main executable.
    char exePath[PROC_PIDPATHINFO_MAXSIZE] = {0};
    proc_pidpath(pid, exePath, sizeof(exePath));
    uint64_t base = 0;
    mach_vm_address_t addr = 0;
    while (true) {
        mach_vm_size_t size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t info_count = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t object_name = MACH_PORT_NULL;
        kern_return_t r = mach_vm_region(task, &addr, &size, VM_REGION_BASIC_INFO_64,
                                        (vm_region_info_t)&info, &info_count, &object_name);
        if (r != KERN_SUCCESS) {
            break;
        }
        if (object_name != MACH_PORT_NULL) {
            mach_port_deallocate(mach_task_self(), object_name);
        }
        char regionPath[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if ((info.protection & VM_PROT_EXECUTE) &&
            proc_regionfilename(pid, addr, regionPath, sizeof(regionPath)) > 0 &&
            exePath[0] && strcmp(regionPath, exePath) == 0) {
            base = addr;
            break;
        }
        addr += size;
    }
    out->mainBase = base;
    return 0;
}

void AXDetach(AXTarget *target) {
    if (target && target->task != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), target->task);
        target->task = MACH_PORT_NULL;
    }
}

uint64_t AXModuleBase(AXTarget *target, const char *moduleName) {
    if (!target || !moduleName) {
        return 0;
    }
    mach_vm_address_t addr = 0;
    while (true) {
        mach_vm_size_t size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t info_count = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t object_name = MACH_PORT_NULL;
        kern_return_t r = mach_vm_region(target->task, &addr, &size, VM_REGION_BASIC_INFO_64,
                                        (vm_region_info_t)&info, &info_count, &object_name);
        if (r != KERN_SUCCESS) {
            break;
        }
        if (object_name != MACH_PORT_NULL) {
            mach_port_deallocate(mach_task_self(), object_name);
        }
        char regionPath[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if ((info.protection & VM_PROT_EXECUTE) &&
            proc_regionfilename(target->pid, addr, regionPath, sizeof(regionPath)) > 0 &&
            strstr(regionPath, moduleName)) {
            return addr;
        }
        addr += size;
    }
    return 0;
}

#pragma mark - Memory access

int AXReadMemory(AXTarget *target, uint64_t address, void *buffer, size_t size) {
    if (!target || target->task == MACH_PORT_NULL || !address || !buffer || !size) {
        return -1;
    }
    mach_vm_size_t read = 0;
    kern_return_t kr = mach_vm_read_overwrite(target->task, address, size,
                                              (mach_vm_address_t)buffer, &read);
    if (kr != KERN_SUCCESS || read != size) {
        return -2;
    }
    return 0;
}

int AXWriteMemory(AXTarget *target, uint64_t address, const void *buffer, size_t size) {
    if (!target || target->task == MACH_PORT_NULL || !address || !buffer || !size) {
        return -1;
    }
    kern_return_t kr = mach_vm_write(target->task, address, (vm_offset_t)buffer, (mach_msg_type_number_t)size);
    return kr == KERN_SUCCESS ? 0 : (int)kr;
}

BOOL AXReadOK(AXTarget *target, uint64_t address, void *buffer, size_t size) {
    return AXReadMemory(target, address, buffer, size) == 0;
}

uint64_t AXReadU64(AXTarget *target, uint64_t address) {
    uint64_t v = 0;
    AXReadMemory(target, address, &v, sizeof(v));
    return v;
}

uint32_t AXReadU32(AXTarget *target, uint64_t address) {
    uint32_t v = 0;
    AXReadMemory(target, address, &v, sizeof(v));
    return v;
}

uint8_t AXReadU8(AXTarget *target, uint64_t address) {
    uint8_t v = 0;
    AXReadMemory(target, address, &v, sizeof(v));
    return v;
}

float AXReadF32(AXTarget *target, uint64_t address) {
    float v = 0;
    AXReadMemory(target, address, &v, sizeof(v));
    return v;
}
