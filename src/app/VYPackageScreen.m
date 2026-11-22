#import "VYScreens.h"
#import "VYPackages.h"

// Packages the main menu needs (veyra-helper refuses to remove them; this only
// keeps the button away).
static BOOL vy_protected(NSString *ident) {
    return [@[@"beigelist", @"mobilesubstrate", @"com.saurik.substrate.safemode", @"com.saurik.afc2d",
              @"io.github.mattkje.veyra", @"apt7", @"apt7-lib", @"dpkg"] containsObject:ident];
}

@implementation VYPackageScreen {
    VYPackage *_pkg;
    VYButtonBar *_buttons;
    NSArray *_actions;              // request verb per button, or "back"
}

- (instancetype)initWithFrame:(CGRect)frame package:(VYPackage *)pkg {
    if ((self = [super initWithFrame:frame])) {
        _pkg = pkg;
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;

        CAGradientLayer *glow = [CAGradientLayer layer];
        glow.frame = CGRectMake(0, 0, W, VYS(300));
        glow.colors = @[(id)[VYColorAccent() colorWithAlphaComponent:0.25].CGColor, (id)[UIColor clearColor].CGColor];
        [self.layer addSublayer:glow];

        UILabel *section = VYLabel(16, YES, VYColorAccent());
        section.frame = CGRectMake(VYS(64), VYS(64), VYS(800), VYS(22));
        section.text = [pkg.section uppercaseString];
        [self addSubview:section];

        UILabel *title = VYLabel(44, YES, VYColorText());
        title.frame = CGRectMake(VYS(64), VYS(88), W - VYS(128), VYS(56));
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.6;
        title.text = pkg.name;
        [self addSubview:title];

        NSMutableArray *meta = [NSMutableArray array];
        if (pkg.installed) [meta addObject:[@"Installed " stringByAppendingString:pkg.installedVersion]];
        if (!pkg.installed || pkg.updatable) [meta addObject:[(pkg.updatable ? @"New " : @"Version ") stringByAppendingString:pkg.version]];
        if (pkg.author.length) [meta addObject:pkg.author];
        if (pkg.downloadSize) [meta addObject:VYSizeString(pkg.downloadSize)];
        UILabel *m = VYLabel(18, NO, VYColorDim());
        m.frame = CGRectMake(VYS(64), VYS(150), W - VYS(128), VYS(26));
        m.text = [meta componentsJoinedByString:@"  ·  "];
        [self addSubview:m];

        UILabel *summary = VYLabel(22, YES, VYColorText());
        summary.frame = CGRectMake(VYS(64), VYS(200), VYS(760), VYS(30));
        summary.text = pkg.summary;
        [self addSubview:summary];

        UILabel *details = VYLabel(18, NO, [UIColor colorWithWhite:0.85 alpha:1]);
        details.numberOfLines = 7;
        details.frame = CGRectMake(VYS(64), VYS(238), VYS(760), VYS(170));
        details.text = pkg.details;
        [details sizeToFit];
        CGRect f = details.frame; f.size.width = VYS(760); f.size.height = MIN(f.size.height, VYS(170)); details.frame = f;
        [self addSubview:details];

        UILabel *ident = VYLabel(14, NO, VYColorDim());
        ident.frame = CGRectMake(VYS(64), frame.size.height - VYS(56), W - VYS(128), VYS(20));
        ident.text = pkg.sourceName ? [NSString stringWithFormat:@"%@  ·  from %@", pkg.ident, pkg.sourceName] : pkg.ident;
        [self addSubview:ident];

        NSMutableArray *titles = [NSMutableArray array], *actions = [NSMutableArray array];
        if (!pkg.installed) { [titles addObject:@"Install"]; [actions addObject:@"install"]; }
        if (pkg.updatable) { [titles addObject:[@"Update to " stringByAppendingString:pkg.version]]; [actions addObject:@"install"]; }
        if (pkg.installed && !vy_protected(pkg.ident)) { [titles addObject:@"Remove"]; [actions addObject:@"remove"]; }
        if (!titles.count) { [titles addObject:@"Back"]; [actions addObject:@"back"]; }
        _actions = actions;
        _buttons = [[VYButtonBar alloc] initWithFrame:CGRectMake(VYS(64), VYS(440), W - VYS(128), VYS(60))];
        _buttons.titles = titles;
        _buttons.active = YES;
        [self addSubview:_buttons];
    }
    return self;
}

- (void)arrow:(VYKey)k {
    if (k == VYKeyLeft) [_buttons move:-1];
    else if (k == VYKeyRight) [_buttons move:1];
}

- (void)key:(VYKey)k {
    if (k != VYKeySelect) return;
    NSString *action = _actions[_buttons.index];
    if ([action isEqualToString:@"back"]) { [self.nav popScreen]; return; }
    NSString *request = [NSString stringWithFormat:@"%@ %@", action, _pkg.ident];
    if ([action isEqualToString:@"install"]) {
        VYRunTask(self, request, [NSString stringWithFormat:@"%@ %@", _pkg.installed ? @"Updating" : @"Installing", _pkg.name], YES);
        return;
    }
    __weak VYPackageScreen *w = self;
    NSString *name = _pkg.name;
    [self.nav pushScreen:[[VYConfirmScreen alloc] initWithFrame:self.bounds title:[NSString stringWithFormat:@"Remove %@?", name]
        message:@"It is uninstalled from the Apple TV. You can install it again from Available."
        buttons:@[@"Remove", @"Cancel"] handler:^(NSInteger c) {
            VYPackageScreen *me = w;
            if (c == 0) VYRunTask(me, request, [@"Removing " stringByAppendingString:name], YES);
            else [me.nav popScreen];
        }]];
}
@end
