// Checks the Mac side without touching the pointer: drops go through a private pasteboard.
// clang -fobjc-arc native/tests/bridge.m -framework ... ; see scripts/test.sh
#include "../dropula.m"

@interface FakeDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@property id draggingSource;
@property NSDragOperation draggingSourceOperationMask;
@end
@implementation FakeDrag
@end

static int g_bad;
#define CHECK(c) do { if (!(c)) { g_bad++; fprintf(stderr, "FAILED line %d: %s\n", __LINE__, #c); } } while (0)

static NSArray<NSArray<NSString *> *> *taken(void) {
    NSMutableArray *all = [NSMutableArray array];
    for (NSData *d in g_events) [all addObject:[[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\0"]];
    [g_events removeAllObjects];
    return all;
}
static void draw(NSArray *paths) { NSData *d = [[paths componentsJoinedByString:@"\0"] dataUsingEncoding:NSUTF8StringEncoding]; dropula_draw(d.bytes, d.length); }
static void spin(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSEvent *mouse(NSEventType type, NSPoint at) {
    return [NSEvent mouseEventWithType:type location:at modifierFlags:0 timestamp:0 windowNumber:g_panel.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
}
static void picture(NSString *out) {
    NSView *v = g_panel.contentView;
    NSBitmapImageRep *r = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
    [v displayIfNeeded];
    [CATransaction flush];
    NSGraphicsContext *c = [NSGraphicsContext graphicsContextWithBitmapImageRep:r];
    if (v.layer.contentsAreFlipped) { CGContextTranslateCTM(c.CGContext, 0, NSHeight(v.bounds)); CGContextScaleCTM(c.CGContext, 1, -1); }
    [v.layer renderInContext:c.CGContext];
    [[r representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:out atomically:YES];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *dir = @(argc > 1 ? argv[1] : "/tmp");
        dropula_start();
        taken();
        CHECK(!g_panel);
        dropula_show();
        DropRoot *root = g_root;
        NSFileManager *fm = NSFileManager.defaultManager;
        NSMutableArray *paths = [NSMutableArray array];
        for (NSString *n in @[ @"nota è.txt", @"riga\nstrana.txt", @"tre.txt", @"quattro con un nome lungo.txt" ]) {
            NSString *p = [dir stringByAppendingPathComponent:n];
            [@"ciao" writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
            [paths addObject:p];
        }
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        FakeDrag *drag = [FakeDrag new];
        drag.draggingPasteboard = pb;
        id<NSDraggingInfo> info = (id)drag;

        // Files.
        [pb writeObjects:@[ [NSURL fileURLWithPath:paths[0]], [NSURL fileURLWithPath:paths[1]] ]];
        drag.draggingSourceOperationMask = NSDragOperationCopy | NSDragOperationMove;
        CHECK([root draggingEntered:info] == NSDragOperationCopy);
        drag.draggingSourceOperationMask = NSDragOperationLink;
        CHECK([root draggingUpdated:info] == NSDragOperationLink);
        drag.draggingSource = root;
        CHECK([root draggingEntered:info] == NSDragOperationNone);
        drag.draggingSource = nil;
        CHECK([root performDragOperation:info]);
        NSArray *got = taken();
        CHECK(got.count == 2 && [got[0][0] isEqual:@"add"] && [fm fileExistsAtPath:got[0][1]] && [fm fileExistsAtPath:got[1][1]]);

        // A picture that is not a file yet.
        NSImage *red = [NSImage imageWithSize:NSMakeSize(40, 20) flipped:NO drawingHandler:^BOOL(NSRect r) { [NSColor.redColor set]; NSRectFill(r); return YES; }];
        [pb clearContents];
        [pb setData:red.TIFFRepresentation forType:NSPasteboardTypeTIFF];
        CHECK([root performDragOperation:info]);
        got = taken();
        NSString *image = got.count == 1 ? got[0][1] : nil;
        CHECK(image && [[NSImage alloc] initWithContentsOfFile:image]);

        // Text is not a file.
        [pb clearContents];
        [pb setString:@"ciao" forType:NSPasteboardTypeString];
        CHECK(![root performDragOperation:info]);

        draw(@[]);
        picture([dir stringByAppendingPathComponent:@"empty.png"]);
        [root glow:YES];
        picture([dir stringByAppendingPathComponent:@"near.png"]);
        [root glow:NO];
        draw(@[ paths[0] ]);
        spin(1);
        picture([dir stringByAppendingPathComponent:@"one.png"]);
        if (image) [paths addObject:image];
        draw(paths);
        spin(2);
        picture([dir stringByAppendingPathComponent:@"many.png"]);
        CGFloat top = NSMaxY(g_panel.frame);
        NSMutableArray *lots = paths.mutableCopy;
        for (int i = 0; i < 20; i++) [lots addObject:[NSString stringWithFormat:@"/none/%d.txt", i]];
        draw(lots);
        spin(0.5);
        CHECK(NSMaxY(g_panel.frame) == top);
        CHECK(g_tiles.count == lots.count);
        picture([dir stringByAppendingPathComponent:@"lots.png"]);

        // A renamed file is still found; a deleted one leaves the shelf.
        draw(paths);
        taken();
        NSString *moved = [dir stringByAppendingPathComponent:@"rinominato.txt"];
        [fm removeItemAtPath:moved error:nil];
        [fm moveItemAtPath:paths[2] toPath:moved error:nil];
        CHECK([where_is(paths[2]).path.lastPathComponent isEqual:@"rinominato.txt"]);
        [fm removeItemAtPath:paths[3] error:nil];
        CHECK(urls_of(paths).count == paths.count - 1);
        got = taken();
        CHECK(got.count == 1 && [got[0][0] isEqual:@"remove"] && [got[0][1] isEqual:paths[3]]);

        // Dragging out only ever copies.
        DropGrip *grip = [DropGrip new];
        CHECK([grip draggingSession:(id)NSNull.null sourceOperationMaskForDraggingContext:NSDraggingContextOutsideApplication] == NSDragOperationCopy);

        // The cross takes one file off, with the clicks a window that never has the keyboard gets.
        draw(@[ paths[0], paths[1] ]);
        spin(0.5);
        taken();
        DropTile *tile = g_tiles[paths[0]];
        NSPoint on = [tile convertPoint:NSMakePoint(TILE_W - 12, 12) toView:nil];
        CHECK([g_panel.contentView.superview hitTest:on] == tile && [tile acceptsFirstMouse:nil]);
        [tile mouseDown:mouse(NSEventTypeLeftMouseDown, on)];
        [tile mouseUp:mouse(NSEventTypeLeftMouseUp, on)];
        got = taken();
        CHECK(got.count == 1 && [got[0][0] isEqual:@"remove"] && [got[0][1] isEqual:paths[0]]);
        draw(@[ paths[1] ]);
        spin(0.4);
        CHECK(g_tiles.count == 1 && ((NSView *)g_scroll.documentView).subviews.count == 1);

        // Closing frees the window, unless it is called back meanwhile.
        CHECK(g_panel.visible);
        dropula_hide();
        dropula_show();
        spin(0.4);
        CHECK(g_panel.visible);
        dropula_hide();
        spin(0.4);
        CHECK(!g_panel);
        if (image) [fm removeItemAtPath:image.stringByDeletingLastPathComponent error:nil];
        puts(g_bad ? "bridge: FAILED" : "bridge: ok");
    }
    return g_bad != 0;
}
