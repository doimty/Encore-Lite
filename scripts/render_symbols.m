// Prepare an installed app's symbol catalog for its local iOS 16 build.
// AppKit can read the newer vector glyph format and preserve the alpha mask.
#import <AppKit/AppKit.h>

static BOOL render(NSImage *image, NSString *path) {
    if (!image || image.size.height <= 0) return NO;
    const NSInteger h = 96;
    const NSInteger w = MAX(1, lround(h * image.size.width / image.size.height));
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:0 bitsPerPixel:0];
    if (!bitmap) return NO;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [image drawInRect:NSMakeRect(0, 0, w, h)];
    [NSGraphicsContext restoreGraphicsState];
    NSData *data = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [data writeToFile:path atomically:YES];
}

int main(int argc, char **argv) {
    if (argc != 4) return 2;
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:@(argv[1])];
        NSString *dest = @(argv[3]);
        NSData *data = [NSData dataWithContentsOfFile:@(argv[2])];
        if (!bundle || !data) return 3;
        NSArray *names = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![names isKindOfClass:NSArray.class]) return 4;
        for (NSUInteger i = 0; i < names.count; ++i) {
            @autoreleasepool {
                NSString *name = names[i];
                NSImage *image = [NSImage imageWithSymbolName:name bundle:bundle variableValue:1];
                if (!image) image = [bundle imageForResource:name];
                NSString *path = [dest stringByAppendingPathComponent:[NSString stringWithFormat:@"%lu.png", i]];
                if (!render(image, path)) NSLog(@"Skipped unavailable symbol %@", name);
            }
        }
    }
}
