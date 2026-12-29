// Draws assets/icon.icns. Run scripts/icon.sh.
#import "../native/ink.h"
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 2;
        for (NSNumber *n in @[ @16, @32, @64, @128, @256, @512, @1024 ]) {
            int px = n.intValue;
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:px pixelsHigh:px bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            NSAffineTransform *t = [NSAffineTransform transform];
            [t scaleBy:px / 1024.0];
            [t concat];
            [ink_color(INK_PAPER, 1) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100, 100, 824, 824) xRadius:186 yRadius:186] fill];
            ink_mark(NSMakePoint(512, 418), 222, 14, 8, ink_color(INK_BLOOD, 1));
            [NSGraphicsContext.currentContext flushGraphics];
            NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            NSString *dir = @(argv[1]);
            if (px <= 512) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d.png", px, px] atomically:YES];
            if (px >= 32) [png writeToFile:[dir stringByAppendingFormat:@"/icon_%dx%d@2x.png", px / 2, px / 2] atomically:YES];
        }
    }
    return 0;
}
