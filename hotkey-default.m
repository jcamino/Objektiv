// Stores control-option-command-B the way MASShortcut's binder reads it back:
// a keyed archive of a MASShortcut. Built with the app's own copy of the class.
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import "MASShortcut.h"

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) return 2;
        NSEventModifierFlags mods = NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagCommand;
        // initWithKeyCode: takes NSUInteger in older releases and NSInteger in newer ones.
        MASShortcut *s = [MASShortcut shortcutWithKeyCode:kVK_ANSI_B modifierFlags:mods];
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:s requiringSecureCoding:NO error:NULL];
        NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:@(argv[1])];
        [d setObject:data forKey:@(argv[2])];
        return [d synchronize] && data ? 0 : 1;
    }
}
