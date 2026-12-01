// VYImages -- package icons, screenshots and Sileo depictions, fetched in the
// background and kept on disk (Caches/Veyra), so a list scrolls without
// waiting on the network the second time.
//
// The Apple TV's OpenSSL can't talk to today's HTTPS servers, so https:// is
// fetched as http:// (repos that publish icons over https almost always serve
// the same files over plain http too).  file:// paths are read directly, for
// installed packages whose Icon: points into their own bundle.
#import <UIKit/UIKit.h>

typedef enum {
    VYImageFill,    // cover the size, cropped, corners rounded
    VYImageFit,     // fit inside the size (the result may be smaller), corners rounded
} VYImageMode;

// Calls `done` on the main queue with the image, scaled for the screen, or nil.
// Straight away (before returning) when it is already in memory.
void VYLoadImage(NSString *url, CGSize size, VYImageMode mode, CGFloat radius, void (^done)(UIImage *image));

// A package's SileoDepiction, reduced to what Veyra shows.
@interface VYDepiction : NSObject
@property (nonatomic, readonly) NSArray *screenshots;        // NSString URLs
@property (nonatomic, readonly) NSString *latestVersion;     // the newest entry of its changes tab
@property (nonatomic, readonly) NSString *latestChanges;
@property (nonatomic, readonly) UIColor *tint;
@end

// Cached for an hour; `done` (main queue) gets nil when there is none.
void VYLoadDepiction(NSString *url, void (^done)(VYDepiction *depiction));
