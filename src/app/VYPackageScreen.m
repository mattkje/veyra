#import "VYScreens.h"
#import "VYPackages.h"
#import "VYImages.h"

// Packages the main menu needs (veyra-helper refuses to remove them; this only
// keeps the button away).
static BOOL vy_protected(NSString *ident) {
    return [@[@"beigelist", @"mobilesubstrate", @"com.saurik.substrate.safemode", @"com.saurik.afc2d",
              @"io.github.mattkje.veyra", @"apt7", @"apt7-lib", @"dpkg"] containsObject:ident];
}

#define SHOT_W VYS(320)
#define SHOT_H VYS(180)
#define SHOT_GAP VYS(28)

// Icon, name and buttons at the top; the description, and What's New when the
// package's depiction has one; screenshots along the bottom.  Down from the
// buttons reaches the screenshots, Select on one shows it full screen.
@implementation VYPackageScreen {
    VYPackage *_pkg;
    VYButtonBar *_buttons;
    NSArray *_actions;              // request verb per button, or "back"
    UILabel *_details, *_newTitle, *_newText;
    CAGradientLayer *_glow;
    UIView *_strip, *_stripContent, *_shotFocus;
    NSArray *_shots;                // URLs
    NSMutableArray *_shotViews;
    NSInteger _shot;
    BOOL _inShots;
}

- (instancetype)initWithFrame:(CGRect)frame package:(VYPackage *)pkg {
    if ((self = [super initWithFrame:frame])) {
        _pkg = pkg;
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;

        _glow = [CAGradientLayer layer];
        _glow.frame = CGRectMake(0, 0, W, VYS(320));
        _glow.colors = @[(id)[VYColorAccent() colorWithAlphaComponent:0.25].CGColor, (id)[UIColor clearColor].CGColor];
        [self.layer addSublayer:_glow];

        VYIconView *icon = [[VYIconView alloc] initWithFrame:CGRectMake(VYS(64), VYS(56), VYS(150), VYS(150))];
        [icon setName:pkg.name url:pkg.iconURL];
        [self addSubview:icon];

        CGFloat x = VYS(64 + 150 + 36), cw = W - x - VYS(64);
        UILabel *section = VYLabel(15, YES, VYColorAccent());
        section.frame = CGRectMake(x, VYS(58), cw, VYS(22));
        section.text = [pkg.section uppercaseString];
        [self addSubview:section];

        UILabel *title = VYLabel(42, YES, VYColorText());
        title.frame = CGRectMake(x, VYS(78), cw, VYS(54));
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
        m.frame = CGRectMake(x, VYS(132), cw, VYS(26));
        m.text = [meta componentsJoinedByString:@"  ·  "];
        [self addSubview:m];

        NSMutableArray *titles = [NSMutableArray array], *actions = [NSMutableArray array];
        if (!pkg.installed) { [titles addObject:@"Install"]; [actions addObject:@"install"]; }
        if (pkg.updatable) { [titles addObject:[@"Update to " stringByAppendingString:pkg.version]]; [actions addObject:@"install"]; }
        if (pkg.installed && !vy_protected(pkg.ident)) { [titles addObject:@"Remove"]; [actions addObject:@"remove"]; }
        if (!titles.count) { [titles addObject:@"Back"]; [actions addObject:@"back"]; }
        _actions = actions;
        _buttons = [[VYButtonBar alloc] initWithFrame:CGRectMake(x, VYS(166), cw, VYS(50))];
        _buttons.titles = titles;
        _buttons.active = YES;
        [self addSubview:_buttons];

        UILabel *summary = VYLabel(22, YES, VYColorText());
        summary.frame = CGRectMake(VYS(64), VYS(250), VYS(760), VYS(30));
        summary.text = pkg.summary;
        [self addSubview:summary];

        _details = VYLabel(18, NO, [UIColor colorWithWhite:0.85 alpha:1]);
        _details.text = pkg.details;
        [self addSubview:_details];

        // What's New, beside the description (filled in from the depiction).
        _newTitle = VYLabel(15, YES, VYColorAccent());
        _newTitle.frame = CGRectMake(VYS(868), VYS(254), W - VYS(868 + 64), VYS(22));
        [self addSubview:_newTitle];
        _newText = VYLabel(17, NO, VYColorDim());
        [self addSubview:_newText];

        UILabel *ident = VYLabel(14, NO, VYColorDim());
        ident.frame = CGRectMake(VYS(64), frame.size.height - VYS(44), W - VYS(128), VYS(20));
        ident.text = pkg.sourceName ? [NSString stringWithFormat:@"%@  ·  from %@", pkg.ident, pkg.sourceName] : pkg.ident;
        [self addSubview:ident];

        [self layoutText];
        if (pkg.depictionURL) {
            __weak VYPackageScreen *w = self;
            VYLoadDepiction(pkg.depictionURL, ^(VYDepiction *d) { [w showDepiction:d]; });
        }
    }
    return self;
}

// The description gets the room the screenshots leave.
- (void)layoutText {
    CGFloat bottom = _shots.count ? VYS(440) : self.bounds.size.height - VYS(70);
    CGFloat lineH = _details.font.lineHeight;
    _details.numberOfLines = MAX(1, (NSInteger)floor((bottom - VYS(290)) / lineH));
    CGSize fit = [_details sizeThatFits:CGSizeMake(VYS(760), CGFLOAT_MAX)];
    _details.frame = CGRectMake(VYS(64), VYS(290), VYS(760), MIN(fit.height, _details.numberOfLines * lineH));

    if (_newText.text.length) {
        CGFloat w = _newTitle.frame.size.width;
        _newText.numberOfLines = MAX(1, (NSInteger)floor((bottom - VYS(284)) / _newText.font.lineHeight));
        CGSize nf = [_newText sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)];
        _newText.frame = CGRectMake(_newTitle.frame.origin.x, VYS(282), w, MIN(nf.height, _newText.numberOfLines * _newText.font.lineHeight));
    }
}

- (void)showDepiction:(VYDepiction *)d {
    if (!d) return;
    if (d.tint) _glow.colors = @[(id)[d.tint colorWithAlphaComponent:0.25].CGColor, (id)[UIColor clearColor].CGColor];
    if (d.latestChanges.length) {
        _newTitle.text = [[NSString stringWithFormat:@"What's New in %@", d.latestVersion] uppercaseString];
        _newText.text = d.latestChanges;
    }
    if (d.screenshots.count) [self buildStrip:d.screenshots];
    [UIView animateWithDuration:0.2 animations:^{ [self layoutText]; }];
}

// ---- screenshots ---------------------------------------------------------------------------

- (void)buildStrip:(NSArray *)urls {
    _shots = urls;
    CGFloat W = self.bounds.size.width;
    // Taller than the thumbnails: room for the focused one to grow.
    _strip = [[UIView alloc] initWithFrame:CGRectMake(0, VYS(450), W, SHOT_H + VYS(40))];
    _strip.clipsToBounds = YES;
    _strip.alpha = 0;
    [self addSubview:_strip];
    _stripContent = [[UIView alloc] initWithFrame:_strip.bounds];
    [_strip addSubview:_stripContent];

    _shotFocus = [[UIView alloc] init];
    _shotFocus.backgroundColor = [UIColor whiteColor];
    _shotFocus.layer.cornerRadius = VYS(16);
    _shotFocus.hidden = YES;
    [_stripContent addSubview:_shotFocus];

    _shotViews = [NSMutableArray array];
    for (NSUInteger i = 0; i < urls.count; i++) {
        UIView *v = [[UIView alloc] initWithFrame:CGRectMake(VYS(64) + i * (SHOT_W + SHOT_GAP), VYS(20), SHOT_W, SHOT_H)];
        v.layer.cornerRadius = VYS(12);
        v.layer.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06].CGColor;
        [_stripContent addSubview:v];
        [_shotViews addObject:v];
        __weak UIView *wv = v;
        VYLoadImage(urls[i], CGSizeMake(SHOT_W, SHOT_H), VYImageFill, VYS(12), ^(UIImage *img) {
            if (!img) return;
            wv.layer.contents = (id)img.CGImage;
            wv.layer.backgroundColor = [UIColor clearColor].CGColor;
        });
    }
    [UIView animateWithDuration:0.25 animations:^{ self->_strip.alpha = 1; }];
}

- (void)layoutStrip {
    UIView *v = _shotViews[_shot];
    _shotFocus.hidden = !_inShots;
    _shotFocus.frame = CGRectInset(v.frame, -VYS(6), -VYS(6));
    for (UIView *s in _shotViews)
        s.transform = (_inShots && s == v) ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
    _shotFocus.transform = _inShots ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
    // Keep the focused one in view, one thumbnail in from the edge when it can be.
    CGFloat W = _strip.bounds.size.width, total = VYS(64) * 2 + _shotViews.count * (SHOT_W + SHOT_GAP) - SHOT_GAP;
    CGFloat want = v.frame.origin.x - VYS(64) - (_shot > 0 ? (SHOT_W + SHOT_GAP) * 0.5 : 0);
    CGFloat shift = MAX(0, MIN(total - W, want));
    CGRect f = _stripContent.frame;
    f.origin.x = -shift;
    f.size.width = MAX(W, total);
    _stripContent.frame = f;
}

- (void)setInShots:(BOOL)on {
    _inShots = on;
    _buttons.active = !on;
    [UIView animateWithDuration:0.18 animations:^{ [self layoutStrip]; }];
}

// ---- remote ----------------------------------------------------------------------------------

- (void)arrow:(VYKey)k {
    if (_inShots) {
        if (k == VYKeyUp) { [self setInShots:NO]; return; }
        NSInteger n = _shot + (k == VYKeyRight ? 1 : k == VYKeyLeft ? -1 : 0);
        if (n == _shot || n < 0 || n >= (NSInteger)_shotViews.count) return;
        _shot = n;
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ [self layoutStrip]; } completion:nil];
        return;
    }
    if (k == VYKeyLeft) [_buttons move:-1];
    else if (k == VYKeyRight) [_buttons move:1];
    else if (k == VYKeyDown && _shotViews.count) [self setInShots:YES];
}

- (void)key:(VYKey)k {
    if (k != VYKeySelect) return;
    if (_inShots) {
        [self.nav pushScreen:[[VYScreenshotScreen alloc] initWithFrame:self.bounds urls:_shots index:_shot]];
        return;
    }
    NSString *action = _actions[_buttons.index];
    if ([action isEqualToString:@"back"]) { [self.nav popScreen]; return; }
    NSString *request = [NSString stringWithFormat:@"%@ %@", action, _pkg.ident];
    if ([action isEqualToString:@"install"]) {
        VYRunPackageTask(self, request, [NSString stringWithFormat:@"%@ %@", _pkg.installed ? @"Updating" : @"Installing", _pkg.name], YES, _pkg);
        return;
    }
    __weak VYPackageScreen *w = self;
    NSString *name = _pkg.name;
    VYPackage *pkg = _pkg;
    [self.nav pushScreen:[[VYConfirmScreen alloc] initWithFrame:self.bounds title:[NSString stringWithFormat:@"Remove %@?", name]
        message:@"It is uninstalled from the Apple TV. You can install it again from Available."
        buttons:@[@"Remove", @"Cancel"] handler:^(NSInteger c) {
            VYPackageScreen *me = w;
            if (c == 0) VYRunPackageTask(me, request, [@"Removing " stringByAppendingString:name], YES, pkg);
            else [me.nav popScreen];
        }]];
}
@end

// ---- full screen ------------------------------------------------------------------------------

// One screenshot at a time, as large as the screen allows; Left/Right page.
@implementation VYScreenshotScreen {
    NSArray *_urls;
    NSInteger _index;
    UIView *_image;
    UIView *_dots;
}

- (instancetype)initWithFrame:(CGRect)frame urls:(NSArray *)urls index:(NSInteger)index {
    if ((self = [super initWithFrame:frame])) {
        _urls = urls;
        _index = index;
        self.backgroundColor = [UIColor blackColor];
        _image = [[UIView alloc] initWithFrame:CGRectZero];
        [self addSubview:_image];
        _dots = [[UIView alloc] initWithFrame:CGRectZero];
        [self addSubview:_dots];
        [self show];
    }
    return self;
}

- (void)show {
    CGRect b = self.bounds;
    CGSize area = CGSizeMake(b.size.width - VYS(96), b.size.height - VYS(96));
    NSString *url = _urls[_index];
    __weak VYScreenshotScreen *w = self;
    _image.alpha = 0.3;
    VYLoadImage(url, area, VYImageFit, VYS(14), ^(UIImage *img) {
        VYScreenshotScreen *me = w;
        if (!me || ![me->_urls[me->_index] isEqualToString:url]) return;
        if (!img) { me->_image.layer.contents = nil; return; }
        CGSize s = img.size;
        me->_image.frame = CGRectMake((b.size.width - s.width) / 2, (b.size.height - VYS(30) - s.height) / 2, s.width, s.height);
        me->_image.layer.contents = (id)img.CGImage;
        [UIView animateWithDuration:0.18 animations:^{ me->_image.alpha = 1; }];
    });

    // Page dots.
    for (UIView *d in _dots.subviews) [d removeFromSuperview];
    CGFloat dot = VYS(10), gap = VYS(14), width = _urls.count * dot + (_urls.count - 1) * gap;
    _dots.frame = CGRectMake((b.size.width - width) / 2, b.size.height - VYS(36), width, dot);
    for (NSUInteger i = 0; i < _urls.count; i++) {
        UIView *d = [[UIView alloc] initWithFrame:CGRectMake(i * (dot + gap), 0, dot, dot)];
        d.layer.cornerRadius = dot / 2;
        d.backgroundColor = [UIColor colorWithWhite:1 alpha:(NSInteger)i == _index ? 0.9 : 0.25];
        [_dots addSubview:d];
    }
}

- (void)arrow:(VYKey)k {
    NSInteger n = _index + (k == VYKeyRight ? 1 : k == VYKeyLeft ? -1 : 0);
    if (n == _index || n < 0 || n >= (NSInteger)_urls.count) return;
    _index = n;
    [self show];
}

- (void)key:(VYKey)k {
    if (k == VYKeySelect) [self.nav popScreen];
}
@end
