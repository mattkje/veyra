// VYDevHooks.m -- development commands sent over USB.
//
// The Apple TV cannot show HDMI while it is attached to a Mac, and rebooting it
// with USB attached leaves it in Recovery Mode.  So the Mac drives the app
// through a file in the media folder that plain AFC can write:
//
//   /var/mobile/Media/vy_cmd.txt  "shot"    -> /var/mobile/Media/vy_shot.png
//                                 "reload"  -> AppleTV.app exits; backboardd
//                                              relaunches it with the new build
//                                 "open"    -> opens Veyra as from the menu
//                                 "key up select ..." -> remote presses
//
// The file is deleted once handled.  Polled once a second on the main queue.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "VYRootView.h"

extern VYRootView *vy_current_root;   // VYAppliance.m: the open app view, if any

#define VY_CMD  @"/var/mobile/Media/vy_cmd.txt"
#define VY_SHOT @"/var/mobile/Media/vy_shot.png"

@interface NSObject (VYDevBackRow)
+ (CALayer *)rootLayer;
+ (CGRect)interfaceFrame;
@end

static UIImage *vy_screen_image(void) {
    Class win = objc_getClass("BRWindow");
    CALayer *root = [win rootLayer];
    if (!root) return nil;
    CGRect r = [win interfaceFrame];
    UIGraphicsBeginImageContextWithOptions(r.size, YES, 1);
    [root renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static void vy_poll(void) {
    NSString *cmd = [NSString stringWithContentsOfFile:VY_CMD encoding:NSUTF8StringEncoding error:NULL];
    cmd = [cmd stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cmd.length) {                       // empty: still being written over USB, next poll
        [[NSFileManager defaultManager] removeItemAtPath:VY_CMD error:NULL];
        NSLog(@"[Veyra] dev command: %@", cmd);
        if ([cmd isEqualToString:@"shot"]) {
            NSData *png = UIImagePNGRepresentation(vy_screen_image());
            [png writeToFile:VY_SHOT atomically:YES];
        } else if ([cmd isEqualToString:@"reload"]) {
            exit(0);
        } else if ([cmd isEqualToString:@"open"]) {
            // Open Veyra as if chosen from the main menu.
            id mgr = [objc_getClass("BRApplicationStackManager") performSelector:@selector(singleton)];
            id ctl = [[[objc_getClass("VYController") alloc] init] autorelease];
            if (mgr && ctl) [[mgr performSelector:@selector(stack)] performSelector:@selector(pushController:) withObject:ctl];
        } else if ([cmd hasPrefix:@"key "]) {
            // Remote presses for testing: key up|down|left|right|select|play|menu.
            NSDictionary *keys = @{@"up": @(VYKeyUp), @"down": @(VYKeyDown), @"left": @(VYKeyLeft), @"right": @(VYKeyRight),
                                   @"select": @(VYKeySelect), @"play": @(VYKeyPlayPause), @"menu": @(VYKeyMenu)};
            for (NSString *name in [[cmd substringFromIndex:4] componentsSeparatedByString:@" "]) {
                NSNumber *k = keys[name];
                if (!k || !vy_current_root) continue;
                VYKey key = (VYKey)k.intValue;
                if (key <= VYKeyRight) { [vy_current_root arrow:key pressed:YES]; [vy_current_root arrow:key pressed:NO]; }
                else [vy_current_root key:key];
            }
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ vy_poll(); });
}

static __attribute__((constructor)) void vy_dev_start(void) {
    if (!objc_getClass("BRBaseAppliance")) return;   // only inside AppleTV.app
    dispatch_async(dispatch_get_main_queue(), ^{ vy_poll(); });
}
