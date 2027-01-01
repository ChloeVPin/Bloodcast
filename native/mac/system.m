// System actions that no command line tool does well: volume, media keys, and apps.
#import "shared.h"
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/hidsystem/ev_keymap.h>
#include <arpa/inet.h>
#include <errno.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <signal.h>
#include <sys/resource.h>
#include <sys/stat.h>

static AudioObjectID device_for(AudioObjectPropertySelector which) {
    AudioObjectPropertyAddress at = {which, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioObjectID device = kAudioObjectUnknown;
    UInt32 size = sizeof device;
    return AudioObjectGetPropertyData(kAudioObjectSystemObject, &at, 0, NULL, &size, &device) == noErr ? device : kAudioObjectUnknown;
}

// Whether the device is silent, or -1 when it can't be made so.
static int is_mute(AudioObjectID device, AudioObjectPropertyScope scope) {
    AudioObjectPropertyAddress at = {kAudioDevicePropertyMute, scope, kAudioObjectPropertyElementMain};
    UInt32 on = 0, size = sizeof on;
    Boolean may = false;
    if (AudioObjectIsPropertySettable(device, &at, &may) != noErr || !may) return -1;
    return AudioObjectGetPropertyData(device, &at, 0, NULL, &size, &on) == noErr ? on != 0 : -1;
}

static bool set_mute(AudioObjectID device, AudioObjectPropertyScope scope, bool mute) {
    AudioObjectPropertyAddress at = {kAudioDevicePropertyMute, scope, kAudioObjectPropertyElementMain};
    UInt32 on = mute;
    return AudioObjectSetPropertyData(device, &at, 0, NULL, sizeof on, &on) == noErr;
}

// Does what `bloodcast_volume` is asked for, or returns -4 when it is later than `until` before anything changed.
static int64_t change_sound(uint64_t what, uint64_t amount, double until) {
    bool in = what == 4;
    AudioObjectPropertyScope scope = in ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput;
    AudioObjectID device = device_for(in ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice);
    if (device == kAudioObjectUnknown) return -2;
    int mute = is_mute(device, scope);
    if (CFAbsoluteTimeGetCurrent() > until) return -4;
    if (what >= 3) {
        bool to = amount ? amount == 1 : !mute;
        if (mute < 0 || (mute != to && !set_mute(device, scope, to))) return -2;
        mute = to;
    }
    AudioObjectPropertyAddress at = {kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope, kAudioObjectPropertyElementMain};
    Float32 now = 1;
    UInt32 size = sizeof now;
    bool known = AudioObjectGetPropertyData(device, &at, 0, NULL, &size, &now) == noErr;
    if (what < 3) {
        Float32 by = amount / 100.0f, to = what == 0 ? by : what == 1 ? now + by : now - by;
        now = to < 0.005f ? 0 : to > 1 ? 1 : to;
        if (CFAbsoluteTimeGetCurrent() > until) return -4;
        if (!known || AudioObjectSetPropertyData(device, &at, 0, NULL, sizeof now, &now) != noErr) return -2;
        // Whoever turns it up wants to hear it.
        if (mute == 1 && what != 2 && now > 0) mute = !set_mute(device, scope, false);
    }
    return mute == 1 ? -1 : llround(now * 100);
}

// How long the main thread waits for the sound to change, and after how long a change is not wanted any more, in seconds.
static const double kSound = 0.1, kStale = 2;

// Changes follow each other, as each may start from the volume that the last one left.
@interface BloodcastSound : NSObject {
@public
    dispatch_queue_t queue;
    // Since when a change is under way, or 0.
    _Atomic double since;
}
@end
@implementation BloodcastSound
@end

// A change that took longer than anyone waited. It belongs to its queue until it is `done`.
@interface BloodcastLoud : NSObject {
@public
    uint64_t what;
    double asked;
    int64_t level;
    _Atomic bool done;
}
@end
@implementation BloodcastLoud
@end
static BloodcastLoud *g_late;

// Changes the sound and returns the volume in percent, -1 for silent, -2 when the device has no such control, or -3 when it takes
// longer: the first time does, and so do headphones that are just connecting. `bloodcast_volume_told` tells how it ended then.
// `what` is 0 to set the volume to `amount`, 1 and 2 to go up and down by it, 3 to mute or go on, and 4 to do
// that with the microphone: with 1 as the `amount` to mute, with 2 to go on, and with 0 the other way round than it is.
int64_t bloodcast_volume(uint64_t what, uint64_t amount) {
    static BloodcastSound *sound;
    double now = CFAbsoluteTimeGetCurrent(), since = sound ? sound->since : 0;
    // One that hangs in macOS is left behind, or nothing would ever change the sound again.
    if (!sound || (since > 0 && now - since > kStale)) {
        sound = [BloodcastSound new];
        sound->queue = dispatch_queue_create("bloodcast.sound", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    BloodcastLoud *c = [BloodcastLoud new];
    BloodcastSound *on = sound;
    c->what = what;
    c->asked = now;
    c->level = -4;
    dispatch_async(on->queue, ^{
        on->since = CFAbsoluteTimeGetCurrent();
        if (on->since - now < kStale) c->level = change_sound(what, amount, now + kStale);
        on->since = 0;
        c->done = true;
        dispatch_semaphore_signal(done);
        dispatch_async(dispatch_get_main_queue(), ^{ if (g_late == c) bloodcast_wake_loop(); });
    });
    g_late = nil;
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSound * NSEC_PER_SEC))) == 0) return c->level;
    g_late = c;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((kStale + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (g_late == c) bloodcast_wake_loop(); });
    return -3;
}

// Writes how the last change ended for which `bloodcast_volume` gave -3, once: what it was, a tab, and the volume as there, or -4 when
// the device did not answer. Returns 0 while there is nothing to tell.
uint64_t bloodcast_volume_told(uint8_t *out, size_t cap) {
    BloodcastLoud *c = g_late;
    if (!c || (!c->done && CFAbsoluteTimeGetCurrent() - c->asked < kStale)) return 0;
    g_late = nil;
    return bloodcast_put_text([NSString stringWithFormat:@"%llu\t%lld", c->what, c->done ? c->level : -4], out, cap);
}

// Presses a media key, which macOS gives to the app that plays: 0 play or pause, 1 next, 2 previous.
uint64_t bloodcast_media(uint64_t which) {
    NSInteger key = which == 0 ? NX_KEYTYPE_PLAY : which == 1 ? NX_KEYTYPE_NEXT : NX_KEYTYPE_PREVIOUS;
    for (int up = 0; up < 2; up++) {
        NSInteger state = up ? NX_KEYUP : NX_KEYDOWN;
        NSEvent *e = [NSEvent otherEventWithType:NSEventTypeSystemDefined location:NSZeroPoint modifierFlags:(NSEventModifierFlags)(state << 8) timestamp:0 windowNumber:0
                                         context:nil subtype:NX_SUBTYPE_AUX_CONTROL_BUTTONS data1:key << 16 | state << 8 data2:-1];
        CGEventPost(kCGSessionEventTap, e.CGEvent);
    }
    return 1;
}

// Hides the other apps (0), shows the hidden ones (1), or asks the others (2) or all (3) to quit, which can still show
// their save sheets. "Others" leaves out the app the palette was opened over. Returns how many there were.
uint64_t bloodcast_all_apps(uint64_t what) {
    uint64_t n = 0;
    pid_t front = (pid_t)bloodcast_target();
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular || app.processIdentifier == getpid()) continue;
        if ((what == 0 || what == 2) && app.processIdentifier == front) continue;
        // Finder is part of the desktop. It would only start again.
        if (what >= 2 && [app.bundleIdentifier isEqualToString:@"com.apple.finder"]) continue;
        if (what < 2 && app.hidden != (what == 1)) continue;
        // The first two say no even when they do it.
        if (what == 0) [app hide];
        else if (what == 1) [app unhide];
        else if (![app terminate]) continue;
        n++;
    }
    return n;
}

// Whether Finder can put the app at `path` into the Trash, by what `trash_script` in trash.blood looks at once more.
static bool may_go(const char *path, struct stat *app) {
    struct stat apps, home;
    if (lstat(path, app) || !S_ISDIR(app->st_mode) || app->st_flags & SF_RESTRICTED) return false;
    if ((stat("/Applications", &apps) || apps.st_dev != app->st_dev) && (stat(NSHomeDirectory().fileSystemRepresentation, &home) || home.st_dev != app->st_dev)) return false;
    return ![[NSBundle bundleWithPath:@(path)].bundleIdentifier isEqualToString:NSBundle.mainBundle.bundleIdentifier ?: @""];
}

// Asks all that runs from the app at `path` to quit, also what only stands in the menu bar, if it can go to the Trash.
// Another copy of the app is left alone, unlike in `bloodcast_quit_app`. Returns how many instances were asked.
uint64_t bloodcast_quit_there(const uint8_t *path, size_t len) {
    struct stat app, other;
    if (!may_go(bloodcast_text_of(path, len).fileSystemRepresentation, &app)) return 0;
    uint64_t n = 0;
    for (NSRunningApplication *a in NSWorkspace.sharedWorkspace.runningApplications) {
        const char *at = a.bundleURL.fileSystemRepresentation;
        if (at && !a.terminated && !stat(at, &other) && other.st_dev == app.st_dev && other.st_ino == app.st_ino && [a terminate]) n++;
    }
    return n;
}

// Keeps the display on and the Mac awake, or no longer. It ends with Bloodcast.
uint64_t bloodcast_stay_awake(uint64_t on) {
    static id<NSObject> awake;
    if (awake) [NSProcessInfo.processInfo endActivity:awake];
    awake = on ? [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityIdleDisplaySleepDisabled | NSActivityIdleSystemSleepDisabled reason:@"Keep Awake"] : nil;
    return on ? awake != nil : 1;
}

// A Mac that sleeps, or slows down an app without windows, would ring late. The display may go off meanwhile.
void bloodcast_keep_time(uint64_t on) {
    static id<NSObject> timing;
    if (timing) [NSProcessInfo.processInfo endActivity:timing];
    timing = on ? [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiated reason:@"Timer"] : nil;
}

static NSColorSampler *g_sampler;
static int64_t g_picked = -2;

bool bloodcast_picks_color(void) { return g_sampler != nil; }

// Lets the user choose a colour with macOS's own magnifier, which needs no permission.
uint64_t bloodcast_pick_color(void) {
    if (g_sampler) return 1;
    g_sampler = [NSColorSampler new];
    // The palette goes away first.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [g_sampler showSamplerWithSelectionHandler:^(NSColor *chosen) {
            NSColor *c = [chosen colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            int64_t rgb = c ? llround(c.redComponent * 255) << 16 | llround(c.greenComponent * 255) << 8 | llround(c.blueComponent * 255) : -1;
            dispatch_async(dispatch_get_main_queue(), ^{
                g_picked = rgb;
                g_sampler = nil;
                bloodcast_wake_loop();
            });
        }];
    });
    return 1;
}

// The colour that was chosen since the last call as 0xRRGGBB, -1 when the user gave up, or -2.
int64_t bloodcast_picked_color(void) {
    int64_t rgb = g_picked;
    g_picked = -2;
    return rgb;
}

// The ports where process `pid` waits for others, with commas in between, or nil.
static NSString *ports_of(pid_t pid) {
    int size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, NULL, 0);
    if (size <= 0) return nil;
    NSMutableData *fds = [NSMutableData dataWithLength:(NSUInteger)size];
    size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds.mutableBytes, size);
    NSMutableArray<NSString *> *ports = [NSMutableArray array];
    const struct proc_fdinfo *all = fds.bytes;
    for (int i = 0; i < size / (int)sizeof *all; i++) {
        struct socket_fdinfo at;
        if (all[i].proc_fdtype != PROX_FDTYPE_SOCKET || proc_pidfdinfo(pid, all[i].proc_fd, PROC_PIDFDSOCKETINFO, &at, sizeof at) != sizeof at) continue;
        if (at.psi.soi_kind != SOCKINFO_TCP || at.psi.soi_proto.pri_tcp.tcpsi_state != TSI_S_LISTEN) continue;
        [ports addObject:@(ntohs((uint16_t)at.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport)).stringValue];
    }
    return ports.count ? [ports componentsJoinedByString:@","] : nil;
}

// Writes the user's own processes, one per line: its number, its parent's, nanoseconds on a processor, bytes of memory
// as Activity Monitor counts them, the file it runs, and the ports where it waits for others, if any. Bloodcast itself is
// left out.
uint64_t bloodcast_processes(uint8_t *out, size_t cap) {
    @autoreleasepool {
        mach_timebase_info_data_t base;
        mach_timebase_info(&base);
        // Some more may start in between.
        int room = proc_listpids(PROC_UID_ONLY, getuid(), NULL, 0) + 64 * (int)sizeof(pid_t);
        NSMutableData *pids = [NSMutableData dataWithLength:(NSUInteger)room];
        int count = proc_listpids(PROC_UID_ONLY, getuid(), pids.mutableBytes, room) / (int)sizeof(pid_t);
        NSMutableString *all = [NSMutableString string];
        for (int i = 0; i < count; i++) {
            pid_t pid = ((const pid_t *)pids.bytes)[i];
            char path[PROC_PIDPATHINFO_MAXSIZE];
            struct proc_bsdshortinfo info;
            struct rusage_info_v0 used;
            if (pid <= 1 || pid == getpid() || proc_pidpath(pid, path, sizeof path) <= 0 || strpbrk(path, "\t\n")) continue;
            if (proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, sizeof info) != sizeof info || proc_pid_rusage(pid, RUSAGE_INFO_V0, (rusage_info_t *)&used)) continue;
            NSString *file = @(path);
            if (!file) continue;
            [all appendFormat:@"%d\t%u\t%llu\t%llu\t%@", pid, info.pbsi_ppid, (used.ri_user_time + used.ri_system_time) * base.numer / base.denom, used.ri_phys_footprint, file];
            NSString *ports = ports_of(pid);
            [all appendString:ports ? [NSString stringWithFormat:@"\t%@\n", ports] : @"\n"];
        }
        return bloodcast_put_text(all, out, cap);
    }
}

// Ends a process, with `force` at once, if it still runs the file it was listed with. Returns 1, or 0 when it is gone
// already, or 2 when macOS does not allow it, or 3 when it is an app that was asked to quit and can show its save sheets.
uint64_t bloodcast_stop_process(int64_t pid, uint64_t force, const uint8_t *path, size_t len) {
    char now[PROC_PIDPATHINFO_MAXSIZE];
    if (pid <= 1 || proc_pidpath((pid_t)pid, now, sizeof now) <= 0 || strlen(now) != len || memcmp(now, path, len)) return 0;
    NSRunningApplication *app = force ? nil : [NSRunningApplication runningApplicationWithProcessIdentifier:(pid_t)pid];
    if (app.activationPolicy == NSApplicationActivationPolicyRegular && [app terminate]) return 3;
    return kill((pid_t)pid, force ? SIGKILL : SIGTERM) == 0 ? 1 : errno == ESRCH ? 0 : 2;
}
