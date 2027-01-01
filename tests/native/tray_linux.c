// Reads the key names in the shortcut of a tray menu row.
#include "../../native/linux/tray.c"
#include <assert.h>

static bool chord_name(uint32_t key, const char *wanted) {
    DBusMessage *message = dbus_message_new(DBUS_MESSAGE_TYPE_SIGNAL);
    assert(message);
    DBusMessageIter root, variant, chords, chord, words;
    dbus_message_iter_init_append(message, &root);
    Row row = { .id = 1, .key = key, .mods = 0 };
    add_chord(&root, &row);
    bool good = false;
    if (dbus_message_iter_init(message, &variant) && dbus_message_iter_get_arg_type(&variant) == DBUS_TYPE_VARIANT) {
        dbus_message_iter_recurse(&variant, &chords);
        if (dbus_message_iter_get_arg_type(&chords) == DBUS_TYPE_ARRAY) {
            dbus_message_iter_recurse(&chords, &chord);
            if (dbus_message_iter_get_arg_type(&chord) == DBUS_TYPE_ARRAY) {
                dbus_message_iter_recurse(&chord, &words);
                const char *name = NULL;
                while (dbus_message_iter_get_arg_type(&words) == DBUS_TYPE_STRING) {
                    dbus_message_iter_get_basic(&words, &name);
                    dbus_message_iter_next(&words);
                }
                good = name && !strcmp(name, wanted);
                if (!good && name) printf("     key 0x%X read as <%s>, wanted <%s>\n", key, name, wanted);
            }
        }
    }
    dbus_message_unref(message);
    return good;
}

int main(void) {
    bool key_insert = chord_name(0xF727, "Insert"), key_delete = chord_name(0xF728, "Delete");
    bool key_home = chord_name(0xF729, "Home"), key_end = chord_name(0xF72B, "End");
    bool key_prior = chord_name(0xF72C, "Prior"), key_next = chord_name(0xF72D, "Next");
    bool key_f1 = chord_name(0xF704, "F1"), key_f12 = chord_name(0xF70F, "F12"), key_up = chord_name(0xF700, "Up");
    bool good = key_insert && key_delete && key_home && key_end && key_prior && key_next && key_f1 && key_f12 && key_up;
    printf("%s tray: the shortcut names the key that was chosen, not a number for it\n", good ? "ok  " : "FAIL");
    return !good;
}
