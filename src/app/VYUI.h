// VYUI -- Veyra's look, the screen base class and the two controls every
// screen uses: a vertical list and a row of buttons.
//
// Layout is written for a 1280x720 canvas; VYS() scales to the real interface
// size (BackRow uses 1280x720 or 1920x1080).
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "VYRootView.h"

extern CGFloat vy_scale;
static inline CGFloat VYS(CGFloat v) { return v * vy_scale; }

UIColor *VYColorBackground(void);
UIColor *VYColorAccent(void);
UIColor *VYColorText(void);
UIColor *VYColorDim(void);
UIColor *VYColorDanger(void);
UIFont  *VYFont(CGFloat size, BOOL bold);
UILabel *VYLabel(CGFloat size, BOOL bold, UIColor *color);
NSString *VYSizeString(long long bytes);            // "1.2 MB"

@class VYScreen;

// The navigation stack owner (VYRootView).
@protocol VYNavigator <NSObject>
- (void)pushScreen:(VYScreen *)screen;
- (void)popScreen;
- (void)replaceTopWithScreen:(VYScreen *)screen;    // pops this screen, pushes that
- (void)exitApp;
@end

@interface VYScreen : UIView
@property (nonatomic, weak) id<VYNavigator> nav;
- (void)screenDidAppear;        // also after returning from a pushed screen
- (void)screenWillDisappear;
- (void)arrow:(VYKey)k;         // repeats while held
- (void)key:(VYKey)k;
- (BOOL)handlesMenu;            // default NO: Menu pops this screen
@end

// A rounded app icon: the image at `url` once it has loaded, until then (or
// when there is none) a coloured tile with the name's first letter.
@interface VYIconView : UIView
@property (nonatomic, strong) UIColor *tileColor;       // nil: picked from the name
- (void)setName:(NSString *)name url:(NSString *)url;
- (void)setName:(NSString *)name glyph:(NSString *)glyph;   // tile only, with this text
@end

// A vertical list of rows (title, subtitle, a detail on the right), scrolled to
// keep the focused row in view.  Items are dictionaries with "title",
// "subtitle", "detail" and anything else the screen needs; with showsIcons,
// also "icon" (a URL), or "glyph" and "tint" for a tile with that text.
@interface VYList : UIView
@property (nonatomic, assign) BOOL showsIcons;          // set before items
@property (nonatomic, copy) NSArray *items;
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) BOOL active;          // draws the focus
@property (nonatomic, copy) NSString *emptyText;
- (NSDictionary *)focusedItem;
- (BOOL)move:(int)delta;                            // NO at either end
@end

// Pill buttons in a row; one is focused.
@interface VYButtonBar : UIView
@property (nonatomic, copy) NSArray *titles;
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) BOOL active;
- (BOOL)move:(int)delta;
@end
