// The Mac side of Dropula: the floating panel, files dropped on it and dragged out of it.
// It decides nothing: what happened goes to Blood as events, and Blood says what to draw.

#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <ServiceManagement/ServiceManagement.h>
#import <QuartzCore/QuartzCore.h>
#import <malloc/malloc.h>
#import "ink.h"

static const CGFloat WIDTH = 268, HEAD = 40, TILE_W = 80, TILE_H = 92, SIDE = 14, FOOT = 50, BARE = 118;
static const NSUInteger COLUMNS = 3, ROWS = 3;

static NSMutableArray<NSData *> *g_events;
static NSArray<NSString *> *g_files;
static NSMutableDictionary<NSString *, NSURL *> *g_refs;    // follow a file that is renamed or moved
static NSMutableDictionary<NSString *, id> *g_images;    // CGImage, no bigger than it is shown
static NSMutableDictionary<NSString *, id> *g_ext_icons; // shared fallback icon per file extension
static NSPanel *g_panel;
static NSStatusItem *g_status;
static BOOL g_own;    // the drag under way started on the shelf

static NSString *T(NSString *it, NSString *en) {
    static BOOL is_it;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ is_it = [NSLocale.preferredLanguages.firstObject hasPrefix:@"it"]; });
    return is_it ? it : en;
}

// ---------------------------------------------------------------- events

static void push(NSArray<NSString *> *parts) {
    [g_events addObject:[[parts componentsJoinedByString:@"\0"] dataUsingEncoding:NSUTF8StringEncoding]];
    // Wakes dropula_next, which may be waiting for the window server.
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0
                                    windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}

size_t dropula_next(uint8_t *out, size_t room) {
    for (;;) {
        @autoreleasepool {
            if (g_events.count) {
                NSData *d = g_events.firstObject;
                [g_events removeObjectAtIndex:0];
                if (d.length > room) continue;
                memcpy(out, d.bytes, d.length);
                return d.length;
            }
            NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture inMode:NSDefaultRunLoopMode dequeue:YES];
            if (e) [NSApp sendEvent:e];
        }
    }
}

// ---------------------------------------------------------------- files

/// Where the file is now, or nil when it is gone.
static NSURL *where_is(NSString *path) {
    NSURL *now = g_refs[path].filePathURL ?: [NSURL fileURLWithPath:path];
    return [now checkResourceIsReachableAndReturnError:nil] ? now : nil;
}

static NSArray<NSURL *> *urls_of(NSArray<NSString *> *paths) {
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *p in paths) {
        NSURL *u = where_is(p);
        if (u) [urls addObject:u]; else push(@[ @"remove", p ]);
    }
    if (!urls.count) NSBeep();
    return urls;
}

/// An icon at the size it is shown: the original carries every size up to 1024.
static id small(NSImage *image) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, 112, 112, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    [image drawInRect:NSMakeRect(0, 0, 112, 112)];
    [NSGraphicsContext restoreGraphicsState];
    id out = (__bridge_transfer id)CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return out;
}

static void copy_files(NSArray<NSString *> *paths) {
    NSArray *urls = urls_of(paths);
    if (!urls.count) return;
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard writeObjects:urls];
}

static NSURL *received_dir(void) {
    NSURL *base = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [base URLByAppendingPathComponent:@"Dropula/Received"];
}

/// A new folder for a file that exists nowhere else yet, such as a picture dragged from a web page.
static NSURL *fresh_dir(void) {
    NSURL *dir = [received_dir() URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    return [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil] ? dir : nil;
}

/// Only the folders fresh_dir made, once they are a week old.
static void forget_old_received(void) {
    for (NSURL *dir in [NSFileManager.defaultManager contentsOfDirectoryAtURL:received_dir() includingPropertiesForKeys:@[ NSURLContentModificationDateKey ] options:0 error:nil]) {
        NSDate *when = nil;
        [dir getResourceValue:&when forKey:NSURLContentModificationDateKey error:nil];
        if ([[NSUUID alloc] initWithUUIDString:dir.lastPathComponent] && when && when.timeIntervalSinceNow < -7 * 86400)
            [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
    }
}

static NSArray<NSPasteboardType> *wanted_types(void) {
    static NSArray<NSPasteboardType> *types;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        types = [@[ NSPasteboardTypeFileURL, @"NSFilenamesPboardType", NSPasteboardTypePNG, NSPasteboardTypeTIFF ]
            arrayByAddingObjectsFromArray:NSFilePromiseReceiver.readableDraggedTypes];
    });
    return types;
}

static BOOL take_drop(NSPasteboard *pb) {
    NSArray<NSURL *> *urls = [pb readObjectsForClasses:@[ NSURL.class ] options:@{ NSPasteboardURLReadingFileURLsOnlyKey : @YES }];
    if (urls.count) {
        for (NSURL *u in urls) push(@[ @"add", u.filePathURL.path ]);
        return YES;
    }
    NSArray<NSFilePromiseReceiver *> *promises = [pb readObjectsForClasses:@[ NSFilePromiseReceiver.class ] options:nil];
    if (promises.count) {
        NSURL *dir = fresh_dir();
        if (!dir) return NO;
        push(@[ @"promise" ]);
        for (NSFilePromiseReceiver *p in promises)
            [p receivePromisedFilesAtDestination:dir options:@{} operationQueue:NSOperationQueue.mainQueue reader:^(NSURL *u, NSError *error) {
                if (error) NSBeep(); else push(@[ @"add", u.path ]);
            }];
        return YES;
    }
    NSData *png = [pb dataForType:NSPasteboardTypePNG];
    if (!png) {
        NSData *tiff = [pb dataForType:NSPasteboardTypeTIFF];
        if (tiff) png = [[NSBitmapImageRep imageRepWithData:tiff] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    }
    NSURL *file = png ? [fresh_dir() URLByAppendingPathComponent:T(@"Immagine.png", @"Image.png")] : nil;
    if (!file || ![png writeToURL:file atomically:YES]) return NO;
    push(@[ @"add", file.path ]);
    return YES;
}

// ---------------------------------------------------------------- motion

static BOOL still(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

/// Scaled and turned about a point of the layer, wherever AppKit put its anchor.
static CATransform3D about(CALayer *l, NSPoint p, CGFloat scale, CGFloat turn) {
    CGFloat x = p.x - l.anchorPoint.x * NSWidth(l.bounds), y = p.y - l.anchorPoint.y * NSHeight(l.bounds);
    CATransform3D t = CATransform3DMakeTranslation(x, y, 0);
    t = CATransform3DRotate(CATransform3DScale(t, scale, scale, 1), turn, 0, 0, 1);
    return CATransform3DTranslate(t, -x, -y, 0);
}
static NSPoint middle(CALayer *l) { return NSMakePoint(NSMidX(l.bounds), NSMidY(l.bounds)); }

static void spring(CALayer *l, CATransform3D from, double bounce, double delay) {
    if (still()) return;
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"transform"];
    a.fromValue = [NSValue valueWithCATransform3D:from];
    a.stiffness = 420;
    a.damping = bounce;
    a.duration = MIN(a.settlingDuration, 0.7);
    a.beginTime = [l convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    a.fillMode = kCAFillModeBackwards;
    [l addAnimation:a forKey:@"spring"];
}

static void fade(CALayer *l, CGFloat from, CGFloat to, double seconds, double delay) {
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @(from);
    a.toValue = @(to);
    a.duration = seconds;
    a.beginTime = [l convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    a.fillMode = kCAFillModeBoth;
    a.removedOnCompletion = to == 1;
    [l addAnimation:a forKey:@"fade"];
}

static void shape_path(CAShapeLayer *l, NSBezierPath *p) { l.path = p.CGPath; }

static CAShapeLayer *shape_layer(NSBezierPath *p, NSColor *fill) {
    CAShapeLayer *l = [CAShapeLayer layer];
    l.contentsScale = 2;
    l.fillColor = fill.CGColor;
    if (p) shape_path(l, p);
    return l;
}

/// A few drops that fly off `at` and are gone in half a second.
static void splash(CALayer *in, NSPoint at) {
    if (still()) return;
    for (int i = 0; i < 9; i++) {
        double turn = 2 * M_PI * i / 9 + ink_hash(i, 3) * 0.4, far = 34 + 14 * ink_hash(i, 9), r = 2.6 + 1.3 * ink_hash(i, 5);
        CAShapeLayer *drop = shape_layer([NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-r, -r, 2 * r, 2 * r)], ink_color(INK_BLOOD, 1));
        drop.position = at;
        drop.zPosition = 10;
        drop.opacity = 0;
        [in addSublayer:drop];
        CABasicAnimation *fly = [CABasicAnimation animationWithKeyPath:@"position"], *dry = [CABasicAnimation animationWithKeyPath:@"opacity"], *shrink = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        fly.toValue = [NSValue valueWithPoint:NSMakePoint(at.x + cos(turn) * far, at.y + sin(turn) * far)];
        dry.fromValue = @1; dry.toValue = @0;
        shrink.toValue = @0.3;
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = @[ fly, dry, shrink ];
        g.duration = 0.45;
        g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{ [drop removeFromSuperlayer]; }];
        [drop addAnimation:g forKey:nil];
        [CATransaction commit];
    }
}

// ---------------------------------------------------------------- the parts of the shelf

/// Follows the pointer in and out, and presses down under it.
@interface DropView : NSView
@property (nonatomic) BOOL hovered;
@end

@implementation DropView
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    self.wantsLayer = YES;
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}
- (BOOL)isFlipped { return YES; }
// The shelf never has the keyboard, so every click on it is a first click.
- (BOOL)acceptsFirstMouse:(NSEvent *)e { (void)e; return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)mouseEntered:(NSEvent *)e { (void)e; self.hovered = YES; }
- (void)mouseExited:(NSEvent *)e { (void)e; self.hovered = NO; }
/// Something may have moved under a pointer that did not.
- (void)look { self.hovered = self.window && NSPointInRect([self convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil], self.visibleRect); }
@end

/// The cross and the two sheets in the corners, drawn by hand.
@interface DropButton : DropView
@property (copy) void (^act)(void);
@property CAShapeLayer *mark;
@end

@implementation DropButton
- (void)setHovered:(BOOL)on { super.hovered = on; self.mark.strokeColor = ink_color(on ? INK_BLOOD : INK_BONE, on ? 1 : 0.75).CGColor; }
- (void)mouseDown:(NSEvent *)e { (void)e; self.mark.transform = CATransform3DMakeScale(0.8, 0.8, 1); }
- (void)mouseUp:(NSEvent *)e {
    self.mark.transform = CATransform3DIdentity;
    spring(self.mark, CATransform3DMakeScale(0.8, 0.8, 1), 14, 0);
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) self.act();
}
- (BOOL)accessibilityPerformPress { self.act(); return YES; }
@end

static DropButton *button(NSBezierPath *path, NSString *about, NSRect frame, void (^act)(void)) {
    DropButton *b = [[DropButton alloc] initWithFrame:frame];
    b.act = act;
    b.mark = shape_layer(path, NSColor.clearColor);
    b.mark.lineWidth = 1.7;
    b.mark.lineCap = kCALineCapRound;
    b.mark.position = NSMakePoint(NSWidth(frame) / 2, NSHeight(frame) / 2);
    [b.layer addSublayer:b.mark];
    b.hovered = NO;
    b.toolTip = about;
    b.accessibilityElement = YES;
    b.accessibilityRole = NSAccessibilityButtonRole;
    b.accessibilityLabel = about;
    return b;
}

static NSBezierPath *cross_path(CGFloat r) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(-r, -r)]; [p lineToPoint:NSMakePoint(r, r)];
    [p moveToPoint:NSMakePoint(-r, r)]; [p lineToPoint:NSMakePoint(r, -r)];
    return p;
}

static NSBezierPath *sheets_path(void) {
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(-2, -2.5, 8, 9) xRadius:1.5 yRadius:1.5];
    [p moveToPoint:NSMakePoint(-2.5, 3)]; [p lineToPoint:NSMakePoint(-6, 3)]; [p lineToPoint:NSMakePoint(-6, -6)]; [p lineToPoint:NSMakePoint(2, -6)]; [p lineToPoint:NSMakePoint(2, -3)];
    return p;
}

/// Capitals printed in black on a red stamp, as in Chouse's ring.
@interface DropStamp : NSView
@property (nonatomic, copy) NSString *text;
@property CGFloat size;
@property uint64_t seed;
@property CAShapeLayer *bg;
@property CATextLayer *label;
@end

@implementation DropStamp
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    self.wantsLayer = YES;
    _bg = shape_layer(nil, ink_color(INK_BLOOD, 1));
    [self.layer addSublayer:_bg];
    _label = [CATextLayer layer];
    _label.contentsScale = 2;
    _label.alignmentMode = kCAAlignmentCenter;
    _label.foregroundColor = ink_color(INK_PAPER, 1).CGColor;
    [self.layer addSublayer:_label];
    return self;
}
- (void)layout {
    [super layout];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bg.frame = self.bounds;
    shape_path(self.bg, inked([NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 2, 2)], 1.8, 1, self.seed));
    CGFloat lh = ceil(self.size * 1.25);
    self.label.frame = NSMakeRect(0, floor((NSHeight(self.bounds) - lh) / 2), NSWidth(self.bounds), lh);
    [CATransaction commit];
}
/// Prints something else, as wide as it needs, about the same middle.
- (void)print:(NSString *)text {
    text = text.localizedUppercaseString;
    if ([text isEqual:self.text]) return;
    BOOL first = !self.text;
    self.text = text;
    self.accessibilityLabel = text;
    NSFont *font = [NSFont monospacedSystemFontOfSize:self.size weight:NSFontWeightBold];
    self.label.font = (__bridge CFTypeRef)font;
    self.label.fontSize = self.size;
    self.label.string = text;
    CGFloat w = ceil(text.length * self.size * 0.62) + 20;
    self.frame = NSMakeRect(round(NSMidX(self.frame) - w / 2), NSMinY(self.frame), w, NSHeight(self.frame));
    self.needsLayout = YES;
    if (!first) [self thump];
}
- (void)thump { spring(self.layer, about(self.layer, middle(self.layer), 1.3, -0.07), 17, 0); }
@end

static DropStamp *stamp(NSRect frame, CGFloat size, uint64_t seed) {
    DropStamp *v = [[DropStamp alloc] initWithFrame:frame];
    v.size = size;
    v.seed = seed;
    v.accessibilityElement = YES;
    v.accessibilityRole = NSAccessibilityStaticTextRole;
    return v;
}

/// The Count, waiting: a drop with a little blood in it that fills up when a file comes near.
@interface DropMark : NSView
@property CAShapeLayer *blood, *line, *fangs;
@end

@implementation DropMark
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    self.wantsLayer = YES;
    NSPoint c = NSMakePoint(NSWidth(f) / 2, 21);
    NSBezierPath *drop = inked(ink_drop(c, 17), 1.4, 1, 11);
    CALayer *inside = [CALayer layer];
    inside.frame = self.bounds;
    inside.mask = shape_layer(drop, NSColor.blackColor);
    // A wave on top, so that the level is not a ruler.
    NSBezierPath *pool = [NSBezierPath bezierPathWithRect:NSMakeRect(0, -70, NSWidth(f), 70)];
    [pool moveToPoint:NSMakePoint(0, 0)];
    [pool curveToPoint:NSMakePoint(NSWidth(f), 0) controlPoint1:NSMakePoint(NSWidth(f) * 0.4, 5) controlPoint2:NSMakePoint(NSWidth(f) * 0.6, -5)];
    _blood = shape_layer(pool, ink_color(INK_BLOOD, 1));
    _blood.position = NSMakePoint(0, 14);
    [inside addSublayer:_blood];
    [self.layer addSublayer:inside];
    _line = shape_layer(drop, NSColor.clearColor);
    _line.lineWidth = 2.4;
    _line.strokeColor = ink_color(INK_BONE, 1).CGColor;
    [self.layer addSublayer:_line];
    _fangs = shape_layer(ink_fangs(NSMakePoint(c.x, c.y + 3), 15), ink_color(INK_BONE, 1));
    [self.layer addSublayer:_fangs];
    return self;
}
- (void)thirst:(BOOL)on {
    [CATransaction begin];
    [CATransaction setAnimationDuration:still() ? 0 : 0.28];
    self.blood.position = NSMakePoint(0, on ? 60 : 14);
    self.line.strokeColor = ink_color(on ? INK_BLOOD : INK_BONE, 1).CGColor;
    self.fangs.fillColor = ink_color(on ? INK_PAPER : INK_BONE, 1).CGColor;
    [CATransaction commit];
    if (on) spring(self.layer, about(self.layer, middle(self.layer), 0.88, 0), 9, 0);
}
/// It was just shaken awake.
- (void)swing {
    if (still()) return;
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    NSMutableArray *turns = [NSMutableArray array];
    for (NSNumber *t in @[ @0, @0.30, @-0.24, @0.16, @-0.09, @0.04, @0 ])
        [turns addObject:[NSValue valueWithCATransform3D:about(self.layer, NSMakePoint(NSMidX(self.layer.bounds), 52), 1, t.doubleValue)]];
    a.values = turns;
    a.duration = 0.75;
    a.calculationMode = kCAAnimationCubic;
    [self.layer addAnimation:a forKey:@"swing"];
}
@end

/// The sheet of black paper. It takes the drops for everything on it, and its edge bleeds while one is near.
@interface DropRoot : NSView
@property (nonatomic) BOOL thirsty;
@property DropMark *mark;
@property CAShapeLayer *paper;
@property NSSize lastSize;
@end

@implementation DropRoot
- (BOOL)isFlipped { return YES; }
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    self.wantsLayer = YES;
    _paper = shape_layer(nil, ink_color(INK_PAPER, 0.97));
    _paper.lineWidth = 2.5;
    _paper.strokeColor = nil;
    [self.layer addSublayer:_paper];
    return self;
}
- (void)layout {
    [super layout];
    if (NSEqualSizes(self.bounds.size, self.lastSize)) return;
    self.lastSize = self.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.paper.frame = self.bounds;
    shape_path(self.paper, inked([NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 4, 4) xRadius:16 yRadius:16], 3, 1, 5));
    [CATransaction commit];
}
- (void)glow:(BOOL)on {
    if (on == self.thirsty) return;
    self.thirsty = on;
    self.paper.strokeColor = on ? ink_color(INK_BLOOD, 1).CGColor : nil;
    [self.mark thirst:on];
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
    // Nothing to do with a file that comes from the shelf itself.
    if (info.draggingSource) return NSDragOperationNone;
    [self glow:YES];
    return [self draggingUpdated:info];
}
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {
    if (info.draggingSource) return NSDragOperationNone;
    // Copy when the other app allows it, or whatever it does allow: only the path is kept anyway.
    NSDragOperation can = info.draggingSourceOperationMask;
    for (NSNumber *op in @[ @(NSDragOperationCopy), @(NSDragOperationGeneric), @(NSDragOperationLink) ])
        if (can & op.unsignedIntegerValue) return op.unsignedIntegerValue;
    return NSDragOperationNone;
}
- (void)draggingExited:(id<NSDraggingInfo>)info { (void)info; [self glow:NO]; }
- (void)draggingEnded:(id<NSDraggingInfo>)info { (void)info; [self glow:NO]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)info { [self glow:NO]; return take_drop(info.draggingPasteboard); }
@end

/// Something you can drag files out of: one tile, or the strip that carries them all.
@interface DropGrip : DropView <NSDraggingSource>
@property (copy) NSArray<NSString *> *paths;
@property NSPoint pressed;
@property BOOL dragging;
@end

@implementation DropGrip
- (NSView *)hitTest:(NSPoint)p { return [super hitTest:p] ? self : nil; }
/// Always a copy: the original stays where it is, even on the same disk.
- (NSDragOperation)draggingSession:(NSDraggingSession *)s sourceOperationMaskForDraggingContext:(NSDraggingContext)c {
    (void)s;
    return c == NSDraggingContextOutsideApplication ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)ignoreModifierKeysForDraggingSession:(NSDraggingSession *)s { (void)s; return YES; }
- (void)draggingSession:(NSDraggingSession *)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o {
    (void)s; (void)p;
    g_own = NO;
    [self press:NO];
    if (o != NSDragOperationNone) splash(self.layer, middle(self.layer));
    [self look];
}
- (void)press:(BOOL)on {
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.12];
    self.layer.opacity = on ? 0.6 : 1;
    [CATransaction commit];
}
- (void)mouseDown:(NSEvent *)e {
    self.pressed = e.locationInWindow;
    self.dragging = NO;
    [self press:YES];
}
- (void)mouseUp:(NSEvent *)e {
    [self press:NO];
    if (e.clickCount != 2 || self.paths.count != 1) return;
    NSURL *u = urls_of(self.paths).firstObject;
    if (u) [NSWorkspace.sharedWorkspace openURL:u];
}
- (void)mouseDragged:(NSEvent *)e {
    if (self.dragging || hypot(e.locationInWindow.x - self.pressed.x, e.locationInWindow.y - self.pressed.y) < 4) return;
    self.dragging = YES;
    NSPoint at = [self convertPoint:e.locationInWindow fromView:nil];
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *path in self.paths) {
        NSURL *u = urls_of(@[ path ]).firstObject;
        if (!u) continue;
        NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:u];
        CGFloat off = MIN(items.count, 4) * 5;
        id kept = g_images[path];
        NSImage *image = kept ? [[NSImage alloc] initWithCGImage:(__bridge CGImageRef)kept size:NSZeroSize] : [NSWorkspace.sharedWorkspace iconForFile:u.path];
        NSSize s = image.size;
        CGFloat k = 56 / MAX(MAX(s.width, s.height), 1);
        [item setDraggingFrame:NSMakeRect(at.x - s.width * k / 2 + off, at.y - s.height * k / 2 + off, s.width * k, s.height * k) contents:image];
        [items addObject:item];
    }
    if (!items.count) { [self press:NO]; return; }
    g_own = YES;
    [self beginDraggingSessionWithItems:items event:e source:self];
}
- (NSMenu *)menuForEvent:(NSEvent *)e {
    (void)e;
    NSMenu *m = [[NSMenu alloc] init];
    [m addItemWithTitle:T(@"Copia", @"Copy") action:@selector(copyFiles:) keyEquivalent:@""];
    [m addItemWithTitle:T(@"Mostra nel Finder", @"Show in Finder") action:@selector(reveal:) keyEquivalent:@""];
    if (self.paths.count == 1) [m addItemWithTitle:T(@"Togli dalla mensola", @"Take off the shelf") action:@selector(takeOff:) keyEquivalent:@""];
    for (NSMenuItem *i in m.itemArray) i.target = self;
    return m;
}
- (void)copyFiles:(id)sender { (void)sender; copy_files(self.paths); }
- (void)reveal:(id)sender {
    (void)sender;
    NSArray *urls = urls_of(self.paths);
    if (urls.count) [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:urls];
}
- (void)takeOff:(id)sender { (void)sender; push(@[ @"remove", self.paths[0] ]); }
@end

/// The strip under the files.
@interface DropAll : DropGrip
@property DropStamp *strip;
@end
@implementation DropAll
- (void)setHovered:(BOOL)on {
    if (on && !self.hovered) spring(self.strip.layer, about(self.strip.layer, middle(self.strip.layer), 0.96, 0), 10, 0);
    super.hovered = on;
}
@end

/// One file: its preview and its name, with a cross while the pointer is on it.
@interface DropTile : DropGrip
@property CALayer *picture;
@property CAShapeLayer *cross;
@property BOOL crossing;
@end

/// Where a click takes the file off: more than the cross it shows.
static const NSRect CROSS = { { TILE_W - 30, 0 }, { 30, 30 } };

@implementation DropTile
- (instancetype)initWithFrame:(NSRect)frame path:(NSString *)path {
    self = [super initWithFrame:frame];
    self.paths = @[ path ];
    self.layer.cornerRadius = 5;
    self.toolTip = path.lastPathComponent;
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityImageRole;
    self.accessibilityLabel = path.lastPathComponent;
    self.accessibilityCustomActions = @[ [[NSAccessibilityCustomAction alloc] initWithName:T(@"Togli dalla mensola", @"Take off the shelf") target:self selector:@selector(takeOffNow)] ];
    _picture = [CALayer layer];
    _picture.frame = NSMakeRect(12, 8, TILE_W - 24, 56);
    _picture.contentsGravity = kCAGravityResizeAspect;
    _picture.contentsScale = 2;
    [self.layer addSublayer:_picture];
    CATextLayer *name = [CATextLayer layer];
    name.frame = NSMakeRect(3, 68, TILE_W - 6, 16);
    name.contentsScale = 2;
    name.font = (__bridge CFTypeRef)[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    name.fontSize = 11;
    name.foregroundColor = ink_color(INK_BONE, 1).CGColor;
    name.alignmentMode = kCAAlignmentCenter;
    name.truncationMode = kCATruncationMiddle;
    name.string = [NSFileManager.defaultManager displayNameAtPath:path];
    [self.layer addSublayer:name];
    _cross = shape_layer([NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-8.5, -8.5, 17, 17)], ink_color(INK_BLOOD, 1));
    CAShapeLayer *x = shape_layer(cross_path(3), NSColor.clearColor);
    x.strokeColor = ink_color(INK_PAPER, 1).CGColor;
    x.lineWidth = 2;
    x.lineCap = kCALineCapRound;
    [_cross addSublayer:x];
    _cross.position = NSMakePoint(TILE_W - 12, 12);
    _cross.zPosition = 5;
    _cross.opacity = 0;
    [self.layer addSublayer:_cross];
    if (!g_images[path]) {
        BOOL isDir = NO;
        [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDir];
        NSString *key = isDir ? @"__dir__" : (path.pathExtension.lowercaseString ?: @"");
        id icon = key.length ? g_ext_icons[key] : nil;
        if (!icon) {
            icon = small([NSWorkspace.sharedWorkspace iconForFile:path]);
            if (key.length && icon && ![key isEqual:@"app"] && ![key isEqual:@"icns"]) g_ext_icons[key] = icon;
        }
        g_images[path] = icon;
        if (!isDir) [self preview:path];
    }
    _picture.contents = g_images[path];
    return self;
}
- (void)preview:(NSString *)path {
    __weak DropTile *me = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
            if (!src) return;
            NSDictionary *opts = @{
                (id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
                (id)kCGImageSourceThumbnailMaxPixelSize : @112,
                (id)kCGImageSourceCreateThumbnailWithTransform : @YES,
                (id)kCGImageSourceShouldCacheImmediately : @YES
            };
            CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
            CFRelease(src);
            if (!thumb) return;
            id image = (__bridge_transfer id)thumb;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!g_images[path]) return;
                g_images[path] = image;
                me.picture.contents = image;
            });
        }
    });
}
- (void)setHovered:(BOOL)on {
    if (on == self.hovered) return;
    super.hovered = on;
    [CATransaction begin];
    [CATransaction setAnimationDuration:still() ? 0 : 0.14];
    self.layer.backgroundColor = on ? ink_color(INK_BONE, 0.11).CGColor : nil;
    self.picture.transform = on ? CATransform3DMakeScale(1.07, 1.07, 1) : CATransform3DIdentity;
    self.cross.opacity = on;
    [CATransaction commit];
    if (on) spring(self.cross, CATransform3DMakeScale(0.2, 0.2, 1), 15, 0);
}
- (void)mouseDown:(NSEvent *)e {
    self.crossing = NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], CROSS);
    if (self.crossing) self.cross.transform = CATransform3DMakeScale(0.8, 0.8, 1); else [super mouseDown:e];
}
- (void)mouseDragged:(NSEvent *)e { if (!self.crossing) [super mouseDragged:e]; }
- (void)mouseUp:(NSEvent *)e {
    if (!self.crossing) { [super mouseUp:e]; return; }
    self.crossing = NO;
    self.cross.transform = CATransform3DIdentity;
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], CROSS)) [self takeOff:nil];
}
- (BOOL)takeOffNow { [self takeOff:nil]; return YES; }
@end

@interface DropRows : NSView
@end
@implementation DropRows
- (BOOL)isFlipped { return YES; }
@end

// ---------------------------------------------------------------- the shelf

/// Everything on screen. Made when the shelf is called and freed when it closes.
static DropRoot *g_root;
static DropStamp *g_count, *g_here;
static DropButton *g_copy;
static DropAll *g_all;
static NSScrollView *g_scroll;
static NSMutableDictionary<NSString *, DropTile *> *g_tiles;
static NSUInteger g_turn;    // which opening this is, so that an old closing does not end a new one

static NSString *count_text(void) {
    return g_files.count == 1 ? @"1 file" : [NSString stringWithFormat:T(@"%lu file", @"%lu files"), g_files.count];
}

static void copy_all(void) {
    copy_files(g_files);
    [g_count print:T(@"Copiati!", @"Copied!")];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (g_files.count) [g_count print:count_text()]; });
}

static void build_panel(void) {
    NSRect box = NSMakeRect(0, 0, WIDTH, HEAD + BARE);
    g_panel = [[NSPanel alloc] initWithContentRect:box styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
    g_panel.title = @"Dropula";
    g_panel.level = NSStatusWindowLevel;
    g_panel.opaque = NO;
    g_panel.backgroundColor = NSColor.clearColor;
    g_panel.hasShadow = YES;
    g_panel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    g_panel.hidesOnDeactivate = NO;
    g_panel.releasedWhenClosed = NO;
    g_panel.movableByWindowBackground = YES;
    g_panel.animationBehavior = NSWindowAnimationBehaviorNone;
    g_panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    g_root = [[DropRoot alloc] initWithFrame:box];
    [g_root registerForDraggedTypes:wanted_types()];
    g_panel.contentView = g_root;
    g_tiles = [NSMutableDictionary dictionary];

    [g_root addSubview:button(cross_path(4.5), T(@"Chiudi", @"Close"), NSMakeRect(10, 8, 30, 30), ^{ push(@[ @"close" ]); })];
    g_copy = button(sheets_path(), T(@"Copia tutto", @"Copy all"), NSMakeRect(WIDTH - 40, 8, 30, 30), ^{ copy_all(); });
    [g_root addSubview:g_copy];
    g_count = stamp(NSMakeRect(WIDTH / 2, 11, 0, 23), 11.5, 18);
    [g_root addSubview:g_count];

    g_root.mark = [[DropMark alloc] initWithFrame:NSMakeRect(WIDTH / 2 - 30, 36, 60, 62)];
    [g_root addSubview:g_root.mark];
    g_here = stamp(NSMakeRect(WIDTH / 2, 111, 0, 25), 12.5, 17);
    // San Gennaro's blood melts when it is shaken, too.
    [g_here print:arc4random_uniform(19) ? T(@"Posa qui", @"Drop it here") : @"’O miracolo!"];
    [g_root addSubview:g_here];

    g_scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, HEAD, WIDTH, BARE)];
    g_scroll.drawsBackground = NO;
    g_scroll.scrollerStyle = NSScrollerStyleOverlay;
    g_scroll.documentView = [[DropRows alloc] initWithFrame:NSZeroRect];
    [g_root addSubview:g_scroll];

    g_all = [[DropAll alloc] initWithFrame:NSMakeRect(SIDE, 0, WIDTH - 2 * SIDE, 30)];
    g_all.strip = stamp(NSMakeRect(NSMidX(g_all.bounds), 0, 0, 30), 12.5, 21);
    [g_all.strip print:T(@"Trascina tutti", @"Drag them all")];
    g_all.strip.frame = g_all.bounds;
    g_all.accessibilityElement = YES;
    g_all.accessibilityLabel = T(@"Trascina tutti", @"Drag them all");
    [g_all addSubview:g_all.strip];
    [g_root addSubview:g_all];
}

static void free_panel(void) {
    [g_panel orderOut:nil];
    g_panel.contentView = nil;
    g_panel = nil; g_root = nil; g_count = nil; g_here = nil; g_copy = nil; g_all = nil; g_scroll = nil; g_tiles = nil;
    [g_ext_icons removeAllObjects];
    // Hands back what drawing it took.
    dispatch_async(dispatch_get_main_queue(), ^{ malloc_zone_pressure_relief(NULL, 0); });
}

static void look_again(void) {
    [g_copy look];
    [g_all look];
    for (DropTile *t in g_tiles.allValues) [t look];
}

/// Puts every part where the files want it. Old tiles slide, new ones land, gone ones shrink.
static void arrange(void) {
    if (!g_panel) return;
    BOOL seen = g_panel.visible && !still();
    NSUInteger n = g_files.count, rows = (n + COLUMNS - 1) / COLUMNS;
    CGFloat body = n ? MIN(rows, ROWS) * TILE_H + 6 : BARE, foot = n > 1 ? FOOT : 0, height = HEAD + body + foot;
    NSView *grid = g_scroll.documentView;
    g_root.mark.hidden = g_here.hidden = n > 0;
    g_count.hidden = g_copy.hidden = g_scroll.hidden = !n;
    g_all.hidden = n < 2;
    g_all.paths = g_files;
    if (n) [g_count print:count_text()];
    grid.frame = NSMakeRect(0, 0, WIDTH, MAX(rows * TILE_H, body));
    g_scroll.frame = NSMakeRect(0, HEAD, WIDTH, body);
    g_scroll.hasVerticalScroller = rows > ROWS;
    g_all.frame = NSMakeRect(SIDE, HEAD + body + 6, WIDTH - 2 * SIDE, 30);

    for (NSString *p in g_tiles.allKeys) {
        if ([g_files containsObject:p]) continue;
        DropTile *t = g_tiles[p];
        [g_tiles removeObjectForKey:p];
        if (!seen) { [t removeFromSuperview]; continue; }
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform"];
        a.toValue = [NSValue valueWithCATransform3D:about(t.layer, middle(t.layer), 0.3, 0.25)];
        a.duration = 0.16;
        a.fillMode = kCAFillModeForwards;
        a.removedOnCompletion = NO;
        [t.layer addAnimation:a forKey:@"gone"];
        fade(t.layer, 1, 0, 0.16, 0);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 160 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [t removeFromSuperview]; });
    }
    [NSAnimationContext beginGrouping];
    NSAnimationContext.currentContext.duration = seen ? 0.2 : 0;
    NSAnimationContext.currentContext.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    DropTile *newest = nil;
    NSUInteger landed = 0;
    for (NSUInteger i = 0; i < n; i++) {
        NSRect at = NSMakeRect(SIDE + (i % COLUMNS) * TILE_W, (i / COLUMNS) * TILE_H, TILE_W, TILE_H - 4);
        DropTile *t = g_tiles[g_files[i]];
        if (t) { if (!NSEqualRects(t.frame, at)) { if (seen) t.animator.frame = at; else t.frame = at; } continue; }
        t = g_tiles[g_files[i]] = newest = [[DropTile alloc] initWithFrame:at path:g_files[i]];
        [grid addSubview:t];
        if (!seen) continue;
        double wait = MIN(landed++, 8) * 0.035;
        spring(t.layer, CATransform3DConcat(about(t.layer, middle(t.layer), 0.45, -0.12), CATransform3DMakeTranslation(0, -26, 0)), 19, wait);
        fade(t.layer, 0, 1, 0.12, wait);
    }
    // The top left corner stays put while the shelf grows.
    NSRect f = g_panel.frame, to = NSMakeRect(f.origin.x, NSMaxY(f) - height, WIDTH, height);
    if (!NSEqualRects(f, to)) { if (seen) [g_panel.animator setFrame:to display:YES]; else [g_panel setFrame:to display:YES]; }
    [NSAnimationContext endGrouping];
    if (newest) {
        [grid scrollRectToVisible:newest.frame];
        if (seen) splash(grid.layer, NSMakePoint(NSMidX(newest.frame), NSMinY(newest.frame) + 36));
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 260 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [g_panel invalidateShadow]; look_again(); });
}

void dropula_draw(const uint8_t *bytes, size_t length) {
    @autoreleasepool {
        NSString *all = [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
        g_files = all.length ? [all componentsSeparatedByString:@"\0"] : @[];
        for (NSString *p in g_files) if (!g_refs[p]) g_refs[p] = [NSURL fileURLWithPath:p].fileReferenceURL;
        for (NSString *p in g_refs.allKeys) if (![g_files containsObject:p]) { [g_refs removeObjectForKey:p]; [g_images removeObjectForKey:p]; }
        arrange();
    }
}

void dropula_show(void) {
    @autoreleasepool {
        g_turn++;
        BOOL open = g_panel.visible;
        if (!g_panel) { build_panel(); arrange(); }
        NSPoint m = NSEvent.mouseLocation;
        NSScreen *screen = NSScreen.mainScreen;
        for (NSScreen *s in NSScreen.screens) if (NSMouseInRect(m, s.frame, NO)) screen = s;
        NSRect v = NSInsetRect(screen.visibleFrame, 8, 8);
        NSSize size = g_panel.frame.size;
        // Beside the pointer, not under it: a drop has to be meant.
        BOOL left = m.x + 28 + size.width > NSMaxX(v);
        CGFloat x = left ? m.x - 28 - size.width : m.x + 28, y = m.y - size.height / 2;
        NSPoint to = NSMakePoint(MAX(NSMinX(v), MIN(x, NSMaxX(v) - size.width)), MAX(NSMinY(v), MIN(y, NSMaxY(v) - size.height)));
        CALayer *l = g_root.layer;
        [l removeAnimationForKey:@"gone"];
        [l removeAnimationForKey:@"fade"];
        [g_panel setFrameOrigin:to];
        [g_panel orderFrontRegardless];
        // It comes out of the pointer.
        spring(l, about(l, NSMakePoint(left ? size.width : 0, size.height / 2), open ? 0.94 : 0.55, 0), open ? 14 : 21, 0);
        if (!open) fade(l, 0, 1, 0.1, 0);
        if (!g_files.count) [g_root.mark swing];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 720 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [g_panel invalidateShadow]; });
    }
}

void dropula_hide(void) {
    if (!g_panel) return;
    if (still() || !g_panel.visible) { free_panel(); return; }
    NSUInteger turn = ++g_turn;
    CALayer *l = g_root.layer;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform"];
    a.toValue = [NSValue valueWithCATransform3D:about(l, middle(l), 0.8, 0)];
    a.duration = 0.14;
    a.fillMode = kCAFillModeForwards;
    a.removedOnCompletion = NO;
    [l addAnimation:a forKey:@"gone"];
    fade(l, 1, 0, 0.14, 0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (turn == g_turn) free_panel(); });
}

// ---------------------------------------------------------------- the app

@interface DropApp : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end

static DropApp *g_app;

@implementation DropApp
- (void)open:(id)s { (void)s; push(@[ @"open" ]); }
- (void)restore:(id)s { (void)s; push(@[ @"restore" ]); }
- (void)quit:(id)s { (void)s; push(@[ @"quit" ]); }
- (void)login:(id)s {
    (void)s;
    SMAppService *me = SMAppService.mainAppService;
    NSError *error = nil;
    BOOL ok = me.status == SMAppServiceStatusEnabled ? [me unregisterAndReturnError:&error] : [me registerAndReturnError:&error];
    if (!ok) { [NSApp activateIgnoringOtherApps:YES]; [[NSAlert alertWithError:error] runModal]; }
}
/// `open -a Dropula FILE...`, or files dropped on the app's icon.
- (void)application:(NSApplication *)a openURLs:(NSArray<NSURL *> *)urls {
    (void)a;
    for (NSURL *u in urls) if (u.isFileURL) push(@[ @"add", u.path ]);
    push(@[ @"open" ]);
}
/// Opening the app again, from the Finder or a shortcut, calls the shelf to the pointer.
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)v { (void)a; (void)v; push(@[ @"open" ]); return NO; }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a { (void)a; push(@[ @"quit" ]); return NSTerminateCancel; }
- (void)menuNeedsUpdate:(NSMenu *)m {
    [m removeAllItems];
    [m addItemWithTitle:T(@"Mostra la mensola", @"Show the Shelf") action:@selector(open:) keyEquivalent:@""];
    [m addItemWithTitle:T(@"Riprendi l’ultima chiusa", @"Bring Back the Last One") action:@selector(restore:) keyEquivalent:@""];
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:T(@"Avvia al login", @"Open at Login") action:@selector(login:) keyEquivalent:@""].state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
    [m addItemWithTitle:T(@"Esci da Dropula", @"Quit Dropula") action:@selector(quit:) keyEquivalent:@"q"];
    for (NSMenuItem *i in m.itemArray) i.target = self;
}
@end

// ---------------------------------------------------------------- starting

static BOOL g_carrying;
static NSInteger g_before;    // the drag pasteboard as the last drag left it
static long g_last_x;
static uint64_t g_last_ms;
static BOOL g_last_shift;
static dispatch_source_t g_watchdog;

static BOOL button_down(void) { return CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft); }

static void finish_drag(void) {
    if (g_watchdog) {
        dispatch_source_cancel(g_watchdog);
        g_watchdog = nil;
    }
    if (!g_carrying) return;
    g_carrying = NO;
    g_before = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag].changeCount;
    // The drop itself arrives just after the button goes up.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ push(@[ @"settle" ]); });
}

/// Only runs while a file is actively being dragged, in case CoreDrag swallows LeftMouseUp.
static void arm_watchdog(void) {
    if (g_watchdog) return;
    g_watchdog = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(g_watchdog, dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), 100 * NSEC_PER_MSEC, 25 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(g_watchdog, ^{ if (!button_down()) finish_drag(); });
    dispatch_resume(g_watchdog);
}

static void on_drag_activity(BOOL force_shift_check) {
    if (g_own) return;
    if (!g_carrying) {
        NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag];
        NSInteger count = pb.changeCount;
        if (count == g_before) return;
        if (![pb availableTypeFromArray:wanted_types()]) {
            g_before = count;
            return;
        }
        g_carrying = YES;
        g_last_x = LONG_MIN;
        g_last_ms = 0;
        g_last_shift = NO;
        push(@[ @"press" ]);
        arm_watchdog();
    }
    long x = (long)NSEvent.mouseLocation.x;
    uint64_t ms = (uint64_t)(CACurrentMediaTime() * 1000);
    BOOL shift = (NSEvent.modifierFlags & NSEventModifierFlagShift) != 0;
    if (!force_shift_check && shift == g_last_shift && (labs(x - g_last_x) < 4 || ms - g_last_ms < 16)) return;
    g_last_x = x;
    g_last_ms = ms;
    g_last_shift = shift;
    push(@[ @"move", [NSString stringWithFormat:@"%ld", x], [NSString stringWithFormat:@"%llu", ms], shift ? @"1" : @"0" ]);
}

/// Pure event-driven drag watching: zero timers and zero CPU at rest or on ordinary clicks.
static void watch_drags(void) {
    g_before = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag].changeCount;
    [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDragged handler:^(NSEvent *e) {
        (void)e;
        on_drag_activity(NO);
    }];
    [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseUp handler:^(NSEvent *e) {
        (void)e;
        if (g_carrying) finish_drag();
    }];
    [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskFlagsChanged handler:^(NSEvent *e) {
        (void)e;
        if (g_carrying || button_down()) on_drag_activity(YES);
    }];
}

/// The drop with fangs, in the color of the menu bar.
static NSImage *menu_mark(void) {
    NSImage *i = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect r) {
        ink_mark(NSMakePoint(NSMidX(r), 6.6), 5.8, 0, 1, NSColor.blackColor);
        return YES;
    }];
    i.template = YES;
    i.accessibilityDescription = @"Dropula";
    return i;
}

void dropula_start(void) {
    @autoreleasepool {
        g_events = [NSMutableArray array];
        g_refs = [NSMutableDictionary dictionary];
        g_images = [NSMutableDictionary dictionary];
        g_ext_icons = [NSMutableDictionary dictionary];
        g_app = [[DropApp alloc] init];
        [NSApplication sharedApplication].delegate = g_app;
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

        g_status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
        g_status.button.image = menu_mark();
        g_status.menu = [[NSMenu alloc] init];
        g_status.menu.delegate = g_app;

        forget_old_received();
        watch_drags();
        [NSApp finishLaunching];
    }
}
