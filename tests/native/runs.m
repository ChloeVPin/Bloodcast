// Checks that a program is started as it is told, without a shell, and that it can be stopped.
#import "../../native/mac/shared.h"
#include <crt_externs.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <objc/runtime.h>
#include <signal.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include "stand_ins.inc"

static uint64_t g_runs;
static int g_under_way, g_noted;
static void note_failure(uint64_t run, int code) { (void)run, (void)code; g_noted++; }
uint64_t bloodcast_open(uint64_t as_text, const uint8_t *what, size_t len) { (void)as_text, (void)what, (void)len; return 0; }
NSData *bloodcast_gets_taken(uint64_t first, uint64_t count) { return [[NSString stringWithFormat:@"%llu and %llu", first, count] dataUsingEncoding:NSUTF8StringEncoding]; }
#include "../../native/mac/runs.inc"

static int g_bad;
static void check(const char *what, bool ok) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) g_bad++;
}

// Waits for the next run to end, at most five seconds.
static uint64_t over(void) {
    NSDate *late = [NSDate dateWithTimeIntervalSinceNow:5];
    uint64_t r = 0;
    while (!(r = bloodcast_run_over()) && late.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
    return r;
}

static NSString *printed(uint64_t run) {
    uint8_t bytes[4096];
    uint64_t n = bloodcast_run_read(run, 0, bytes, sizeof bytes);
    return [[NSString alloc] initWithBytes:bytes length:n encoding:NSUTF8StringEncoding];
}

#define START(parts) bloodcast_run_program((const uint8_t *)parts, sizeof parts - 1)

int main(void) {
    @autoreleasepool {
        // Nothing of this means anything to it, as it would to a shell.
        uint64_t run = START("/usr/bin/printf\0[%s]\0a b\0$HOME `id` ; 'x'\0\0two\nlines\0");
        check("a program gets every part as it is, an empty one too", run && over() == run * 256 && [printed(run) isEqual:@"[a b][$HOME `id` ; 'x'][][two\nlines]"]);
        bloodcast_run_drop(run);
        check("and what it printed is forgotten when it is dropped", bloodcast_run_size(run) == 0);
        run = bloodcast_run_fed(3, 2, (const uint8_t *)"/bin/cat\0", 9);
        check("it can read what was got for it", run && over() == run * 256 && [printed(run) isEqual:@"3 and 2"]);
        run = START("/usr/bin/false\0");
        check("its exit code is told, and only once", over() == run * 256 + 1 && !bloodcast_run_over() && !g_noted);
        run = START("/bin/sleep\0" "60\0");
        check("one that nobody waits for any more is stopped", run && bloodcast_run_stop(run, 1) == 1 && over() == run * 256 + 128 + SIGKILL && g_under_way == 0);
        check("what is not there does not start", !START("/no/such/program\0"));
        check("nor does a name without a place, or parts without an end", !START("printf\0x\0") && !START("/usr/bin/printf\0x") && !bloodcast_run_program((const uint8_t *)"", 0));
        check("nor more parts than there may be", !START("/usr/bin/printf\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0a\0"));
    }
    return g_bad != 0;
}
