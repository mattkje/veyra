// VYAppliance.m -- registers "Veyra" (the package installer) as an Apple TV (3rd gen, 8.4) main-menu
// appliance and hands the screen to a UIKit view while it is open.
//
// The AppleTV.app has no public plugin API. beigelist (installed by blackb0x)
// loads any .frappliance bundle in /Applications, and the BackRow classes
// (BRBaseAppliance, BRController, BRWindow...) live inside AppleTV.app itself,
// so they cannot be linked against: every class is looked up at run time and
// our subclasses are built with the Objective-C runtime.  This is the same
// approach Kodi's ATV2 port uses (xbmc/osx/atv2 in Kodi 14, GPLv2+).
//
// Built without ARC: init-style overrides reassign self.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "VYRootView.h"
#import "VYLog.h"

void vy_legacy_nav_install(void);   // VYLegacyNav.m

#define VY_CATEGORY_ID @"veyra"

// ---- BackRow declarations (resolved at run time) ---------------------------------------
@interface NSObject (VYBackRow)
+ (id)categoryWithName:(NSString *)name identifier:(NSString *)ident preferredOrder:(float)order;
+ (CGRect)interfaceFrame;
+ (CALayer *)rootLayer;
+ (id)sharedApplication;
- (void)setFirstResponder:(id)responder;
- (id)stack;
- (void)popController;
- (unsigned int)originator;
- (id)initWithApplianceInfo:(id)info;
// ours, added at run time
- (VYRootView *)vyView;
- (void)setVyView:(VYRootView *)v;
- (void)setApplianceCategories:(id)cats;
- (void)setTopShelfController:(id)c;
@end

static Class BRWindowCls;
VYRootView *vy_current_root;          // for VYDevHooks' remote commands
static char kViewKey, kCatsKey, kShelfKey;

// Adds `imp` to `cls` for `sel` with the superclass's type encoding; returns the
// superclass implementation so overrides can call [super sel].
static IMP vy_override(Class cls, SEL sel, IMP imp) {
    Class sup = class_getSuperclass(cls);
    Method m = class_getInstanceMethod(sup, sel);
    if (!m) { vy_log(@"base class %s lacks %@", class_getName(sup), NSStringFromSelector(sel)); return NULL; }
    class_addMethod(cls, sel, imp, method_getTypeEncoding(m));
    return method_getImplementation(m);
}

// ---- top shelf (empty: the main menu just shows our icon) ------------------------------
@interface VYTopShelfController : NSObject
@end
@implementation VYTopShelfController
- (void)selectCategoryWithIdentifier:(id)ident {}
- (id)topShelfView { return [[[objc_getClass("BRTopShelfView") alloc] init] autorelease]; }
- (id)mainMenuShelfView { return [[[objc_getClass("BRTopShelfView") alloc] init] autorelease]; }
- (void)refresh {}
@end

// ---- VYApplianceInfo : BRApplianceInfo ---------------------------------------------------
static NSDictionary *vy_bundle_info(void) {
    return [[NSBundle bundleForClass:[VYTopShelfController class]] infoDictionary];
}
static id VYInfo_key(id self, SEL _cmd)  { return [vy_bundle_info() objectForKey:(NSString *)kCFBundleIdentifierKey]; }
static id VYInfo_name(id self, SEL _cmd) { return [vy_bundle_info() objectForKey:(NSString *)kCFBundleNameKey]; }
static id VYInfo_strings(id self, SEL _cmd) { return @"veyra"; }

// ---- VYAppliance : BRBaseAppliance -------------------------------------------------------
static id (*VYApp_initWithInfo_orig)(id, SEL, id);

static id (*VYApp_init_orig)(id, SEL);

static void vy_app_setup(id self) {
    [self setTopShelfController:[[[VYTopShelfController alloc] init] autorelease]];
    Class cat = objc_getClass("BRApplianceCategory");
    [self setApplianceCategories:@[[cat categoryWithName:@"Veyra" identifier:VY_CATEGORY_ID preferredOrder:0]]];
    vy_log(@"appliance created");
}
static id VYApp_initWithInfo(id self, SEL _cmd, id info) {
    if ((self = VYApp_initWithInfo_orig(self, _cmd, info))) vy_app_setup(self);
    return self;
}
static id VYApp_init(id self, SEL _cmd) {
    if (VYApp_initWithInfo_orig) return [self initWithApplianceInfo:nil];
    if ((self = VYApp_init_orig(self, _cmd))) vy_app_setup(self);
    return self;
}
static id VYApp_applianceInfo(id self, SEL _cmd) { return [[[objc_getClass("VYApplianceInfo") alloc] init] autorelease]; }
static id VYApp_shelf(id self, SEL _cmd) { return objc_getAssociatedObject(self, &kShelfKey); }
static void VYApp_setShelf(id self, SEL _cmd, id c) { objc_setAssociatedObject(self, &kShelfKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
static id VYApp_cats(id self, SEL _cmd) { return objc_getAssociatedObject(self, &kCatsKey); }
static void VYApp_setCats(id self, SEL _cmd, id c) { objc_setAssociatedObject(self, &kCatsKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
static id VYApp_alias(id self, SEL _cmd, id alias) { return VY_CATEGORY_ID; }
static BOOL VYApp_select(id self, SEL _cmd, id a, id b) { return YES; }

static id VYApp_controller(id self, SEL _cmd, id ident, id args) {
    vy_log(@"open %@", ident);
    id ctl = [[objc_getClass("VYController") alloc] init];
    [[objc_getClass("BRApplication") sharedApplication] setFirstResponder:ctl];
    return [ctl autorelease];
}

// ---- VYController : BRController ---------------------------------------------------------
static id   (*VYCtl_init_orig)(id, SEL);
static void (*VYCtl_dealloc_orig)(id, SEL);
static void (*VYCtl_activated_orig)(id, SEL);
static void (*VYCtl_deactivated_orig)(id, SEL);
static BOOL (*VYCtl_event_orig)(id, SEL, id);

static id VYCtl_view(id self, SEL _cmd) { return objc_getAssociatedObject(self, &kViewKey); }
static void VYCtl_setView(id self, SEL _cmd, id v) { objc_setAssociatedObject(self, &kViewKey, v, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }

static id VYCtl_init(id self, SEL _cmd) {
    if ((self = VYCtl_init_orig(self, _cmd))) {
        VYRootView *v = [[VYRootView alloc] initWithFrame:[BRWindowCls interfaceFrame]];
        id ctl = self;
        v.onExit = ^{
            vy_log(@"exit: popping Veyra");
            [[ctl stack] popController];
            // On AppleTV 8.4 with beigelist the pop is sometimes ignored, or the
            // category list it uncovers opens Veyra again.  If any Veyra
            // screen is still up shortly after, quit: the system relaunches
            // AppleTV.app on the main menu.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * 6 / 10), dispatch_get_main_queue(), ^{
                if (vy_current_root) { vy_log(@"exit: still open, restarting the main menu"); exit(0); }
            });
        };
        [self setVyView:v];
        [v release];
    }
    return self;
}
static void VYCtl_dealloc(id self, SEL _cmd) {
    [[self vyView].layer removeFromSuperlayer];
    VYCtl_dealloc_orig(self, _cmd);
}
static void VYCtl_activated(id self, SEL _cmd) {
    VYCtl_activated_orig(self, _cmd);
    VYRootView *v = [self vyView];
    [[BRWindowCls rootLayer] addSublayer:v.layer];
    vy_current_root = v;
    [v didAppear];
}
static void VYCtl_deactivated(id self, SEL _cmd) {
    VYRootView *v = [self vyView];
    [v willDisappear];
    [v.layer removeFromSuperlayer];
    if (vy_current_root == v) vy_current_root = nil;
    VYCtl_deactivated_orig(self, _cmd);
}
static BOOL VYCtl_recreate(id self, SEL _cmd) { return YES; }

// Remote codes: the BackRow enum (Kodi's KodiController.mm) plus the raw values
// later AppleTV versions send for the same buttons.
static VYKey vy_key(int action) {
    switch (action) {
        case 3:  case 65676: return VYKeyUp;
        case 4:  case 65677: return VYKeyDown;
        case 6:  case 65675: return VYKeyLeft;
        case 7:  case 65674: return VYKeyRight;
        case 5:  case 65673: case 10: case 786637: return VYKeySelect;
        case 16: case 15: case 786608: return VYKeyPlayPause;
        case 1:  case 65670: return VYKeyMenu;
        case 2:  case 786496: return VYKeyMenuHold;
        case 22: case 23: case 24: case 65668: return VYKeySelectHold;
        case 18: case 9: case 786611: return VYKeyForward;
        case 19: case 8: case 786612: return VYKeyRewind;
        default: return VYKeyNone;
    }
}
// BREvent's -remoteAction and -value return int; called through a typed
// objc_msgSend because other classes declare an object-returning -value.
static int vy_int(id o, SEL sel) { return ((int (*)(id, SEL))objc_msgSend)(o, sel); }

static BOOL VYCtl_event(id self, SEL _cmd, id event) {
    int action = vy_int(event, @selector(remoteAction));
    int value  = vy_int(event, @selector(value));
    VYKey k = vy_key(action);
    vy_log(@"remote action %d value %d -> key %d", action, value, k);
    if (k == VYKeyNone) {
        return VYCtl_event_orig(self, _cmd, event);
    }
    BOOL pressed = value == 1;
    // Arrows repeat while held: value 1 on press, 0 on release.
    if (k == VYKeyUp || k == VYKeyDown || k == VYKeyLeft || k == VYKeyRight)
        [[self vyView] arrow:k pressed:pressed];
    else if (pressed)
        [[self vyView] key:k];
    return YES;
}

// ---- registration ----------------------------------------------------------------------------
static __attribute__((constructor)) void vy_register(void) {
    @autoreleasepool {
        if (objc_getClass("VYAppliance")) return;   // a second copy of the bundle was loaded
        if (!objc_getClass("BRBaseAppliance")) return;  // not inside AppleTV.app
        vy_log(@"loading");
        BRWindowCls = objc_getClass("BRWindow");
        if (!objc_getClass("BRBaseAppliance") || !BRWindowCls) {
            NSLog(@"[Veyra] not inside AppleTV.app, nothing registered");
            return;
        }

        Class info = objc_allocateClassPair(objc_getClass("BRApplianceInfo"), "VYApplianceInfo", 0);
        vy_override(info, @selector(key), (IMP)VYInfo_key);
        vy_override(info, @selector(name), (IMP)VYInfo_name);
        vy_override(info, @selector(localizedStringsFileName), (IMP)VYInfo_strings);
        objc_registerClassPair(info);

        Class app = objc_allocateClassPair(objc_getClass("BRBaseAppliance"), "VYAppliance", 0);
        class_addMethod(app, @selector(setTopShelfController:), (IMP)VYApp_setShelf, "v@:@");
        class_addMethod(app, @selector(setApplianceCategories:), (IMP)VYApp_setCats, "v@:@");
        VYApp_init_orig = (void *)vy_override(app, @selector(init), (IMP)VYApp_init);
        VYApp_initWithInfo_orig = (void *)vy_override(app, @selector(initWithApplianceInfo:), (IMP)VYApp_initWithInfo);
        vy_override(app, @selector(applianceInfo), (IMP)VYApp_applianceInfo);
        vy_override(app, @selector(topShelfController), (IMP)VYApp_shelf);
        vy_override(app, @selector(applianceCategories), (IMP)VYApp_cats);
        vy_override(app, @selector(identifierForContentAlias:), (IMP)VYApp_alias);
        vy_override(app, @selector(handleObjectSelection:userInfo:), (IMP)VYApp_select);
        vy_override(app, @selector(controllerForIdentifier:args:), (IMP)VYApp_controller);
        objc_registerClassPair(app);

        Class ctl = objc_allocateClassPair(objc_getClass("BRController"), "VYController", 0);
        class_addMethod(ctl, @selector(vyView), (IMP)VYCtl_view, "@@:");
        class_addMethod(ctl, @selector(setVyView:), (IMP)VYCtl_setView, "v@:@");
        VYCtl_init_orig        = (void *)vy_override(ctl, @selector(init), (IMP)VYCtl_init);
        VYCtl_dealloc_orig     = (void *)vy_override(ctl, @selector(dealloc), (IMP)VYCtl_dealloc);
        VYCtl_activated_orig   = (void *)vy_override(ctl, @selector(controlWasActivated), (IMP)VYCtl_activated);
        VYCtl_deactivated_orig = (void *)vy_override(ctl, @selector(controlWasDeactivated), (IMP)VYCtl_deactivated);
        VYCtl_event_orig       = (void *)vy_override(ctl, @selector(brEventAction:), (IMP)VYCtl_event);
        vy_override(ctl, @selector(recreateOnReselect), (IMP)VYCtl_recreate);
        objc_registerClassPair(ctl);

        vy_log(@"appliance registered");
        vy_legacy_nav_install();
    }
}
