// usage: handlers
// Prints the browser IDs macOS gives the app, spelled the way the app gets them:
// every app that opens https links, and the default one.
#import <Cocoa/Cocoa.h>

int main(void) {
  @autoreleasepool {
    NSArray *all = CFBridgingRelease(LSCopyAllHandlersForURLScheme(CFSTR("https")));
    NSString *def = CFBridgingRelease(LSCopyDefaultHandlerForURLScheme(CFSTR("http")));
    printf("all: %s / default: %s\n", [[all componentsJoinedByString:@" "] UTF8String] ?: "none",
           [def UTF8String] ?: "none");
  }
  return 0;
}
