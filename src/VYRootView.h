// VYRootView -- the full-screen UIKit view the appliance shows.  It is not in a
// UIWindow (BackRow owns the window), so input arrives through -arrow:/-key:
// from the appliance's remote handler instead of UIKit events.
#import <UIKit/UIKit.h>

typedef enum {
    VYKeyNone, VYKeyUp, VYKeyDown, VYKeyLeft, VYKeyRight,
    VYKeySelect, VYKeySelectHold, VYKeyPlayPause, VYKeyMenu, VYKeyMenuHold,
    VYKeyForward, VYKeyRewind
} VYKey;

@interface VYRootView : UIView
@property (nonatomic, copy) void (^onExit)(void);
- (void)didAppear;
- (void)willDisappear;
- (void)arrow:(VYKey)k pressed:(BOOL)pressed;   // press starts auto-repeat, release stops it
- (void)key:(VYKey)k;
@end
