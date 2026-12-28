// The letters of Bloodcast, for each thing that words are for. This is the only place that says what they look like.
// type.blood has the same list, in the same order.
enum { TYPE_TEXT, TYPE_NOTE, TYPE_TITLE, TYPE_LABEL, TYPE_LARGE, TYPE_KEY, TYPES };

typedef struct {
    // The axes of Allo. Its optical size follows the size of the words by itself.
    float weight, round;
    // Digits that are all as wide, so that a number that changes stays where it is.
    bool even;
    // Signs as high as capitals.
    bool capitals;
    // The nearest of Blood's four weights, for the system's font: 0 regular, 1 medium, 2 semibold.
    int plain;
} TypeLook;

static const TypeLook k_type[TYPES] = {
    [TYPE_TEXT] = {420, 60, false, false, 0},
    [TYPE_NOTE] = {420, 60, true, false, 0},
    [TYPE_TITLE] = {520, 60, false, false, 1},
    [TYPE_LABEL] = {610, 60, false, false, 2},
    [TYPE_LARGE] = {610, 100, false, false, 2},
    [TYPE_KEY] = {520, 60, false, true, 1},
};
