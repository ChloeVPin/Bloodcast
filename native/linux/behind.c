#include "behind.h"
#include <stdlib.h>
#include <string.h>
struct Behind { uint8_t *own; BehindPicture picture; bool pretended; };
Behind *bloodcast_behind_open(BloodcastGpuKind kind) { (void)kind; return calloc(1, sizeof(Behind)); }
void bloodcast_behind_close(Behind *b) { if (b) free(b->own); free(b); }
#include <dlfcn.h>
void *bloodcast_behind_display(Behind *b) { (void)b; static void *d; if (!d) { void *l = dlopen("libX11.so.6", RTLD_NOW); void *(*o)(const char *) = l ? (void *(*)(const char *))dlsym(l, "XOpenDisplay") : NULL; d = o ? o(NULL) : NULL; } return d; }
#include "host.h"
int bloodcast_behind_depth(void *display, unsigned visual) { (void)display;
    xcb_screen_t *s = xcb_setup_roots_iterator(xcb_get_setup(bloodcast_x())).data;
    for (xcb_depth_iterator_t d = xcb_screen_allowed_depths_iterator(s); d.rem; xcb_depth_next(&d))
        for (xcb_visualtype_iterator_t v = xcb_depth_visuals_iterator(d.data); v.rem; xcb_visualtype_next(&v)) if (v.data->visual_id == visual) return d.data->depth;
    return 0; }
void bloodcast_behind_place(Behind *b, const char *o, float x, float y, float w, float h, float s, float m, uint32_t win) { (void)b; (void)o; (void)x; (void)y; (void)w; (void)h; (void)s; (void)m; (void)win; }
bool bloodcast_behind_look(Behind *b, bool light) { (void)light; return b->own; }
void bloodcast_behind_forget(Behind *b) { free(b->own); b->own = NULL; b->picture = (BehindPicture){0}; }
bool bloodcast_behind_changed(Behind *b) { (void)b; return false; }
int bloodcast_behind_fd(Behind *b) { (void)b; return -1; }
const BehindPicture *bloodcast_behind_picture(Behind *b) { return b && b->own ? &b->picture : NULL; }
void bloodcast_behind_pretend(Behind *b, const uint8_t *rgba, int w, int h, float x, float y, float scale) {
    free(b->own); b->own = malloc((size_t)w * (size_t)h * 4); memcpy(b->own, rgba, (size_t)w * (size_t)h * 4);
    b->picture = (BehindPicture){b->own, w, h, x, y, scale};
}
