// Runs desktop tools for shortcuts while one of them hangs and one prints too much.
#include "../../native/linux/hotkeys.c"
#include <assert.h>

int main(void) {
    uint64_t started = bloodcast_now_ns();
    char *out = bloodcast_output_of((char *[]){ "sh", "-c", "sleep 20", NULL });
    uint64_t took = (bloodcast_now_ns() - started) / 1000000ull;
    bool hung = !out && took >= 9000 && took < 14000;
    printf("%s hotkeys: a program that hangs is given up after ten seconds\n", hung ? "ok  " : "FAIL");
    free(out);
    char *said = bloodcast_output_of((char *[]){ "sh", "-c", "printf hello", NULL });
    bool good = said && !strcmp(said, "hello");
    printf("%s hotkeys: a program that answers is heard\n", good ? "ok  " : "FAIL");
    free(said);
    char *much = bloodcast_output_of((char *[]){ "sh", "-c", "head -c 2000000 /dev/zero | tr '\\0' x", NULL });
    bool capped = !much;
    printf("%s hotkeys: a program that prints too much is given up\n", capped ? "ok  " : "FAIL");
    free(much);
    return !(hung && good && capped);
}
