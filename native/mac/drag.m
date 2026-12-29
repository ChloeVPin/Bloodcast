// Dragging an app or a file out of the palette: to the Trash in the Dock, to the desktop, to a folder in the Finder, or an app to
// another place in the grid of the apps. macOS carries it, and whoever it is dropped on does the work, as with an icon that comes from the Finder.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#include "drop.inc"

// What became of it, see `bloodcast_drag_end`.
enum { DRAG_NOTHING = -1, DRAG_BACK = 0, DRAG_TAKEN = 1, DRAG_TO_TRASH = 2, DRAG_PLACES = 1000 };
static int64_t g_end = DRAG_NOTHING;

// Shows where in the grid it would go.
@interface BloodcastDropMark : NSView
@end
@implementation BloodcastDropMark
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
@end

@interface BloodcastDrag : NSObject <NSDraggingSource>
@property(nonatomic) NSString *path;
@property(nonatomic) uint64_t kind; // See `drag_kind` in filing.blood.
@property(nonatomic) NSData *tiles;
@property(nonatomic) float gap, top;
@property(nonatomic) BloodcastDropMark *mark;
@end

@implementation BloodcastDrag
// The place at a point of the screen, or -1.
- (int64_t)placeAt:(NSPoint)screen {
    NSWindow *w = bloodcast_palette_window();
    if (!w.visible || !NSPointInRect(screen, w.frame)) return -1;
    const NSPoint p = [w convertPointFromScreen:screen];
    const CGFloat wide = w.frame.size.width, y = w.frame.size.height - p.y;
    // The tiles are told as they are drawn, before the window is turned round.
    const CGFloat x = bloodcast_from_right() ? wide - p.x : p.x;
    return y < self.top ? -1 : drop_slot(self.tiles.bytes, self.tiles.length / (4 * sizeof(float)), self.gap, (float)x, (float)y);
}
- (void)showMark:(int64_t)place {
    NSView *root = bloodcast_palette_window().contentView;
    if (place < 0 || !root) { self.mark.hidden = YES; return; }
    if (!self.mark) {
        self.mark = [BloodcastDropMark new];
        self.mark.wantsLayer = YES;
        self.mark.layer.backgroundColor = [NSColor colorWithWhite:1 alpha:0.85].CGColor;
        self.mark.layer.cornerRadius = 1.5;
        [root addSubview:self.mark positioned:NSWindowAbove relativeTo:nil];
    }
    const float *t = (const float *)self.tiles.bytes + place / 2 * 4;
    const CGFloat wide = root.bounds.size.width, tall = root.bounds.size.height, h = 64;
    CGFloat x = place % 2 ? t[0] + t[2] + 2 : t[0] - 2;
    if (bloodcast_from_right()) x = wide - x;
    const CGFloat y = t[1] + 9;
    self.mark.frame = NSMakeRect(x - 1.5, root.isFlipped ? y : tall - y - h, 3, h);
    self.mark.hidden = NO;
}
- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    (void)session;
    if (context == NSDraggingContextWithinApplication) return NSDragOperationNone;
    // What macOS keeps stays where it is, and can still go into the Dock. With a link allowed the Finder would only make an alias
    // of an app. Anything can be done with a file, also in other apps.
    return self.kind == 2 ? NSDragOperationEvery : self.kind == 1 ? NSDragOperationMove | NSDragOperationDelete : NSDragOperationLink | NSDragOperationGeneric;
}
- (void)draggingSession:(NSDraggingSession *)session movedToPoint:(NSPoint)screen {
    const int64_t place = [self placeAt:screen];
    [self showMark:place];
    // It only flies back when it goes nowhere.
    session.animatesToStartingPositionsOnCancelOrFail = place < 0;
}
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)screen operation:(NSDragOperation)did {
    (void)session;
    const int64_t place = [self placeAt:screen];
    [self.mark removeFromSuperview];
    self.mark = nil;
    if (did == NSDragOperationNone) {
        const NSEvent *e = NSApp.currentEvent;
        const bool given_up = e.type == NSEventTypeKeyDown && e.keyCode == 53;
        g_end = place >= 0 && !given_up ? DRAG_PLACES + place : DRAG_BACK;
        bloodcast_wake_loop();
        return;
    }
    NSString *path = self.path;
    // The Finder needs a moment, and the Trash may leave it to whoever dragged it there.
    const bool thrown = did & NSDragOperationDelete;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (thrown ? 2000 : 600) * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        g_end = thrown && [NSFileManager.defaultManager fileExistsAtPath:path] ? DRAG_TO_TRASH : DRAG_TAKEN;
        bloodcast_wake_loop();
    });
}
@end

static BloodcastDrag *g_drag;

// Starts to drag what is at `path`, for the press that came last. Its icon is `side` large, with its upper left corner at `x` and
// `y` in the window. `tiles` are the places in the grid, see `drop_slot`, below `top`. Returns 0 when the button is up already.
uint64_t bloodcast_drag_app(const uint8_t *path, size_t len, uint64_t kind, float x, float y, float side, float top, float gap, const float *tiles, size_t count) {
    @autoreleasepool {
        NSWindow *w = bloodcast_palette_window();
        NSView *root = w.contentView;
        NSEvent *press = bloodcast_last_press();
        NSString *file = bloodcast_text_of(path, len);
        if (!press || !root || !file.length || !(NSEvent.pressedMouseButtons & 1)) return 0;
        BloodcastDrag *drag = [BloodcastDrag new];
        drag.path = file;
        drag.kind = kind;
        drag.tiles = [NSData dataWithBytes:tiles length:count * sizeof(float)];
        drag.gap = gap;
        drag.top = top;
        const CGFloat left = bloodcast_from_right() ? root.bounds.size.width - x - side : x;
        NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:[NSURL fileURLWithPath:file]];
        NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:file];
        icon.size = NSMakeSize(side, side);
        [item setDraggingFrame:NSMakeRect(left, root.isFlipped ? y : root.bounds.size.height - y - side, side, side) contents:icon];
        g_drag = drag;
        g_end = DRAG_NOTHING;
        return [root beginDraggingSessionWithItems:@[item] event:press source:drag] != nil;
    }
}

// What became of it, once: -1 while it is under way, 0 when it went nowhere, 1 when somebody took it, 2 when it was dropped on the
// Trash and is still there, or from 1000 on the place in the grid, see `drop_slot`.
int64_t bloodcast_drag_end(void) {
    const int64_t end = g_end;
    if (end != DRAG_NOTHING) g_drag = nil;
    g_end = DRAG_NOTHING;
    return end;
}
