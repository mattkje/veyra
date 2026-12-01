#import "VYScreens.h"
#import "VYTask.h"
#import "VYPackages.h"

void VYRunPackageTask(VYScreen *from, NSString *request, NSString *title, BOOL replace, VYPackage *package) {
    NSString *error;
    VYTask *t = [VYTask submit:request error:&error];
    VYTaskScreen *ts = t ? [[VYTaskScreen alloc] initWithFrame:from.bounds task:t title:title] : nil;
    if (package) [ts setIconName:package.name url:package.iconURL];
    VYScreen *next = ts ?: [[VYConfirmScreen alloc] initWithFrame:from.bounds title:@"Couldn't start" message:error
                                                         buttons:@[@"OK"] handler:nil];
    if (replace) [from.nav replaceTopWithScreen:next];
    else [from.nav pushScreen:next];
}

void VYRunTask(VYScreen *from, NSString *request, NSString *title, BOOL replace) {
    VYRunPackageTask(from, request, title, replace, nil);
}

// Polls the helper twice a second.  Menu leaves while it runs; the task goes
// on, and Veyra shows it again when reopened.
@implementation VYTaskScreen {
    VYTask *_task;
    UILabel *_title, *_state, *_log;
    UIView *_bar, *_barFill;
    VYIconView *_icon;
    VYButtonBar *_buttons;
    NSTimer *_timer;
    BOOL _finished, _restart;
}

- (instancetype)initWithFrame:(CGRect)frame task:(VYTask *)task title:(NSString *)title {
    if ((self = [super initWithFrame:frame])) {
        _task = task;
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;

        _title = VYLabel(36, YES, VYColorText());
        _title.frame = CGRectMake(VYS(64), VYS(60), W - VYS(128), VYS(46));
        _title.text = title;
        [self addSubview:_title];
        _state = VYLabel(18, YES, VYColorAccent());
        _state.frame = CGRectMake(VYS(64), VYS(110), W - VYS(128), VYS(26));
        [self addSubview:_state];

        // Progress: a segment sliding along while apt runs, full when it's done.
        _bar = [[UIView alloc] initWithFrame:CGRectMake(VYS(64), VYS(150), W - VYS(128), VYS(6))];
        _bar.layer.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
        _bar.layer.cornerRadius = VYS(3);
        _bar.clipsToBounds = YES;
        [self addSubview:_bar];
        _barFill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _bar.bounds.size.width * 0.25, VYS(6))];
        _barFill.layer.backgroundColor = VYColorAccent().CGColor;
        _barFill.layer.cornerRadius = VYS(3);
        [_bar addSubview:_barFill];

        UIView *box = [[UIView alloc] initWithFrame:CGRectMake(VYS(64), VYS(176), W - VYS(128), VYS(384))];
        box.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
        box.layer.cornerRadius = VYS(14);
        box.clipsToBounds = YES;
        [self addSubview:box];
        _log = VYLabel(15, NO, [UIColor colorWithWhite:0.8 alpha:1]);
        _log.numberOfLines = 0;
        _log.frame = CGRectInset(box.bounds, VYS(20), VYS(16));
        [box addSubview:_log];

        _buttons = [[VYButtonBar alloc] initWithFrame:CGRectMake(VYS(64), VYS(590), W - VYS(128), VYS(60))];
        _buttons.hidden = YES;
        [self addSubview:_buttons];
        [self tick];
    }
    return self;
}

- (void)setIconName:(NSString *)name url:(NSString *)url {
    if (!_icon) {
        _icon = [[VYIconView alloc] initWithFrame:CGRectMake(VYS(64), VYS(52), VYS(80), VYS(80))];
        [self addSubview:_icon];
        CGFloat x = VYS(64 + 80 + 24);
        for (UIView *v in @[_title, _state]) { CGRect f = v.frame; f.size.width -= x - f.origin.x; f.origin.x = x; v.frame = f; }
    }
    [_icon setName:name url:url];
}

- (void)slide {
    if (_finished || [_barFill.layer animationForKey:@"slide"]) return;
    CGFloat w = _bar.bounds.size.width, seg = _barFill.bounds.size.width;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
    a.fromValue = @(-seg / 2);
    a.toValue = @(w + seg / 2);
    a.duration = 1.4;
    a.repeatCount = HUGE_VALF;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_barFill.layer addAnimation:a forKey:@"slide"];
}

- (void)screenDidAppear {
    [_timer invalidate];
    if (!_finished) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick) userInfo:nil repeats:YES];
        [self slide];
    }
}
- (void)screenWillDisappear { [_timer invalidate]; _timer = nil; [_barFill.layer removeAnimationForKey:@"slide"]; }

// The last lines that fit the box.
- (void)showLog:(NSString *)log {
    NSArray *lines = [[log stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsSeparatedByString:@"\n"];
    NSUInteger keep = 17;
    if (lines.count > keep) lines = [lines subarrayWithRange:NSMakeRange(lines.count - keep, keep)];
    _log.text = [lines componentsJoinedByString:@"\n"];
    CGRect f = _log.frame;
    f.size.height = [_log sizeThatFits:CGSizeMake(f.size.width, CGFLOAT_MAX)].height;
    f.size.height = MIN(f.size.height, _log.superview.bounds.size.height - VYS(32));
    _log.frame = f;
}

// Turns the helper's refusals into a plain sentence.
static NSString *vy_failure(int code, NSString *log) {
    for (NSString *line in [log componentsSeparatedByString:@"\n"].reverseObjectEnumerator)
        if ([line hasPrefix:@"veyra-helper: "]) return [line substringFromIndex:14];
    for (NSString *line in [log componentsSeparatedByString:@"\n"].reverseObjectEnumerator)
        if ([line hasPrefix:@"E: "]) return [line substringFromIndex:3];
    return [NSString stringWithFormat:@"Failed (apt exit code %d)", code];
}

- (void)tick {
    [_task refresh];
    if (_task.log) [self showLog:_task.log];
    switch (_task.state) {
        case VYTaskWaiting: {
            _state.text = @"Waiting for the helper…";
            if (_task.age > 15) {
                _state.textColor = VYColorDanger();
                _state.text = @"The helper hasn't started. Restarting the Apple TV usually fixes this.";
            }
            break;
        }
        case VYTaskRunning: {
            _state.textColor = VYColorAccent();     // after a slow start's warning
            int dots = (int)(_task.age * 2) % 4;
            _state.text = [@"Working" stringByPaddingToLength:7 + dots withString:@"." startingAtIndex:0];
            break;
        }
        case VYTaskDone: {
            [_timer invalidate];
            _timer = nil;
            _finished = YES;
            BOOL ok = _task.exitCode == 0;
            _state.textColor = ok ? VYColorAccent() : VYColorDanger();
            _state.text = ok ? @"Done" : vy_failure(_task.exitCode, _task.log);
            [_barFill.layer removeAnimationForKey:@"slide"];
            _barFill.layer.backgroundColor = (ok ? VYColorAccent() : VYColorDanger()).CGColor;
            _barFill.frame = _bar.bounds;
            // A changed app shows up once the main menu restarts.
            _restart = ok && ([_task.request hasPrefix:@"install "] || [_task.request hasPrefix:@"remove "]);
            _buttons.titles = _restart ? @[@"Restart Main Menu", @"Later"] : @[@"OK"];
            _buttons.active = YES;
            _buttons.hidden = NO;
            break;
        }
    }
}

- (void)arrow:(VYKey)k {
    if (!_finished) return;
    if (k == VYKeyLeft) [_buttons move:-1];
    else if (k == VYKeyRight) [_buttons move:1];
}

- (void)key:(VYKey)k {
    if (k != VYKeySelect || !_finished) return;
    if (_restart && _buttons.index == 0) {
        // AppleTV.app quits and is relaunched by the system, loading the new appliances.
        exit(0);
    }
    [self.nav popScreen];
}
@end
