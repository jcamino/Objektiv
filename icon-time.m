// usage: icon-time <app>...
// Times how long macOS takes to hand over each app's icon, at the size of the
// status item and at the size of the overlay. It runs before Objektiv does, so
// it measures the machine alone.
#import <Cocoa/Cocoa.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (int i = 1; i < argc; i++) {
            NSDate *start = [NSDate date];
            NSImage *icon = [[[NSWorkspace sharedWorkspace] iconForFile:@(argv[i])] copy];
            for (NSNumber *side in @[@16, @64]) {
                icon.size = NSMakeSize(side.doubleValue, side.doubleValue);
                [icon CGImageForProposedRect:NULL context:nil hints:nil];
            }
            printf("%.1f s for the icon of %s\n", -start.timeIntervalSinceNow, argv[i]);
            fflush(stdout);
        }
    }
    return 0;
}
