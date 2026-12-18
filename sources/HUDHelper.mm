//
//  HUDHelper.mm
//  TrollSpeed
//
//  Created by Lessica on 2024/1/24.
//

#import <spawn.h>
#import <unistd.h>
#import <notify.h>
#import <mach-o/dyld.h>

#import "HUDHelper.h"
#import "NSUserDefaults+Private.h"

extern "C" char **environ;

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern "C" int posix_spawnattr_set_persona_np(const posix_spawnattr_t* __restrict, uid_t, uint32_t);
extern "C" int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t* __restrict, uid_t);
extern "C" int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t* __restrict, uid_t);

BOOL IsHUDEnabled(void)
{
    static char *executablePath = NULL;
    uint32_t executablePathSize = 0;
    _NSGetExecutablePath(NULL, &executablePathSize);
    executablePath = (char *)calloc(1, executablePathSize);
    _NSGetExecutablePath(executablePath, &executablePathSize);

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);

#if !TARGET_OS_SIMULATOR
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
#endif

    int rc;
    pid_t task_pid;
    const char *args[] = { executablePath, "-check", NULL };
    rc = posix_spawn(&task_pid, executablePath, NULL, &attr, (char **)args, environ);
    if (rc != 0) {
        log_debug(OS_LOG_DEFAULT, "posix_spawn error %s, retrying without persona", strerror(rc));
        posix_spawnattr_t fallbackAttr;
        posix_spawnattr_init(&fallbackAttr);
        rc = posix_spawn(&task_pid, executablePath, NULL, &fallbackAttr, (char **)args, environ);
        posix_spawnattr_destroy(&fallbackAttr);
    }

    posix_spawnattr_destroy(&attr);

    if (rc != 0) {
        return NO;
    }

    log_debug(OS_LOG_DEFAULT, "spawned %{public}s -check pid = %{public}d", executablePath, task_pid);
    
    int status;
    do {
        if (waitpid(task_pid, &status, 0) != -1)
        {
            log_debug(OS_LOG_DEFAULT, "child status %d", WEXITSTATUS(status));
        }
    } while (!WIFEXITED(status) && !WIFSIGNALED(status));

    return WEXITSTATUS(status) != 0;
}

#define LAUNCH_DAEMON_PATH JBROOT_PATH_CSTRING("/Library/LaunchDaemons/com.inighty.binancemonitor.hudservices.plist")

void SetHUDEnabled(BOOL isEnabled)
{
    notify_post(NOTIFY_DISMISSAL_HUD);

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);

#if !TARGET_OS_SIMULATOR
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
#endif

    if (access(LAUNCH_DAEMON_PATH, F_OK) == 0)
    {
        if (!isEnabled) {
            [NSThread sleepForTimeInterval:FADE_OUT_DURATION];
        }

        int rc;
        pid_t task_pid;
        static const char *executablePath = JBROOT_PATH_CSTRING("/usr/bin/launchctl");
        const char *args[] = { executablePath, isEnabled ? "load" : "unload", LAUNCH_DAEMON_PATH, NULL };
        rc = posix_spawn(&task_pid, executablePath, NULL, &attr, (char **)args, environ);
        if (rc != 0) {
            log_debug(OS_LOG_DEFAULT, "posix_spawn error %s", strerror(rc));
        }

        posix_spawnattr_destroy(&attr);

        if (rc != 0) {
            return;
        }

        log_debug(OS_LOG_DEFAULT, "spawned %{public}s -exit pid = %{public}d", executablePath, task_pid);

        int status;
        do {
            if (waitpid(task_pid, &status, 0) != -1)
            {
                log_debug(OS_LOG_DEFAULT, "child status %d", WEXITSTATUS(status));
            }
        } while (!WIFEXITED(status) && !WIFSIGNALED(status));

        return;
    }

    static char *executablePath = NULL;
    uint32_t executablePathSize = 0;
    _NSGetExecutablePath(NULL, &executablePathSize);
    executablePath = (char *)calloc(1, executablePathSize);
    _NSGetExecutablePath(executablePath, &executablePathSize);

    if (isEnabled)
    {
        posix_spawnattr_setpgroup(&attr, 0);
        posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);

        int rc;
        pid_t task_pid;
        const char *args[] = { executablePath, "-hud", NULL };
        rc = posix_spawn(&task_pid, executablePath, NULL, &attr, (char **)args, environ);
        if (rc != 0) {
            log_debug(OS_LOG_DEFAULT, "posix_spawn error %s, retrying without persona", strerror(rc));
            posix_spawnattr_t fallbackAttr;
            posix_spawnattr_init(&fallbackAttr);
            posix_spawnattr_setpgroup(&fallbackAttr, 0);
            posix_spawnattr_setflags(&fallbackAttr, POSIX_SPAWN_SETPGROUP);
            rc = posix_spawn(&task_pid, executablePath, NULL, &fallbackAttr, (char **)args, environ);
            posix_spawnattr_destroy(&fallbackAttr);
        }

        posix_spawnattr_destroy(&attr);

        if (rc != 0) {
            return;
        }

        log_debug(OS_LOG_DEFAULT, "spawned %{public}s -hud pid = %{public}d", executablePath, task_pid);

        int unused;
        waitpid(task_pid, &unused, WNOHANG);
    }
    else
    {
        [NSThread sleepForTimeInterval:FADE_OUT_DURATION];

        int rc;
        pid_t task_pid;
        const char *args[] = { executablePath, "-exit", NULL };
        rc = posix_spawn(&task_pid, executablePath, NULL, &attr, (char **)args, environ);
        if (rc != 0) {
            log_debug(OS_LOG_DEFAULT, "posix_spawn error %s, retrying without persona", strerror(rc));
            posix_spawnattr_t fallbackAttr;
            posix_spawnattr_init(&fallbackAttr);
            rc = posix_spawn(&task_pid, executablePath, NULL, &fallbackAttr, (char **)args, environ);
            posix_spawnattr_destroy(&fallbackAttr);
        }

        posix_spawnattr_destroy(&attr);

        if (rc != 0) {
            return;
        }

        log_debug(OS_LOG_DEFAULT, "spawned %{public}s -exit pid = %{public}d", executablePath, task_pid);

        int status;
        do {
            if (waitpid(task_pid, &status, 0) != -1)
            {
                log_debug(OS_LOG_DEFAULT, "child status %d", WEXITSTATUS(status));
            }
        } while (!WIFEXITED(status) && !WIFSIGNALED(status));
    }
}

#if DEBUG
void SimulateMemoryPressure(void)
{
    static NSString *nsExecutablePath = nil;
    static const char *executablePath = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSBundle *mainBundle = [NSBundle mainBundle];
        nsExecutablePath = [mainBundle pathForResource:@"memory_pressure" ofType:nil];
        if (nsExecutablePath) {
            executablePath = [nsExecutablePath UTF8String];
        }
    });

    if (!executablePath) {
        return;
    }

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);

#if !TARGET_OS_SIMULATOR
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
#endif

    pid_t task_pid;
    const char *args[] = { executablePath, "-l", "critical", NULL };
    posix_spawn(&task_pid, executablePath, NULL, &attr, (char **)args, environ);
    posix_spawnattr_destroy(&attr);

    log_debug(OS_LOG_DEFAULT, "spawned %{public}s -l critical pid = %{public}d", executablePath, task_pid);
}
#endif

const char * const kHUDNotificationReload = NOTIFY_RELOAD_HUD;

NSUserDefaults *GetStandardUserDefaults(void)
{
    static NSUserDefaults *_userDefaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *containerPath = @"/var/mobile";
        if (![[NSFileManager defaultManager] fileExistsAtPath:containerPath]) {
            containerPath = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) firstObject] stringByDeletingLastPathComponent];
        }
        NSURL *containerURL = [NSURL fileURLWithPath:containerPath];
        _userDefaults = [[NSUserDefaults alloc] _initWithSuiteName:nil container:containerURL];
        [_userDefaults registerDefaults:@{
            HUDUserDefaultsKeyUsesCustomOffset: @NO,
            HUDUserDefaultsKeyRealCustomOffsetX: @0,
            HUDUserDefaultsKeyRealCustomOffsetY: @0,
            HUDUserDefaultsKeyUsesCustomFontSize: @NO,
            HUDUserDefaultsKeyRealCustomFontSize: @9,
            HUDUserDefaultsKeyBinanceShowSymbol: @YES,
            HUDUserDefaultsKeyBinanceShowSide: @YES,
            HUDUserDefaultsKeyBinanceShowQuantity: @NO,
            HUDUserDefaultsKeyBinanceShowCurrentPrice: @YES,
            HUDUserDefaultsKeyBinanceShowEntryPrice: @NO,
            HUDUserDefaultsKeyBinanceShowPnL: @YES,
            HUDUserDefaultsKeyBinanceShowROE: @NO,
            HUDUserDefaultsKeyBinanceRefreshInterval: @5,
            HUDUserDefaultsKeyBinanceFocusSymbol: @"",
            HUDUserDefaultsKeyBinanceDisplayMode: @"positions",
            HUDUserDefaultsKeyBinanceShowTotalEquity: @YES,
            HUDUserDefaultsKeyBinanceShowFloatingPnL: @YES,
            HUDUserDefaultsKeyBinanceShowFloatingPnLRate: @NO,
            HUDUserDefaultsKeyBinanceShowTotalROI: @NO,
            HUDUserDefaultsKeyAutoCheckUpdates: @YES,
        }];
    });
    return _userDefaults;
}

void PostHUDNotification(const char *name)
{
    if (!name) return;
    notify_post(name);
    CFStringRef cfName = CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingUTF8);
    if (cfName) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), cfName, NULL, NULL, YES);
        CFRelease(cfName);
    }
}

static NSArray<NSString *> *HUDManagedPreferenceKeys(void)
{
    static NSArray<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = @[
            HUDUserDefaultsKeySelectedMode,
            HUDUserDefaultsKeySelectedModeLandscape,
            HUDUserDefaultsKeyCurrentPositionY,
            HUDUserDefaultsKeyCurrentLandscapePositionY,
            HUDUserDefaultsKeyPassthroughMode,
            HUDUserDefaultsKeyUsesLargeFont,
            HUDUserDefaultsKeyUsesRotation,
            HUDUserDefaultsKeyUsesInvertedColor,
            HUDUserDefaultsKeyKeepInPlace,
            HUDUserDefaultsKeyHideAtSnapshot,
        ];
    });
    return keys;
}

static BOOL RemoveObsoleteHUDPreferenceKeys(NSMutableDictionary<NSString *, id> *userDefaults)
{
    BOOL removed = NO;
    for (NSString *key in @[ @"singleLineMode", @"usesBitrate", @"usesArrowPrefixes", @"displayMode" ])
    {
        if ([userDefaults objectForKey:key] != nil)
        {
            [userDefaults removeObjectForKey:key];
            removed = YES;
        }
    }
    return removed;
}

NSMutableDictionary<NSString *, id> *LoadHUDUserDefaultsDictionary(void)
{
    NSString *path = JBROOT_PATH_NSSTRING(USER_DEFAULTS_PATH);
    NSDictionary *existing = [NSDictionary dictionaryWithContentsOfFile:path];
    if (existing)
    {
        NSMutableDictionary<NSString *, id> *mutableCopy = [existing mutableCopy];
        if (RemoveObsoleteHUDPreferenceKeys(mutableCopy))
        {
            SaveHUDUserDefaultsDictionary(mutableCopy);
        }
        return mutableCopy;
    }

    NSMutableDictionary<NSString *, id> *migrated = [NSMutableDictionary dictionary];
    NSDictionary *legacy = [NSDictionary dictionaryWithContentsOfFile:(JBROOT_PATH_NSSTRING(LEGACY_USER_DEFAULTS_PATH))];
    if (legacy)
    {
        BOOL migratedAny = NO;
        for (NSString *key in HUDManagedPreferenceKeys())
        {
            id value = [legacy objectForKey:key];
            if (value != nil)
            {
                migrated[key] = value;
                migratedAny = YES;
            }
        }
        if (migratedAny)
        {
            SaveHUDUserDefaultsDictionary(migrated);
        }
    }

    return migrated;
}

BOOL SaveHUDUserDefaultsDictionary(NSDictionary<NSString *, id> *dictionary)
{
    NSString *path = JBROOT_PATH_NSSTRING(USER_DEFAULTS_PATH);
    NSString *parentDir = [path stringByDeletingLastPathComponent];
    if (parentDir.length > 0)
    {
        [[NSFileManager defaultManager] createDirectoryAtPath:parentDir withIntermediateDirectories:YES attributes:nil error:nil];
    }

    BOOL wroteSucceed = [dictionary writeToFile:path atomically:YES];
    if (wroteSucceed)
    {
        NSMutableDictionary<NSFileAttributeKey, id> *attrs = [NSMutableDictionary dictionaryWithObject:@(0644) forKey:NSFilePosixPermissions];
        if (geteuid() == 0)
        {
            attrs[NSFileOwnerAccountID] = @501;
            attrs[NSFileGroupOwnerAccountID] = @501;
        }
        [[NSFileManager defaultManager] setAttributes:attrs ofItemAtPath:path error:nil];
    }
    return wroteSucceed;
}
