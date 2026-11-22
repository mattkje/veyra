// VYRootView -- hosts the screen stack and routes the remote.
//
//   Menu        back one screen; on the first screen it leaves the app
//   hold Menu   leaves the app from anywhere
//   arrows      repeat while held
#import "VYRootView.h"
#import "VYScreens.h"
#import "VYLog.h"

@interface VYRootView () <VYNavigator>
@end

@implementation VYRootView {
    NSMutableArray *_stack;
    NSTimer *_repeat;
    VYKey _held;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        vy_scale = frame.size.height / 720.0;
        // BackRow's root layer has Mac-style geometry (y up), so UIKit layout
        // hung under it shows upside down on the TV.  Flipping here once puts
        // the whole app back.  (renderInContext screenshots ignore BackRow's
        // flip, so `make shot` flips the capture back.)
        if (NSClassFromString(@"BRWindow")) self.layer.geometryFlipped = YES;   // only under BackRow
        self.backgroundColor = VYColorBackground();
        self.clipsToBounds = YES;
        _stack = [NSMutableArray array];
        [self pushScreen:[[VYHomeScreen alloc] initWithFrame:self.bounds]];
    }
    return self;
}

- (VYScreen *)top { return _stack.lastObject; }

- (void)pushScreen:(VYScreen *)screen {
    VYScreen *prev = self.top;
    [prev screenWillDisappear];
    screen.nav = self;
    [_stack addObject:screen];
    screen.alpha = 0;
    [self addSubview:screen];
    [UIView animateWithDuration:0.25 animations:^{ screen.alpha = 1; } completion:^(BOOL f) { prev.hidden = YES; }];
    [screen screenDidAppear];
    vy_log(@"screen: %@", NSStringFromClass([screen class]));
}

- (void)popScreen {
    if (_stack.count < 2) { [self exitApp]; return; }
    VYScreen *gone = self.top;
    [gone screenWillDisappear];
    [_stack removeLastObject];
    VYScreen *back = self.top;
    back.hidden = NO;
    [UIView animateWithDuration:0.2 animations:^{ gone.alpha = 0; } completion:^(BOOL f) { [gone removeFromSuperview]; }];
    [back screenDidAppear];
}

- (void)replaceTopWithScreen:(VYScreen *)screen {
    VYScreen *gone = self.top;
    [gone screenWillDisappear];
    [_stack removeLastObject];
    screen.nav = self;
    [_stack addObject:screen];
    screen.alpha = 0;
    [self addSubview:screen];
    [UIView animateWithDuration:0.25 animations:^{ screen.alpha = 1; gone.alpha = 0; }
                     completion:^(BOOL f) { [gone removeFromSuperview]; }];
    [screen screenDidAppear];
    vy_log(@"screen: %@", NSStringFromClass([screen class]));
}

- (void)exitApp {
    for (VYScreen *s in [_stack reverseObjectEnumerator]) [s screenWillDisappear];
    if (self.onExit) self.onExit();
}

// ---- from the appliance -------------------------------------------------------------------

- (void)didAppear {}

- (void)willDisappear {
    [_repeat invalidate];
    _repeat = nil;
}

- (void)repeatTick:(NSTimer *)t { [self.top arrow:_held]; }

- (void)arrow:(VYKey)k pressed:(BOOL)pressed {
    [_repeat invalidate];
    _repeat = nil;
    if (!pressed) return;
    _held = k;
    [self.top arrow:k];
    _repeat = [NSTimer scheduledTimerWithTimeInterval:0.11 target:self selector:@selector(repeatTick:) userInfo:nil repeats:YES];
    _repeat.fireDate = [NSDate dateWithTimeIntervalSinceNow:0.42];
}

- (void)key:(VYKey)k {
    if (k == VYKeyMenuHold) { [self exitApp]; return; }
    if (k == VYKeyMenu && ![self.top handlesMenu]) { [self popScreen]; return; }
    [self.top key:k];
}
@end
