// usage: logins list          the login items, read the way Objektiv reads them
//        logins add <path>    adds one, the way Objektiv does
//        logins rm <name>     removes every item with that name, whatever its path
#import <Cocoa/Cocoa.h>

int main(int argc, char **argv) {
  @autoreleasepool {
    NSString *what = argc > 1 ? @(argv[1]) : @"list", *arg = argc > 2 ? @(argv[2]) : @"";
    LSSharedFileListRef list = LSSharedFileListCreate(NULL, kLSSharedFileListSessionLoginItems, NULL);
    if (!list) { puts("no list"); return 1; }
    if ([what isEqual:@"add"]) {
      id added = CFBridgingRelease(LSSharedFileListInsertItemURL(list, kLSSharedFileListItemLast, NULL, NULL,
                                   (__bridge CFURLRef)[NSURL fileURLWithPath:arg], NULL, NULL));
      printf("add %s: %s\n", arg.UTF8String, added ? "ok" : "refused");
      return 0;
    }
    UInt32 seed = 0;
    NSArray *items = CFBridgingRelease(LSSharedFileListCopySnapshot(list, &seed));
    printf("%lu item(s)\n", (unsigned long)items.count);
    for (id object in items) {
      LSSharedFileListItemRef item = (__bridge LSSharedFileListItemRef)object;
      NSString *name = CFBridgingRelease(LSSharedFileListItemCopyDisplayName(item));
      CFURLRef url = NULL;
      OSStatus status = LSSharedFileListItemResolve(item, 0, &url, NULL);
      NSString *path = url ? [(__bridge NSURL *)url path] : @"(url not set)";
      printf("  \"%s\" resolves with %d to %s\n", name.UTF8String ?: "?", (int)status, path.UTF8String);
      if ([what isEqual:@"rm"] && ([name isEqual:arg] || [path.lastPathComponent isEqual:[arg stringByAppendingString:@".app"]]))
        printf("    removed with %d\n", (int)LSSharedFileListItemRemove(list, item));
      if (url) CFRelease(url);
    }
  }
  return 0;
}
