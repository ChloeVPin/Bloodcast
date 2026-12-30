// Checks which files are nobody's, and so stay out of Files.
#include "../../native/mac/files_mac.m"

int main(void) {
    @autoreleasepool {
        NSString *home = NSHomeDirectory();
        int bad = 0;
        struct { NSString *path; bool clutter; } all[] = {
            // A folder that someone calls Library is theirs.
            { [home stringByAppendingString:@"/Documents/Library/Books/one.txt"], false }, { @"/Users/other/Documents/Library/one.txt", false }, { @"/Volumes/Disk/Library/one.txt", false },
            { [home stringByAppendingString:@"/Library"], false }, { @"/Users/Shared/one/Library/two.txt", false },
            { [home stringByAppendingString:@"/Library/Caches/one.txt"], true }, { @"/Users/other/Library/Mail/one.txt", true }, { @"/Library/Fonts/one.ttf", true }, { @"/System/Library/one.txt", true },
            { @"/System/Volumes/Data/Users/other/Library/Mail/one.txt", true }, { @"/System/Volumes/Data/Library/Fonts/one.ttf", true }, { @"/System/Volumes/Data/Users/other/Documents/Library/one.txt", false },
            { [home stringByAppendingString:@"/Library/Mobile Documents/com~apple~CloudDocs/one.txt"], false }, { [home stringByAppendingString:@"/Library/CloudStorage/Drive/one.txt"], false },
            { [home stringByAppendingString:@"/Code/node_modules/one.js"], true }, { [home stringByAppendingString:@"/.config/one"], true }, { @"/Applications/One.app/Contents/one", true },
        };
        for (size_t i = 0; i < sizeof all / sizeof *all; i++) if (is_clutter(all[i].path) != all[i].clutter) printf("FAIL  files: %s is %s\n", all[i].path.UTF8String, all[i].clutter ? "clutter" : "somebody's"), bad = 1;
        NSArray<NSString *> *places = @[@"home", @"/Users/one/Code", @"/Users/one/Old"];
        if (!is_left_out(@"/Users/one/Code/a/b.txt", places) || !is_left_out(@"/Users/one/Old", places) || !is_left_out(@"/System/Volumes/Data/Users/one/Code/b.txt", places) || is_left_out(@"/Users/one/Codes/a.txt", places) || is_left_out(@"/Users/one/Documents/Code/a.txt", places) || is_left_out(@"home/a.txt", places)) puts("FAIL  files: what is left out"), bad = 1;
        if (!bad) puts("ok    files");
        return bad;
    }
}
