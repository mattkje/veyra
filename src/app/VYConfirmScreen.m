#import "VYScreens.h"

@implementation VYConfirmScreen {
    VYButtonBar *_buttons;
    void (^_handler)(NSInteger);
}

- (instancetype)initWithFrame:(CGRect)frame title:(NSString *)title message:(NSString *)message
                      buttons:(NSArray *)buttons handler:(void (^)(NSInteger))handler {
    if ((self = [super initWithFrame:frame])) {
        _handler = [handler copy];
        self.backgroundColor = VYColorBackground();
        CGFloat W = frame.size.width;

        UILabel *t = VYLabel(38, YES, VYColorText());
        t.frame = CGRectMake(VYS(160), VYS(200), W - VYS(320), VYS(50));
        t.textAlignment = NSTextAlignmentCenter;
        t.adjustsFontSizeToFitWidth = YES;
        t.minimumScaleFactor = 0.6;
        t.text = title;
        [self addSubview:t];

        UILabel *m = VYLabel(20, NO, VYColorDim());
        m.frame = CGRectMake(VYS(200), VYS(266), W - VYS(400), VYS(110));
        m.textAlignment = NSTextAlignmentCenter;
        m.numberOfLines = 4;
        m.text = message;
        [self addSubview:m];

        _buttons = [[VYButtonBar alloc] initWithFrame:CGRectZero];
        _buttons.titles = buttons;
        _buttons.active = YES;
        CGFloat w = 0;
        for (UIView *b in _buttons.subviews) w = MAX(w, CGRectGetMaxX(b.frame));
        _buttons.frame = CGRectMake((W - w) / 2, VYS(410), w, VYS(60));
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
    if (_handler) _handler(_buttons.index);
    else [self.nav popScreen];
}
@end
