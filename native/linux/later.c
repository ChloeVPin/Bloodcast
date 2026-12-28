// What Linux has no answer for yet, or never will.
#include "host.h"
void bloodcast_turn(void) {}
void bloodcast_offscreen_turn(void) {}
void bloodcast_rest(uint64_t rest) { (void)rest; }
void bloodcast_arrive(void) {}
void bloodcast_leave(void) {}
void bloodcast_has_keys(void) {}
uint64_t bloodcast_keys_went(void) { return 0; }
void bloodcast_settings_aside(void) {}
void bloodcast_settings_back(void) {}
uint64_t bloodcast_less_motion(void) { return 0; }
uint64_t bloodcast_more_contrast(void) { return 0; }
void bloodcast_announce(const uint8_t *text, size_t text_len) { (void)text; (void)text_len; }
void bloodcast_start(void) {}
uint64_t bloodcast_busy(void) { return 0; }
uint64_t bloodcast_renew(const uint8_t *keep, size_t keep_len) { (void)keep; (void)keep_len; return 0; }
uint64_t bloodcast_renewed(void) { return 0; }
uint64_t bloodcast_carried(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
uint64_t bloodcast_reopened(void) { return 0; }
uint64_t bloodcast_watch_key(uint64_t id, uint64_t code, uint64_t mods) { (void)id; (void)code; (void)mods; return 0; }
uint64_t bloodcast_pressed_key(void) { return 0; }
void bloodcast_drop_keys(void) {}
uint64_t bloodcast_glass_sync(float scrim_alpha, float fade_h, const float *rects, size_t rects_len) { (void)scrim_alpha; (void)fade_h; (void)rects; (void)rects_len; return 0; }
uint64_t bloodcast_set_menus(const uint8_t *app, size_t app_len, const uint8_t *help, size_t help_len, const uint8_t *icon, size_t icon_len) { (void)app; (void)app_len; (void)help; (void)help_len; (void)icon; (void)icon_len; return 0; }
uint64_t bloodcast_menu_icon(uint64_t show) { (void)show; return 0; }
uint64_t bloodcast_menu_choice(void) { return 0; }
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
uint64_t bloodcast_reader(void) { return 0; }
void bloodcast_look_for(const uint8_t *what, size_t what_len) { (void)what; (void)what_len; }
uint64_t bloodcast_found(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
uint64_t bloodcast_texts_unread(void) { return 0; }
uint64_t bloodcast_texts_slow(void) { return 0; }
void bloodcast_texts_forget(void) {}
int64_t bloodcast_clipboard_picture(int64_t stamp, uint64_t most, uint8_t *out, size_t out_len) { (void)stamp; (void)most; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_picture_copy(uint64_t id) { (void)id; return 0; }
void bloodcast_pictures_keep(const uint8_t *ids, size_t ids_len) { (void)ids; (void)ids_len; }
uint64_t bloodcast_file_copy(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; return 0; }
uint64_t bloodcast_thumb(const uint8_t *name, size_t name_len, float w, float h, float scale, float radius, uint8_t *out, size_t out_len) { (void)name; (void)name_len; (void)w; (void)h; (void)scale; (void)radius; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_file_facts(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { (void)path; (void)path_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_openers(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { (void)path; (void)path_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_open_with(const uint8_t *path, size_t path_len, const uint8_t *app, size_t app_len) { (void)path; (void)path_len; (void)app; (void)app_len; return 0; }
uint64_t bloodcast_trash(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; return 0; }
void bloodcast_look(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; }
uint64_t bloodcast_looking(void) { return 0; }
uint64_t bloodcast_running_apps(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
uint64_t bloodcast_quit_app(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; return 0; }
uint64_t bloodcast_open(uint64_t as_text, const uint8_t *what, size_t what_len) { (void)as_text; (void)what; (void)what_len; return 0; }
uint64_t bloodcast_reveal(const uint8_t *path, size_t path_len) { (void)path; (void)path_len; return 0; }
uint64_t bloodcast_run(uint64_t own_rights, const uint8_t *command, size_t command_len) { (void)own_rights; (void)command; (void)command_len; return 0; }
uint64_t bloodcast_run_failure(void) { return 0; }
int64_t bloodcast_clipboard_stamp(void) { return 0; }
int64_t bloodcast_clipboard_text(int64_t stamp, uint8_t *out, size_t out_len) { (void)stamp; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_clipboard_denied(void) { return 0; }
uint64_t bloodcast_lock_screen(void) { return 0; }
uint64_t bloodcast_login_item(void) { return 0; }
uint64_t bloodcast_set_login_item(uint64_t on) { (void)on; return 0; }
uint64_t bloodcast_opened_at_login(void) { return 0; }
uint64_t bloodcast_hand_over(void) { return 0; }
uint64_t bloodcast_version(uint8_t *out, size_t out_len) { (void)out; (void)out_len; return 0; }
uint64_t bloodcast_app_name(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { (void)path; (void)path_len; (void)out; (void)out_len; return 0; }
int64_t bloodcast_utc_offset(void) { return 0; }
uint64_t bloodcast_front_app(uint64_t remember, uint8_t *out, size_t out_len) { (void)remember; (void)out; (void)out_len; return 0; }
int64_t bloodcast_target(void) { return 0; }
uint64_t bloodcast_paste_rights(void) { return 0; }
uint64_t bloodcast_can_paste(void) { return 0; }
uint64_t bloodcast_ask_paste(void) { return 0; }
void bloodcast_step_aside(void) {}
uint64_t bloodcast_paste(void) { return 0; }
void bloodcast_tell(const uint8_t *text, size_t text_len) { (void)text; (void)text_len; }
uint64_t bloodcast_key_code(uint64_t ch, uint64_t cmd, uint64_t fallback) { (void)ch; (void)cmd; (void)fallback; return 0; }
uint64_t bloodcast_shortcut_taken(uint64_t code, uint64_t mods) { (void)code; (void)mods; return 0; }
uint64_t bloodcast_shortcut_kept(uint64_t code, uint64_t mods) { (void)code; (void)mods; return 0; }
float bloodcast_scale(uint64_t settings) { (void)settings; return 0; }
uint64_t bloodcast_name_key(const uint8_t *name, size_t name_len, uint8_t *out, size_t out_len) { (void)name; (void)name_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_draw_icon(uint64_t kind, float box, float pt, float scale, uint32_t ink, const uint8_t *name, size_t name_len, uint8_t *out, size_t out_len) { (void)kind; (void)box; (void)pt; (void)scale; (void)ink; (void)name; (void)name_len; (void)out; (void)out_len; return 0; }
uint64_t bloodcast_photograph(uint64_t settings, const uint8_t *path, size_t path_len) { (void)settings; (void)path; (void)path_len; return 0; }
#define HOST(name) __wrap_blood_ui_##name
uint64_t HOST(register_hotkey)(uint64_t host, uint64_t id, uint64_t code, uint64_t mods) { (void)host, (void)id, (void)code, (void)mods; return 1; }
uint64_t HOST(unregister_hotkey)(uint64_t host, uint64_t id) { (void)host, (void)id; return 1; }
uint64_t HOST(clipboard_read)(uint64_t host, uint8_t *out, uint64_t cap) { (void)host, (void)out, (void)cap; return 0; }
uint64_t HOST(clipboard_write)(uint64_t host, const uint8_t *text, uint64_t len) { (void)host, (void)text, (void)len; return 0; }
