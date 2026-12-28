#include "behind.h"
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/XShm.h>
#include <dlfcn.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ipc.h>
#include <sys/shm.h>

#define X_CALLS(X) X(XOpenDisplay) X(XQueryExtension) X(XGetVisualInfo) X(XFree) X(XGetImage) X(XSync) X(XSetErrorHandler) X(XGetWindowAttributes)
#define EXT_CALLS(X) X(XShmQueryExtension) X(XShmCreateImage) X(XShmAttach) X(XShmDetach) X(XShmGetImage)
#define CALL(name) static typeof(&name) p_##name;
X_CALLS(CALL) EXT_CALLS(CALL)
#undef CALL

static Display *g_display;
static bool     g_shares; // whether the server can write into our memory
static bool     g_nested; // XWayland, which can't see the windows of others
static bool     g_failed;

static bool open_libraries(void) {
    static int open;
    if (open) return open > 0;
    open = -1;
    void *x = dlopen("libX11.so.6", RTLD_NOW | RTLD_LOCAL), *ext = dlopen("libXext.so.6", RTLD_NOW | RTLD_LOCAL);
#define FROM_X(name) if (!(p_##name = (typeof(&name))(x ? dlsym(x, #name) : NULL))) return false;
#define FROM_EXT(name) p_##name = (typeof(&name))(ext ? dlsym(ext, #name) : NULL); shares = shares && p_##name;
    bool shares = true;
    X_CALLS(FROM_X) EXT_CALLS(FROM_EXT)
    g_shares = shares;
    open = 1;
    return true;
}

// It stays open, as the graphics driver keeps hold of it.
void *bloodcast_x11_display(void) {
    if (g_display || !open_libraries() || !(g_display = p_XOpenDisplay(NULL))) return g_display;
    int op, event, error;
    g_nested = p_XQueryExtension(g_display, "XWAYLAND", &op, &event, &error);
    g_shares = g_shares && p_XShmQueryExtension(g_display);
    return g_display;
}

int bloodcast_x11_depth(void *display, unsigned visual) {
    XVisualInfo like = {.visualid = visual};
    int n = 0;
    XVisualInfo *found = p_XGetVisualInfo(display, VisualIDMask, &like, &n);
    int depth = found && n ? found->depth : 0;
    if (found) p_XFree(found);
    return depth;
}

void bloodcast_x11_size(int *w, int *h) {
    XWindowAttributes root;
    *w = *h = 0;
    // `DisplayWidth` stays what it was when a screen is added.
    if (bloodcast_x11_display() && p_XGetWindowAttributes(g_display, DefaultRootWindow(g_display), &root)) { *w = root.width; *h = root.height; }
}

bool bloodcast_x11_sees(void) { return bloodcast_x11_display() && !g_nested; }

static int note(Display *d, XErrorEvent *e) { (void)d; (void)e; g_failed = true; return 0; }

static bool readable(const XImage *i) {
    return i->bits_per_pixel == 32 && i->byte_order == LSBFirst && i->green_mask == 0xFF00 && (i->red_mask == 0xFF0000 || i->red_mask == 0xFF);
}

static uint8_t *packed(const uint8_t *from, int stride, int w, int h) {
    uint8_t *to = malloc((size_t)w * (size_t)h * 4);
    for (int y = 0; to && y < h; y++) memcpy(to + (size_t)y * (size_t)w * 4, from + (size_t)y * (size_t)stride, (size_t)w * 4);
    return to;
}

static XImage *shared(Window root, int x, int y, int w, int h, uint8_t **own) {
    XWindowAttributes a;
    if (!g_shares || !p_XGetWindowAttributes(g_display, root, &a)) return NULL;
    XShmSegmentInfo memory = {.shmid = -1};
    XImage *i = p_XShmCreateImage(g_display, a.visual, (unsigned)a.depth, ZPixmap, NULL, &memory, (unsigned)w, (unsigned)h);
    if (!i) return NULL;
    if (readable(i)) memory.shmid = shmget(IPC_PRIVATE, (size_t)i->bytes_per_line * (size_t)h, IPC_CREAT | 0600);
    if (memory.shmid >= 0) {
        memory.shmaddr = i->data = shmat(memory.shmid, NULL, 0);
        if (memory.shmaddr != (char *)-1) {
            p_XShmAttach(g_display, &memory);
            p_XSync(g_display, False);
            if (!g_failed && p_XShmGetImage(g_display, root, i, x, y, AllPlanes) && !g_failed) *own = packed((uint8_t *)i->data, i->bytes_per_line, w, h);
            p_XShmDetach(g_display, &memory);
            p_XSync(g_display, False);
            shmdt(memory.shmaddr);
        }
        shmctl(memory.shmid, IPC_RMID, NULL);
    }
    i->data = NULL;
    return i;
}

// Every pixel of the result is the mean of `n` by `n`. What it is for gets blurred anyway.
static void shrink(uint8_t *own, int *w, int *h, int n) {
    int to_w = *w / n, to_h = *h / n;
    for (int y = 0; y < to_h; y++) {
        for (int x = 0; x < to_w; x++) {
            uint32_t sum[4] = {0};
            for (int j = 0; j < n; j++) {
                const uint8_t *from = own + ((size_t)(y * n + j) * (size_t)*w + (size_t)(x * n)) * 4;
                for (int i = 0; i < n * 4; i++) sum[i & 3] += from[i];
            }
            uint8_t *to = own + ((size_t)y * (size_t)to_w + (size_t)x) * 4;
            for (int c = 0; c < 4; c++) to[c] = (uint8_t)(sum[c] / (uint32_t)(n * n));
        }
    }
    *w = to_w;
    *h = to_h;
}

bool bloodcast_x11_take(const BehindPlace *at, BehindPicture *out, uint8_t **own) {
    int all_w, all_h;
    if (!bloodcast_x11_sees()) return false;
    bloodcast_x11_size(&all_w, &all_h);
    float w_px = at->w * at->scale, h_px = at->h * at->scale, m = at->margin * at->scale;
    float left = at->x < 0.0f ? ((float)all_w - w_px) / 2.0f : at->x, top = at->y < 0.0f ? ((float)all_h - h_px) / 2.0f : at->y;
    int x = (int)fmaxf(left - m, 0.0f), y = (int)fmaxf(top - m, 0.0f);
    int w = (int)fminf(left + w_px + m, (float)all_w) - x, h = (int)fminf(top + h_px + m, (float)all_h) - y;
    if (at->moves) { x = y = 0; w = all_w; h = all_h; }
    if (w < 1 || h < 1) return false;
    Window root = DefaultRootWindow(g_display);
    g_failed = false;
    XErrorHandler before = p_XSetErrorHandler(note);
    XImage *i = shared(root, x, y, w, h, own);
    if (!*own) {
        if (i) XDestroyImage(i);
        g_failed = false;
        i = p_XGetImage(g_display, root, x, y, (unsigned)w, (unsigned)h, AllPlanes, ZPixmap);
        if (i && !g_failed && readable(i)) *own = packed((uint8_t *)i->data, i->bytes_per_line, w, h);
    }
    p_XSetErrorHandler(before);
    if (*own && at->moves && w >= 64 && h >= 64) {
        int n = (int)lroundf(4.0f * fmaxf(at->scale, 1.0f));
        shrink(*own, &w, &h, n);
        *out = (BehindPicture){.pixels = *own, .w = w, .h = h, .bgr = i->red_mask == 0xFF0000, .x = left / (float)n, .y = top / (float)n, .scale = at->scale / (float)n};
    } else if (*own) *out = (BehindPicture){.pixels = *own, .w = w, .h = h, .bgr = i->red_mask == 0xFF0000, .x = left - (float)x, .y = top - (float)y, .scale = at->scale};
    if (i) XDestroyImage(i);
    return *own;
}
