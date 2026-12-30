// The panels in which the user chooses something for the settings. A part of settings_mac.m.

// Lets the user choose an app, and tells its name as the event `skipped`.
void bloodcast_form_choose_app(void) {
    if (!g_settings) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedContentTypes = @[UTTypeApplicationBundle];
    p.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    p.prompt = W(@"Add");
    p.message = W(@"Choose an app whose copies Bloodcast should never keep.");
    [p beginSheetModalForWindow:g_settings.window completionHandler:^(NSModalResponse r) {
        NSString *path = r == NSModalResponseOK ? p.URL.path : nil;
        NSString *name = path ? [NSFileManager.defaultManager displayNameAtPath:path] : @"";
        // Finder can be set to show the ending.
        if (path) tell(@"skipped", [name.pathExtension isEqualToString:@"app"] ? name.stringByDeletingPathExtension : name);
    }];
}

// The same for a folder whose files are never shown, as `leave_out`.
void bloodcast_form_choose_folder(void) {
    if (!g_settings) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.canChooseFiles = NO;
    p.canChooseDirectories = YES;
    p.prompt = W(@"Add");
    [p beginSheetModalForWindow:g_settings.window completionHandler:^(NSModalResponse r) { if (r == NSModalResponseOK && p.URL.path) tell(@"leave_out", p.URL.path); }];
}

void bloodcast_form_choose_export(void) {
    if (!g_settings) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedContentTypes = @[UTTypeJSON];
    p.prompt = W(@"Preview");
    p.message = W(@"Choose a .json export of snippets or quicklinks");
    [p beginSheetModalForWindow:g_settings.window completionHandler:^(NSModalResponse r) {
        if (r == NSModalResponseOK && p.URL.path) tell(@"import_file", p.URL.path);
    }];
}
