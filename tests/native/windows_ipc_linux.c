// What Sway, i3 and Hyprland say about windows, cut into the buffers of the window list.
#include "../../native/linux/windows_ipc.c"
#include "../../native/charset.h"
#include <stdio.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/wait.h>

static int failed;
static void expect(const char *what, bool ok) { printf("%s ipc: %s\n", ok ? "ok  " : "FAIL", what), failed += !ok, fflush(stdout); }

// A made-up Hyprland that answers one question from a socket in `folder`.
static bool hyprland_answers(const char *folder) {
    struct sockaddr_un at = { .sun_family = AF_UNIX };
    snprintf(at.sun_path, sizeof at.sun_path, "%s/.socket.sock", folder);
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    bool ok = !mkdir(folder, 0700) && !bind(fd, (struct sockaddr *)&at, sizeof at) && !listen(fd, 1);
    pid_t child = ok ? fork() : -1;
    if (!child) {
        alarm(5);
        char asked[64];
        int to = accept(fd, NULL, NULL);
        bool did = read(to, asked, sizeof asked) > 0 && write(to, "[]", 2) == 2;
        _exit(!did);
    }
    ok = ok && child > 0 && bloodcast_is_hyprland();
    if (child > 0) kill(child, SIGKILL), waitpid(child, NULL, 0);
    close(fd);
    unlink(at.sun_path);
    rmdir(folder);
    return ok;
}

static void hyprland_is_found(void) {
    char run[] = "/tmp/bloodcast-ipc-XXXXXX", name[40], folder[80], hypr[60];
    if (!mkdtemp(run)) { expect("a folder for the made-up Hyprland", false); return; }
    snprintf(name, sizeof name, "bloodcast-test-%d", (int)getpid());
    setenv("XDG_RUNTIME_DIR", run, 1);
    setenv("HYPRLAND_INSTANCE_SIGNATURE", name, 1);
    bool made = !mkdir("/tmp/hypr", 0700);
    snprintf(folder, sizeof folder, "/tmp/hypr/%s", name);
    expect("Hyprland before 0.40 is found in /tmp", hyprland_answers(folder));
    if (made) rmdir("/tmp/hypr");
    snprintf(hypr, sizeof hypr, "%s/hypr", run);
    mkdir(hypr, 0700);
    snprintf(folder, sizeof folder, "%s/%s", hypr, name);
    expect("Hyprland is found in the folder of the session", hyprland_answers(folder));
    rmdir(hypr);
    rmdir(run);
}

int main(void) {
    hyprland_is_found();
    char out[40], raw[256] = "\"";
    size_t at = 1;
    for (int i = 0; i < 40; i++) raw[at++] = (char)0xC3, raw[at++] = (char)0xA9;
    raw[at++] = '"', raw[at] = 0;
    text(raw, out, sizeof out);
    expect("a title of two-byte letters is cut before a whole one", strlen(out) == 38 && is_utf8((unsigned char *)out, strlen(out)));
    strcpy(raw, "\"");
    at = 1;
    for (int i = 0; i < 40; i++) memcpy(raw + at, "\xE6\x97\xA5", 3), at += 3;
    raw[at++] = '"', raw[at] = 0;
    text(raw, out, sizeof out);
    expect("a title of three-byte letters is cut before a whole one", strlen(out) == 39 && is_utf8((unsigned char *)out, strlen(out)));
    strcpy(raw, "\"\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\\u00e9\"");
    text(raw, out, sizeof out);
    expect("escaped letters are written whole", strlen(out) == 38 && is_utf8((unsigned char *)out, strlen(out)));
    strcpy(raw, "\"a\\tb\\u00e9\"");
    text(raw, out, sizeof out);
    expect("escapes still read as before", !strcmp(out, "a b\xC3\xA9"));
    return failed != 0;
}
