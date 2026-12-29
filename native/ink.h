// Shapes with the uneven edge of a hand-inked stamp: the look of Chouse, ported from its ink.blood.
#import <AppKit/AppKit.h>

#define INK_PAPER 0x0A0A0A
#define INK_BLOOD 0xDC1F3A
#define INK_BONE 0xF2F2F2

static inline NSColor *ink_color(unsigned rgb, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:alpha];
}

/// Repeatable value in -1..1 for a lattice point.
static double ink_hash(uint64_t n, uint64_t seed) {
    uint64_t x = n * 2654435 + seed * 40503 + 12345;
    x = (x ^ (x >> 13)) % 1000003;
    x = (x * 48271) % 2147483647;
    return (x % 2001) / 1000.0 - 1;
}

/// How far the edge strays `at` points along the outline: slow waves, with a sharp nick now and then.
static double ink_stray(double at, uint64_t seed) {
    uint64_t n = at / 7;
    double t = at / 7 - n, wave = ink_hash(n, seed) * (1 - t) + ink_hash(n + 1, seed) * t;
    return ink_hash(at / 3, seed + 7) > 0.86 ? wave * 0.5 - 0.5 : wave * 0.5;
}

/// The path again, with an edge that strays up to `rough` points. `unit` is the size of one step of ink.
static NSBezierPath *inked(NSBezierPath *path, double rough, double unit, uint64_t seed) {
    if (rough <= 0) return path;
    NSBezierPath *flat = path.bezierPathByFlatteningPath, *out = [NSBezierPath bezierPath];
    NSPoint a = NSZeroPoint, first = NSZeroPoint, p[3];
    double walked = 0;
    BOOL fresh = YES;
    for (NSInteger i = 0; i < flat.elementCount; i++) {
        NSBezierPathElement e = [flat elementAtIndex:i associatedPoints:p];
        if (e == NSBezierPathElementMoveTo) { a = first = p[0]; fresh = YES; continue; }
        NSPoint b = e == NSBezierPathElementClosePath ? first : p[0];
        double dx = b.x - a.x, dy = b.y - a.y, len = hypot(dx, dy);
        int steps = MAX((int)(len / 1.5 / unit), 1);
        for (int s = 0; s < steps && len > 0; s++) {
            double t = (double)s / steps, k = ink_stray((walked + len * t) / unit, seed) * rough / len;
            NSPoint q = NSMakePoint(a.x + dx * t + dy * k, a.y + dy * t - dx * k);
            if (fresh) [out moveToPoint:q]; else [out lineToPoint:q];
            fresh = NO;
        }
        walked += len;
        a = b;
        if (e == NSBezierPathElementClosePath) [out closePath];
    }
    return out;
}

/// A drop of radius `r` around `c`, its tip up.
static NSBezierPath *ink_drop(NSPoint c, double r) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    for (int i = 0; i <= 48; i++) {
        double a = M_PI / 2 + M_PI / 3 + 4 * M_PI / 3 * i / 48;
        NSPoint q = NSMakePoint(c.x + r * cos(a), c.y + r * sin(a));
        if (i) [p lineToPoint:q]; else [p moveToPoint:q];
    }
    [p lineToPoint:NSMakePoint(c.x + r * 0.09, c.y + r * 1.80)];
    [p lineToPoint:NSMakePoint(c.x, c.y + r * 1.86)];
    [p lineToPoint:NSMakePoint(c.x - r * 0.09, c.y + r * 1.80)];
    [p closePath];
    return p;
}

/// The Count's mouth on a drop: a lip and two fangs, to be cut out of it.
static NSBezierPath *ink_fangs(NSPoint c, double r) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    double top = c.y + r * 0.16;
    [p moveToPoint:NSMakePoint(c.x - r * 0.60, top)];
    [p curveToPoint:NSMakePoint(c.x + r * 0.60, top) controlPoint1:NSMakePoint(c.x - r * 0.25, top - r * 0.16) controlPoint2:NSMakePoint(c.x + r * 0.25, top - r * 0.16)];
    [p lineToPoint:NSMakePoint(c.x + r * 0.54, top - r * 0.17)];
    [p lineToPoint:NSMakePoint(c.x + r * 0.36, top - r * 0.70)];
    [p lineToPoint:NSMakePoint(c.x + r * 0.17, top - r * 0.27)];
    [p lineToPoint:NSMakePoint(c.x - r * 0.17, top - r * 0.27)];
    [p lineToPoint:NSMakePoint(c.x - r * 0.36, top - r * 0.70)];
    [p lineToPoint:NSMakePoint(c.x - r * 0.54, top - r * 0.17)];
    [p closePath];
    return p;
}

static void ink_mark(NSPoint c, double r, double rough, double unit, NSColor *color) {
    NSBezierPath *drop = inked(ink_drop(c, r), rough, unit, 11);
    [drop appendBezierPath:ink_fangs(c, r)];
    drop.windingRule = NSWindingRuleEvenOdd;
    [color setFill];
    [drop fill];
}
