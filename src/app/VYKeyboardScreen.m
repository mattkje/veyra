#import "VYScreens.h"

// A grid keyboard for the characters a repo address uses.  The bottom row
// holds Delete, Clear and Add; Play/Pause deletes too.
@implementation VYKeyboardScreen {
    NSMutableString *_text;
    UILabel *_field;
    NSArray *_rows;                 // NSArray of key titles per row
    NSMutableArray *_keys;          // UILabel per key, same shape as _rows
    NSInteger _r, _c;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;
        _text = [@"http://" mutableCopy];

        UILabel *title = VYLabel(36, YES, VYColorText());
        title.frame = CGRectMake(VYS(64), VYS(56), W - VYS(128), VYS(46));
        title.text = @"Add Source";
        [self addSubview:title];
        UILabel *hint = VYLabel(17, NO, VYColorDim());
        hint.frame = CGRectMake(VYS(64), VYS(104), W - VYS(128), VYS(24));
        hint.text = @"The address of an apt repo, e.g. http://192.168.1.10:8098 (plain http: the Apple TV can't use modern https).";
        hint.adjustsFontSizeToFitWidth = YES;
        [self addSubview:hint];

        UIView *box = [[UIView alloc] initWithFrame:CGRectMake(VYS(64), VYS(146), W - VYS(128), VYS(64))];
        box.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        box.layer.cornerRadius = VYS(14);
        [self addSubview:box];
        _field = VYLabel(26, YES, VYColorText());
        _field.frame = CGRectInset(box.bounds, VYS(22), VYS(10));
        _field.lineBreakMode = NSLineBreakByTruncatingHead;
        [box addSubview:_field];

        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *r in @[@"abcdefghijklm", @"nopqrstuvwxyz", @"0123456789.:/"]) {
            NSMutableArray *keys = [NSMutableArray array];
            for (NSUInteger i = 0; i < r.length; i++) [keys addObject:[r substringWithRange:NSMakeRange(i, 1)]];
            [rows addObject:keys];
        }
        [rows addObject:@[@"-", @"_", @"~", @"%", @"https://", @"Delete", @"Clear", @"Add"]];
        _rows = rows;

        _keys = [NSMutableArray array];
        CGFloat key = VYS(70), gap = VYS(12), y = VYS(250);
        for (NSArray *row in _rows) {
            NSMutableArray *labels = [NSMutableArray array];
            CGFloat x = VYS(64);
            for (NSString *t in row) {
                UILabel *l = VYLabel(t.length > 1 ? 18 : 26, YES, VYColorText());
                l.text = t;
                l.textAlignment = NSTextAlignmentCenter;
                CGFloat w = t.length > 1 ? [t sizeWithAttributes:@{NSFontAttributeName: l.font}].width + VYS(44) : key;
                l.frame = CGRectMake(x, y, w, key);
                l.layer.cornerRadius = VYS(12);
                [self addSubview:l];
                [labels addObject:l];
                x += w + gap;
            }
            [_keys addObject:labels];
            y += key + gap;
        }
        _r = 0; _c = 0;
        [self layout];
    }
    return self;
}

- (void)layout {
    _field.text = [_text stringByAppendingString:@"│"];
    for (NSUInteger r = 0; r < _keys.count; r++)
        for (NSUInteger c = 0; c < [_keys[r] count]; c++) {
            UILabel *l = _keys[r][c];
            BOOL on = (NSInteger)r == _r && (NSInteger)c == _c;
            BOOL add = [l.text isEqualToString:@"Add"];
            l.layer.backgroundColor = (on ? [UIColor whiteColor] : add ? [VYColorAccent() colorWithAlphaComponent:0.6]
                                          : [UIColor colorWithWhite:1 alpha:0.1]).CGColor;
            l.textColor = on ? [UIColor blackColor] : VYColorText();
        }
}

- (void)arrow:(VYKey)k {
    if (k == VYKeyLeft || k == VYKeyRight) {
        NSInteger n = [_keys[_r] count];
        _c = (_c + (k == VYKeyRight ? 1 : -1) + n) % n;
    } else {
        NSInteger r = _r + (k == VYKeyDown ? 1 : -1);
        if (r < 0 || r >= (NSInteger)_keys.count) return;
        // Same horizontal position in the new row.
        CGFloat x = CGRectGetMidX(((UIView *)_keys[_r][_c]).frame);
        NSInteger best = 0;
        CGFloat dist = CGFLOAT_MAX;
        for (NSUInteger c = 0; c < [_keys[r] count]; c++) {
            CGFloat d = fabs(CGRectGetMidX(((UIView *)_keys[r][c]).frame) - x);
            if (d < dist) { dist = d; best = c; }
        }
        _r = r; _c = best;
    }
    [self layout];
}

- (void)key:(VYKey)k {
    if (k == VYKeyPlayPause) { [self deleteBack]; return; }
    if (k != VYKeySelect) return;
    NSString *t = ((UILabel *)_keys[_r][_c]).text;
    if ([t isEqualToString:@"Delete"]) [self deleteBack];
    else if ([t isEqualToString:@"Clear"]) [_text setString:@"http://"];
    else if ([t isEqualToString:@"https://"]) [_text setString:@"https://"];
    else if ([t isEqualToString:@"Add"]) { [self submit]; return; }
    else if (_text.length < 200) [_text appendString:t];
    [self layout];
}

- (void)deleteBack {
    if (_text.length) [_text deleteCharactersInRange:NSMakeRange(_text.length - 1, 1)];
    [self layout];
}

- (void)submit {
    NSString *url = _text;
    NSRange scheme = [url rangeOfString:@"://"];
    if (scheme.location == NSNotFound || url.length <= scheme.location + 3) return;   // no host yet
    VYRunTask(self, [@"add-source " stringByAppendingString:url], @"Adding Source", YES);
}
@end
