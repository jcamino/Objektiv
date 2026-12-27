// Prints "visible WxH" when the process owns an on-screen window at the
// floating level, which is where Objektiv puts its overlay panel.
#import <Cocoa/Cocoa.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        pid_t pid = atoi(argv[1]);
        NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
        for (NSDictionary *w in all) {
            if ([w[(id)kCGWindowOwnerPID] intValue] != pid) continue;
            NSDictionary *b = w[(id)kCGWindowBounds];
            fprintf(stderr, "      window layer %d %dx%d\n", [w[(id)kCGWindowLayer] intValue], [b[@"Width"] intValue], [b[@"Height"] intValue]);
        }
        for (NSDictionary *w in all) {
            if ([w[(id)kCGWindowOwnerPID] intValue] != pid) continue;
            if ([w[(id)kCGWindowLayer] intValue] != kCGFloatingWindowLevel) continue;
            NSDictionary *b = w[(id)kCGWindowBounds];
            printf("visible %dx%d\n", [b[@"Width"] intValue], [b[@"Height"] intValue]);
            return 0;
        }
        printf("not visible\n");
        return 1;
    }
}
