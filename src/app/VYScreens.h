#import "VYUI.h"
@class VYPackage, VYTask;

// Tabs (Updates, Available, Installed, Sources) over a package list.
@interface VYHomeScreen : VYScreen
@end

// One package: what it is, and Install / Update / Remove.
@interface VYPackageScreen : VYScreen
- (instancetype)initWithFrame:(CGRect)frame package:(VYPackage *)package;
@end

// A package's screenshots, full screen; Left/Right page through them.
@interface VYScreenshotScreen : VYScreen
- (instancetype)initWithFrame:(CGRect)frame urls:(NSArray *)urls index:(NSInteger)index;
@end

// A task in progress: apt's output, then the result.
@interface VYTaskScreen : VYScreen
- (instancetype)initWithFrame:(CGRect)frame task:(VYTask *)task title:(NSString *)title;
- (void)setIconName:(NSString *)name url:(NSString *)url;   // the package the task is about
@end

// On-screen keyboard for a source address.
@interface VYKeyboardScreen : VYScreen
@end

// A question with buttons; the handler gets the chosen index (Menu: -1).
@interface VYConfirmScreen : VYScreen
- (instancetype)initWithFrame:(CGRect)frame title:(NSString *)title message:(NSString *)message
                      buttons:(NSArray *)buttons handler:(void (^)(NSInteger choice))handler;
@end

// Queues `request` and shows its progress; shows the error instead if it can't be queued.
void VYRunTask(VYScreen *from, NSString *request, NSString *title, BOOL replace);
// The same, with the package's icon beside the title.
void VYRunPackageTask(VYScreen *from, NSString *request, NSString *title, BOOL replace, VYPackage *package);
