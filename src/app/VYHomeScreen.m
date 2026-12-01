#import "VYScreens.h"
#import "VYPackages.h"
#import "VYTask.h"

// Left/Right switch tabs, Up/Down move in the list, Select opens.  Up from the
// top of the list reaches the header buttons: Refresh (apt-get update; also
// Play/Pause) and Exit.
@implementation VYHomeScreen {
    VYCatalog *_catalog;
    NSArray *_tabs;                // tab ids shown: updates (only when any), available, installed, sources
    NSInteger _tab;
    NSMutableArray *_tabLabels;
    UIView *_tabUnderline;
    VYList *_list;
    VYButtonBar *_header;
    BOOL _inHeader;
    BOOL _checkedRunning;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;

        CAGradientLayer *glow = [CAGradientLayer layer];
        glow.frame = CGRectMake(0, 0, W, VYS(260));
        glow.colors = @[(id)[VYColorAccent() colorWithAlphaComponent:0.22].CGColor, (id)[UIColor clearColor].CGColor];
        [self.layer addSublayer:glow];

        UILabel *logo = VYLabel(34, YES, VYColorText());
        logo.frame = CGRectMake(VYS(64), VYS(44), VYS(300), VYS(44));
        logo.text = @"Veyra";
        [self addSubview:logo];

        _header = [[VYButtonBar alloc] initWithFrame:CGRectZero];
        _header.titles = @[@"Refresh", @"Exit"];
        CGFloat hw = 0;
        for (UIView *b in _header.subviews) hw = MAX(hw, CGRectGetMaxX(b.frame));
        _header.frame = CGRectMake(W - VYS(64) - hw, VYS(42), hw, VYS(50));
        [self addSubview:_header];

        _tabLabels = [NSMutableArray array];
        _tabUnderline = [[UIView alloc] init];
        _tabUnderline.backgroundColor = VYColorAccent();
        _tabUnderline.layer.cornerRadius = VYS(2);
        [self addSubview:_tabUnderline];

        _list = [[VYList alloc] initWithFrame:CGRectMake(VYS(40), VYS(168), W - VYS(80), frame.size.height - VYS(200))];
        _list.active = YES;
        _list.showsIcons = YES;
        [self addSubview:_list];
        [self reload];
    }
    return self;
}

- (void)reload {
    NSString *current = _tabs.count ? _tabs[_tab] : nil;   // first load: the first tab
    _catalog = [VYCatalog load];
    _tabs = _catalog.updates.count ? @[@"updates", @"available", @"installed", @"sources"]
                                   : @[@"available", @"installed", @"sources"];
    NSUInteger keep = [_tabs indexOfObject:current];
    _tab = keep == NSNotFound ? 0 : keep;
    [self buildTabs];
    [self showTab];
}

- (NSString *)titleForTab:(NSString *)t {
    if ([t isEqualToString:@"updates"]) return [NSString stringWithFormat:@"Updates (%lu)", (unsigned long)_catalog.updates.count];
    if ([t isEqualToString:@"available"]) return @"Available";
    if ([t isEqualToString:@"installed"]) return @"Installed";
    return @"Sources";
}

- (void)buildTabs {
    for (UIView *v in _tabLabels) [v removeFromSuperview];
    [_tabLabels removeAllObjects];
    CGFloat x = VYS(64);
    for (NSString *t in _tabs) {
        UILabel *l = VYLabel(22, YES, VYColorDim());
        l.text = [self titleForTab:t];
        CGFloat w = [l.text sizeWithAttributes:@{NSFontAttributeName: l.font}].width;
        l.frame = CGRectMake(x, VYS(110), w, VYS(32));
        [self addSubview:l];
        [_tabLabels addObject:l];
        x += w + VYS(40);
    }
}

- (void)layoutTabs:(BOOL)animated {
    void (^apply)(void) = ^{
        for (NSUInteger i = 0; i < self->_tabLabels.count; i++)
            ((UILabel *)self->_tabLabels[i]).textColor = (NSInteger)i == self->_tab ? VYColorText() : VYColorDim();
        CGRect f = ((UIView *)self->_tabLabels[self->_tab]).frame;
        self->_tabUnderline.frame = CGRectMake(f.origin.x, CGRectGetMaxY(f) + VYS(4), f.size.width, VYS(4));
    };
    if (animated) [UIView animateWithDuration:0.2 animations:apply];
    else apply();
}

static NSDictionary *vy_row(VYPackage *p, NSString *tab) {
    NSString *detail = p.version, *subtitle = p.summary ?: p.ident;
    UIColor *color = nil;
    if ([tab isEqualToString:@"updates"]) {
        detail = [NSString stringWithFormat:@"%@ → %@", p.installedVersion, p.version];
        color = VYColorAccent();
    } else if ([tab isEqualToString:@"installed"] && p.updatable) {
        detail = [NSString stringWithFormat:@"Update: %@", p.version];
        color = VYColorAccent();
    } else if ([tab isEqualToString:@"installed"]) {
        detail = p.installedVersion;
    }
    NSMutableDictionary *d = [@{@"title": p.name ?: p.ident, @"subtitle": subtitle, @"detail": detail ?: @"", @"package": p} mutableCopy];
    if (color) d[@"detailColor"] = color;
    if (p.iconURL) d[@"icon"] = p.iconURL;
    return d;
}

- (void)showTab {
    NSString *t = _tabs[_tab];
    NSMutableArray *rows = [NSMutableArray array];
    if ([t isEqualToString:@"sources"]) {
        [rows addObject:@{@"title": @"Add Source…", @"subtitle": @"A repo on your network, e.g. http://192.168.1.10:8098", @"add": @YES,
                          @"glyph": @"+", @"tint": VYColorAccent()}];
        for (VYSource *s in _catalog.sources) {
            if (s.forIPhone) continue;
            NSString *count = s.packageCount ? [NSString stringWithFormat:@"%ld package%@", (long)s.packageCount, s.packageCount == 1 ? @"" : @"s"]
                                             : @"Not fetched yet";
            [rows addObject:@{@"title": s.displayName, @"subtitle": s.removable ? s.url : [s.url stringByAppendingString:@"  ·  system"],
                              @"detail": count, @"source": s, @"icon": s.iconURL}];
        }
        _list.emptyText = nil;
    } else {
        NSArray *pkgs = [t isEqualToString:@"updates"] ? _catalog.updates
                      : [t isEqualToString:@"installed"] ? _catalog.installed : _catalog.available;
        if ([t isEqualToString:@"updates"] && pkgs.count > 1) {
            long long size = 0;
            for (VYPackage *p in pkgs) size += p.downloadSize;
            [rows addObject:@{@"title": @"Update All", @"glyph": [NSString stringWithFormat:@"%lu", (unsigned long)pkgs.count],
                              @"tint": VYColorAccent(), @"updateAll": @YES, @"detail": size ? VYSizeString(size) : @"",
                              @"subtitle": [[pkgs valueForKey:@"name"] componentsJoinedByString:@", "]}];
        }
        for (VYPackage *p in pkgs) [rows addObject:vy_row(p, t)];
        _list.emptyText = [t isEqualToString:@"available"]
            ? @"Nothing new to install. Add a source in Sources, or press Play/Pause to refresh."
            : @"Nothing here yet.";
    }
    _list.index = 0;
    _list.items = rows;
    [self layoutTabs:YES];
}

- (void)setInHeader:(BOOL)on {
    _inHeader = on;
    _header.active = on;
    _list.active = !on;
}

- (void)arrow:(VYKey)k {
    if (_inHeader) {
        if (k == VYKeyLeft) [_header move:-1];
        else if (k == VYKeyRight) [_header move:1];
        else if (k == VYKeyDown) [self setInHeader:NO];
        return;
    }
    if (k == VYKeyUp) { if (![_list move:-1]) [self setInHeader:YES]; }
    else if (k == VYKeyDown) [_list move:1];
    else {
        NSInteger n = _tab + (k == VYKeyRight ? 1 : -1);
        if (n < 0 || n >= (NSInteger)_tabs.count) return;
        _tab = n;
        [self showTab];
    }
}

- (void)key:(VYKey)k {
    if (k == VYKeyPlayPause) { VYRunTask(self, @"update", @"Refreshing Sources", NO); return; }
    if (k != VYKeySelect) return;
    if (_inHeader) {
        if (_header.index == 0) VYRunTask(self, @"update", @"Refreshing Sources", NO);
        else [self.nav exitApp];
        return;
    }
    NSDictionary *item = _list.focusedItem;
    if (!item) return;
    if (item[@"updateAll"]) {
        NSArray *ids = [_catalog.updates valueForKey:@"ident"];
        VYRunTask(self, [@"install " stringByAppendingString:[ids componentsJoinedByString:@" "]],
                  [NSString stringWithFormat:@"Updating %lu Packages", (unsigned long)ids.count], NO);
    } else if (item[@"package"]) {
        [self.nav pushScreen:[[VYPackageScreen alloc] initWithFrame:self.bounds package:item[@"package"]]];
    } else if (item[@"add"]) {
        [self.nav pushScreen:[[VYKeyboardScreen alloc] initWithFrame:self.bounds]];
    } else if (item[@"source"]) {
        VYSource *s = item[@"source"];
        __weak VYHomeScreen *w = self;
        if (!s.removable) {
            [self.nav pushScreen:[[VYConfirmScreen alloc] initWithFrame:self.bounds title:s.displayName
                message:@"This source was set up outside Veyra (in its own file under /etc/apt/sources.list.d), so it is not removed here."
                buttons:@[@"OK"] handler:^(NSInteger c) { [w.nav popScreen]; }]];
            return;
        }
        [self.nav pushScreen:[[VYConfirmScreen alloc] initWithFrame:self.bounds title:[NSString stringWithFormat:@"Remove %@?", s.displayName]
            message:@"Its packages stay installed, but Veyra will no longer offer them or their updates."
            buttons:@[@"Remove Source", @"Cancel"] handler:^(NSInteger c) {
                VYHomeScreen *me = w;
                if (c == 0) VYRunTask(me, [@"remove-source " stringByAppendingString:s.url], @"Removing Source", YES);
                else [me.nav popScreen];
            }]];
    }
}

- (void)screenDidAppear {
    [self reload];
    // Reopened while the helper is still busy: show that task.
    if (!_checkedRunning) {
        _checkedRunning = YES;
        VYTask *t = [VYTask running];
        if (t) [self.nav pushScreen:[[VYTaskScreen alloc] initWithFrame:self.bounds task:t title:@"Working…"]];
    }
}
@end
