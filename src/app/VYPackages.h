// VYPackages -- what apt knows, read straight from its files (no root needed):
// the configured sources, the Packages lists apt-get update downloaded, and
// dpkg's status database.
//
// Only Apple TV packages are listed: sources run for the iPhone (saurik's,
// BigBoss, ModMyi, ZodTTD) are read so their installed system packages stay
// out of the way, but nothing from them is offered.
#import <Foundation/Foundation.h>

@interface VYPackage : NSObject
@property (nonatomic, copy) NSString *ident;            // Package:
@property (nonatomic, copy) NSString *name;             // Name:, else the ident
@property (nonatomic, copy) NSString *version;          // newest available, else installed
@property (nonatomic, copy) NSString *installedVersion; // nil when not installed
@property (nonatomic, copy) NSString *section;
@property (nonatomic, copy) NSString *summary;          // first Description line
@property (nonatomic, copy) NSString *details;          // the rest
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *sourceName;       // where the newest version comes from
@property (nonatomic, copy) NSString *iconURL;          // Icon:, nil when none
@property (nonatomic, copy) NSString *depictionURL;     // SileoDepiction: (JSON), nil when none
@property (nonatomic, copy) NSString *depends;          // Depends:
@property (nonatomic, assign) long long downloadSize;   // bytes; 0 when unknown
@property (nonatomic, assign) long long installedSize;  // KiB
@property (nonatomic, readonly) BOOL installed;
@property (nonatomic, readonly) BOOL updatable;
@end

@interface VYSource : NSObject
@property (nonatomic, copy) NSString *url;              // "http://host/path/"
@property (nonatomic, copy) NSString *line;             // the deb line
@property (nonatomic, assign) BOOL removable;           // in Veyra's own list file
@property (nonatomic, assign) BOOL forIPhone;           // hidden from the listings
@property (nonatomic, assign) NSInteger packageCount;   // 0: not fetched yet (or empty)
@property (nonatomic, readonly) NSString *displayName;  // host and path
@property (nonatomic, readonly) NSString *iconURL;      // the repo's CydiaIcon.png
@end

@interface VYCatalog : NSObject
@property (nonatomic, readonly) NSArray *available;     // VYPackage, not installed, by name
@property (nonatomic, readonly) NSArray *installed;     // VYPackage, by name
@property (nonatomic, readonly) NSArray *updates;       // installed with a newer version
@property (nonatomic, readonly) NSArray *sources;       // VYSource
+ (instancetype)load;
@end

// dpkg's version ordering: <0, 0, >0.
int VYCompareVersions(NSString *a, NSString *b);

// "" on the Apple TV; VEYRA_ROOT in the simulator, which reads a copy.
NSString *VYPath(NSString *path);
