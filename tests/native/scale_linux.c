// How large everything is, from made-up lists of settings as the desktops write them.
#include "../../native/linux/settings.c"

enum { OWNER = 7, LIST = 400 };
static const char *resources;
static uint8_t list[256];
static size_t list_len;
xcb_connection_t *bloodcast_x(void) { return (xcb_connection_t *)list; }
xcb_window_t bloodcast_x_root(void) { return 1; }
xcb_atom_t bloodcast_x_atom(const char *name) { (void)name; return LIST; }
xcb_get_selection_owner_cookie_t xcb_get_selection_owner(xcb_connection_t *c, xcb_atom_t which) { (void)c, (void)which; return (xcb_get_selection_owner_cookie_t){ 0 }; }
xcb_get_selection_owner_reply_t *xcb_get_selection_owner_reply(xcb_connection_t *c, xcb_get_selection_owner_cookie_t asked, xcb_generic_error_t **bad) {
    (void)c, (void)asked, (void)bad;
    xcb_get_selection_owner_reply_t *r = calloc(1, sizeof *r);
    r->owner = list_len ? OWNER : 0;
    return r;
}
void *bloodcast_x_property(xcb_window_t window, xcb_atom_t property, xcb_atom_t type, size_t *len) {
    (void)property, (void)type;
    if (window != OWNER) return resources ? strdup(resources) : NULL;
    *len = list_len;
    return memcpy(malloc(list_len), list, list_len);
}

static void add(const void *bytes, size_t n) { memcpy(list + list_len, bytes, n), list_len += n; }

// A list with a theme, and how many times larger everything is, when that is told.
static void lay(const char *dpi, uint32_t times) {
    static const char theme[] = "Net/ThemeName", factor[] = "Gdk/WindowScalingFactor";
    const uint32_t none = 0, count = times ? 2 : 1, seven = 7;
    resources = dpi;
    list_len = 0;
    add(&none, 4), add(&none, 4), add(&count, 4);
    add((uint8_t[]){ 1, 0, sizeof theme - 1, 0 }, 4), add(theme, 13), add(&none, 3), add(&none, 4), add(&seven, 4), add("Adwaita", 8);
    if (times) add((uint8_t[]){ 0, 0, sizeof factor - 1, 0 }, 4), add(factor, 23), add(&none, 1), add(&none, 4), add(&times, 4);
}

static int scaled(const char *what, float wanted) {
    float got = bloodcast_x_scale();
    char *theme = bloodcast_x_setting("Net/ThemeName");
    bool ok = got == wanted && theme && !strcmp(theme, "Adwaita");
    printf("%s scale: %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) printf("     got %g with the theme <%s>, wanted %g\n", (double)got, theme ?: "nothing", (double)wanted);
    free(theme);
    return !ok;
}

int main(void) {
    lay(NULL, 0);
    int bad = scaled("nothing is said", 1);
    lay("Xft.dpi:\t144\n", 0);
    bad |= scaled("letters half as large again", 1.5f);
    lay("Xft.hintstyle:\thintnone\n", 2);
    bad |= scaled("XFCE doubles everything", 2);
    lay("Xft.dpi:\t192\n", 2);
    return bad | scaled("GNOME and Cinnamon say it twice", 2);
}
