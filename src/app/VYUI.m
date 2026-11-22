#import "VYUI.h"

CGFloat vy_scale = 1;

UIColor *VYColorBackground(void) { return [UIColor colorWithRed:0.055 green:0.047 blue:0.086 alpha:1]; }   // #0E0C16
UIColor *VYColorAccent(void)     { return [UIColor colorWithRed:0.545 green:0.361 blue:0.965 alpha:1]; }   // #8B5CF6
UIColor *VYColorText(void)       { return [UIColor colorWithWhite:0.96 alpha:1]; }
UIColor *VYColorDim(void)        { return [UIColor colorWithWhite:0.62 alpha:1]; }
UIColor *VYColorDanger(void)     { return [UIColor colorWithRed:0.94 green:0.33 blue:0.33 alpha:1]; }

// Named fonts only: inside AppleTV.app the generic system font resolves to no
// glyphs at all.  Avenir Next and Helvetica Neue ship on the Apple TV 3.
UIFont *VYFont(CGFloat size, BOOL bold) {
    UIFont *f = [UIFont fontWithName:bold ? @"AvenirNext-DemiBold" : @"AvenirNext-Regular" size:VYS(size)];
    if (!f) f = [UIFont fontWithName:bold ? @"HelveticaNeue-Medium" : @"HelveticaNeue" size:VYS(size)];
    return f;
}

UILabel *VYLabel(CGFloat size, BOOL bold, UIColor *color) {
    UILabel *l = [[UILabel alloc] init];
    l.font = VYFont(size, bold);
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

NSString *VYSizeString(long long bytes) {
    if (bytes >= 1024 * 1024) return [NSString stringWithFormat:@"%.1f MB", bytes / 1048576.0];
    if (bytes >= 1024) return [NSString stringWithFormat:@"%lld KB", bytes / 1024];
    return [NSString stringWithFormat:@"%lld bytes", bytes];
}

@implementation VYScreen
- (void)screenDidAppear {}
- (void)screenWillDisappear {}
- (void)arrow:(VYKey)k {}
- (void)key:(VYKey)k {}
- (BOOL)handlesMenu { return NO; }
@end

// ---- list ---------------------------------------------------------------------------------

#define ROW_H VYS(68)

@implementation VYList {
    UIView *_content, *_focus;
    NSMutableArray *_rows;
    UILabel *_empty;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        _content = [[UIView alloc] initWithFrame:self.bounds];
        [self addSubview:_content];
        _focus = [[UIView alloc] initWithFrame:CGRectMake(0, 0, frame.size.width, ROW_H - VYS(6))];
        _focus.backgroundColor = [UIColor whiteColor];
        _focus.layer.cornerRadius = VYS(12);
        _focus.hidden = YES;
        [_content addSubview:_focus];
        _rows = [NSMutableArray array];
        _empty = VYLabel(20, NO, VYColorDim());
        _empty.frame = CGRectMake(VYS(24), VYS(20), frame.size.width - VYS(48), VYS(80));
        _empty.numberOfLines = 3;
        [self addSubview:_empty];
    }
    return self;
}

- (UIView *)rowFor:(NSDictionary *)item at:(NSUInteger)i {
    CGFloat W = self.bounds.size.width;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, i * ROW_H, W, ROW_H - VYS(6))];
    UILabel *t = VYLabel(21, YES, VYColorText());
    t.frame = CGRectMake(VYS(24), VYS(8), W * 0.68, VYS(28));
    t.text = item[@"title"];
    t.tag = 1;
    [row addSubview:t];
    UILabel *s = VYLabel(15, NO, VYColorDim());
    s.frame = CGRectMake(VYS(24), VYS(36), W * 0.68, VYS(20));
    s.text = item[@"subtitle"];
    s.tag = 2;
    [row addSubview:s];
    UILabel *d = VYLabel(16, YES, item[@"detailColor"] ?: VYColorDim());
    d.frame = CGRectMake(W * 0.68, VYS(8), W * 0.32 - VYS(24), ROW_H - VYS(22));
    d.textAlignment = NSTextAlignmentRight;
    d.text = item[@"detail"];
    d.tag = 3;
    [row addSubview:d];
    return row;
}

- (void)setItems:(NSArray *)items {
    _items = [items copy];
    for (UIView *r in _rows) [r removeFromSuperview];
    [_rows removeAllObjects];
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *r = [self rowFor:items[i] at:i];
        [_content addSubview:r];
        [_rows addObject:r];
    }
    _empty.text = items.count ? nil : self.emptyText;
    _index = MAX(0, MIN(_index, (NSInteger)items.count - 1));
    [self layout:NO];
}

- (void)setEmptyText:(NSString *)emptyText {
    _emptyText = [emptyText copy];
    if (!_items.count) _empty.text = emptyText;
}

- (NSDictionary *)focusedItem { return _index < (NSInteger)_items.count ? _items[_index] : nil; }
- (void)setActive:(BOOL)active { _active = active; [self layout:YES]; }
- (void)setIndex:(NSInteger)index { _index = MAX(0, MIN(index, (NSInteger)_items.count - 1)); [self layout:NO]; }

- (BOOL)move:(int)delta {
    NSInteger n = _index + delta;
    if (n < 0 || n >= (NSInteger)_items.count) return NO;
    _index = n;
    [self layout:YES];
    return YES;
}

- (void)layout:(BOOL)animated {
    CGFloat H = self.bounds.size.height;
    // Scroll so the focused row sits two rows from the edge where possible.
    CGFloat total = _rows.count * ROW_H, y = _index * ROW_H;
    CGFloat shift = MAX(0, MIN(total - H, y - 2 * ROW_H));
    void (^apply)(void) = ^{
        CGRect f = self->_content.frame;
        f.origin.y = -shift;
        f.size.height = MAX(H, total);
        self->_content.frame = f;
        BOOL on = self->_active && self->_rows.count;
        self->_focus.hidden = !on;
        self->_focus.frame = CGRectMake(0, self->_index * ROW_H, self.bounds.size.width, ROW_H - VYS(6));
        for (NSUInteger i = 0; i < self->_rows.count; i++) {
            BOOL f = on && (NSInteger)i == self->_index;
            UIView *r = self->_rows[i];
            ((UILabel *)[r viewWithTag:1]).textColor = f ? [UIColor blackColor] : VYColorText();
            ((UILabel *)[r viewWithTag:2]).textColor = f ? [UIColor colorWithWhite:0.25 alpha:1] : VYColorDim();
            UILabel *d = (UILabel *)[r viewWithTag:3];
            d.textColor = f ? [UIColor colorWithWhite:0.2 alpha:1] : (self->_items[i][@"detailColor"] ?: VYColorDim());
        }
    };
    if (animated) [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    else apply();
}
@end

// ---- buttons ------------------------------------------------------------------------------

@implementation VYButtonBar {
    NSMutableArray *_pills;
}

- (void)setTitles:(NSArray *)titles {
    _titles = [titles copy];
    for (UIView *p in _pills) [p removeFromSuperview];
    _pills = [NSMutableArray array];
    CGFloat x = 0;
    for (NSString *t in titles) {
        UILabel *b = VYLabel(19, YES, VYColorText());
        b.text = t;
        b.textAlignment = NSTextAlignmentCenter;
        CGFloat w = [t sizeWithAttributes:@{NSFontAttributeName: b.font}].width + VYS(56);
        b.frame = CGRectMake(x, 0, w, VYS(50));
        b.layer.cornerRadius = VYS(25);      // layer background: no offscreen masking
        [self addSubview:b];
        [_pills addObject:b];
        x += w + VYS(18);
    }
    _index = MAX(0, MIN(_index, (NSInteger)titles.count - 1));
    [self layout];
}

- (void)setActive:(BOOL)active { _active = active; [UIView animateWithDuration:0.18 animations:^{ [self layout]; }]; }
- (void)setIndex:(NSInteger)index { _index = index; [self layout]; }

- (BOOL)move:(int)delta {
    NSInteger n = _index + delta;
    if (n < 0 || n >= (NSInteger)_pills.count) return NO;
    _index = n;
    [UIView animateWithDuration:0.18 animations:^{ [self layout]; }];
    return YES;
}

- (void)layout {
    for (NSUInteger i = 0; i < _pills.count; i++) {
        UILabel *b = _pills[i];
        BOOL on = _active && (NSInteger)i == _index;
        b.layer.backgroundColor = (on ? [UIColor whiteColor] : [UIColor colorWithWhite:1 alpha:0.12]).CGColor;
        b.textColor = on ? [UIColor blackColor] : VYColorText();
        b.transform = on ? CGAffineTransformMakeScale(1.06, 1.06) : CGAffineTransformIdentity;
    }
}
@end
