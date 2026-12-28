// What Linux has no answer for yet, or never will.
#include "host.h"
void bloodcast_arrive(void) {}
void bloodcast_leave(void) {}
void bloodcast_has_keys(void) {}
void bloodcast_settings_aside(void) {}
void bloodcast_settings_back(void) {}
void bloodcast_announce(const uint8_t *text, size_t text_len) { (void)text; (void)text_len; }
uint64_t bloodcast_glass_sync(float scrim_alpha, float fade_h, const float *rects, size_t rects_len) { (void)scrim_alpha; (void)fade_h; (void)rects; (void)rects_len; return 0; }
uint64_t bloodcast_set_menus(const uint8_t *app, size_t app_len, const uint8_t *help, size_t help_len, const uint8_t *icon, size_t icon_len) { (void)app; (void)app_len; (void)help; (void)help_len; (void)icon; (void)icon_len; return 0; }
uint64_t bloodcast_menu_icon(uint64_t show) { (void)show; return 0; }
void bloodcast_ask_latest(const uint8_t *url, size_t url_len) { (void)url; (void)url_len; }
int64_t bloodcast_latest(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
int64_t bloodcast_right_click(void) { return 0; }
void bloodcast_right_press(float x, float y, uint64_t control) { (void)x; (void)y; (void)control; }
uint64_t bloodcast_menu_press(uint64_t row) { (void)row; return 0; }
uint64_t bloodcast_menu_state(void) { return 0; }
void bloodcast_form_open(const uint8_t *text, size_t text_len) { (void)text; (void)text_len; }
void bloodcast_form_show(const uint8_t *text, size_t text_len) { (void)text; (void)text_len; }
void bloodcast_form_close(void) {}
uint64_t bloodcast_form_event(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
void bloodcast_form_choose_app(void) {}
void bloodcast_form_choose_export(void) {}
uint64_t bloodcast_form_press(const uint8_t *name, size_t name_len) { (void)name; (void)name_len; return 0; }
void bloodcast_form_key(uint64_t ch, uint64_t code, uint64_t mods) { (void)ch; (void)code; (void)mods; }
uint64_t bloodcast_form_state(void) { return 0; }
void bloodcast_look_for(const uint8_t *what, size_t what_len) { (void)what; (void)what_len; }
uint64_t bloodcast_found(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
uint64_t bloodcast_texts_unread(void) { return 0; }
uint64_t bloodcast_texts_slow(void) { return 0; }
void bloodcast_texts_forget(void) {}
uint64_t bloodcast_thumb(const uint8_t *name, size_t name_len, float w, float h, float scale, float radius, uint8_t *out, size_t out_len) { (void)name; (void)name_len; (void)w; (void)h; (void)scale; (void)radius; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_file_facts(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { (void)path; (void)path_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_openers(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { (void)path; (void)path_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_trash(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; return 0; }
void bloodcast_look(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; }
uint64_t bloodcast_looking(void) { return 0; }
uint64_t bloodcast_lock_screen(void) { return 0; }
uint64_t bloodcast_paste_rights(void) { return 0; }
uint64_t bloodcast_can_paste(void) { return 0; }
uint64_t bloodcast_ask_paste(void) { return 0; }
void bloodcast_step_aside(void) {}
uint64_t bloodcast_paste(void) { return 0; }
uint64_t bloodcast_draw_icon(uint64_t kind, float box, float pt, float scale, uint32_t ink, const uint8_t *name, size_t name_len, uint8_t *out, size_t out_len) { (void)kind; (void)box; (void)pt; (void)scale; (void)ink; (void)name; (void)name_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_photograph(uint64_t settings, const uint8_t *path, size_t path_len) { (void)settings; (void)path; (void)path_len; return 0; }
