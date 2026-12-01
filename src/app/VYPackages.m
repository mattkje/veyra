#import "VYPackages.h"
#include <ctype.h>

@interface VYSource ()
@property (nonatomic, copy) NSArray *listFiles;   // apt's Packages file names for this line
@end

NSString *VYPath(NSString *path) {
    NSString *root = [NSProcessInfo processInfo].environment[@"VEYRA_ROOT"];
    return root.length ? [root stringByAppendingString:path] : path;
}

#define SOURCES_DIR  @"/etc/apt/sources.list.d"
#define SOURCES_FILE @"/etc/apt/sources.list"
#define VEYRA_LIST   @"veyra.list"
#define LISTS_DIR    @"/var/lib/apt/lists"
#define DPKG_STATUS  @"/var/lib/dpkg/status"

// ---- dpkg version comparison (deb-version(7)) ------------------------------------------

static int vy_order(unichar c) {
    if (c == '~') return -1;
    if (c >= '0' && c <= '9') return 0;
    if (!c) return 0;
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) return c;
    return c + 256;
}

static int vy_compare_part(NSString *a, NSString *b) {
    NSUInteger i = 0, j = 0, la = a.length, lb = b.length;
    while (i < la || j < lb) {
        int diff = 0;
        while ((i < la && !isdigit([a characterAtIndex:i])) || (j < lb && !isdigit([b characterAtIndex:j]))) {
            int ac = i < la ? vy_order([a characterAtIndex:i]) : 0;
            int bc = j < lb ? vy_order([b characterAtIndex:j]) : 0;
            if (ac != bc) return ac - bc;
            i++; j++;
        }
        while (i < la && [a characterAtIndex:i] == '0') i++;
        while (j < lb && [b characterAtIndex:j] == '0') j++;
        while (i < la && isdigit([a characterAtIndex:i]) && j < lb && isdigit([b characterAtIndex:j])) {
            if (!diff) diff = [a characterAtIndex:i] - [b characterAtIndex:j];
            i++; j++;
        }
        if (i < la && isdigit([a characterAtIndex:i])) return 1;
        if (j < lb && isdigit([b characterAtIndex:j])) return -1;
        if (diff) return diff;
    }
    return 0;
}

int VYCompareVersions(NSString *a, NSString *b) {
    if (!a || !b) return a ? 1 : b ? -1 : 0;
    // epoch:upstream-revision
    NSInteger ea = 0, eb = 0;
    NSRange ca = [a rangeOfString:@":"], cb = [b rangeOfString:@":"];
    if (ca.location != NSNotFound) { ea = [[a substringToIndex:ca.location] integerValue]; a = [a substringFromIndex:ca.location + 1]; }
    if (cb.location != NSNotFound) { eb = [[b substringToIndex:cb.location] integerValue]; b = [b substringFromIndex:cb.location + 1]; }
    if (ea != eb) return ea < eb ? -1 : 1;
    NSRange da = [a rangeOfString:@"-" options:NSBackwardsSearch], db = [b rangeOfString:@"-" options:NSBackwardsSearch];
    NSString *ua = da.location != NSNotFound ? [a substringToIndex:da.location] : a;
    NSString *ub = db.location != NSNotFound ? [b substringToIndex:db.location] : b;
    int r = vy_compare_part(ua, ub);
    if (r) return r;
    return vy_compare_part(da.location != NSNotFound ? [a substringFromIndex:da.location + 1] : @"",
                           db.location != NSNotFound ? [b substringFromIndex:db.location + 1] : @"");
}

// ---- control files ---------------------------------------------------------------------

// Stanzas of "Field: value" lines; continuation lines are kept with their "\n".
static NSArray *vy_stanzas(NSString *path) {
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL]
                  ?: [NSString stringWithContentsOfFile:path encoding:NSISOLatin1StringEncoding error:NULL];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableDictionary *cur = nil;
    NSString *last = nil;
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (!line.length) { if (cur.count) [out addObject:cur]; cur = nil; last = nil; continue; }
        if ([line hasPrefix:@" "] || [line hasPrefix:@"\t"]) {
            if (last) cur[last] = [cur[last] stringByAppendingFormat:@"\n%@", [line substringFromIndex:1]];
            continue;
        }
        NSRange c = [line rangeOfString:@":"];
        if (c.location == NSNotFound) continue;
        if (!cur) cur = [NSMutableDictionary dictionary];
        last = [line substringToIndex:c.location];
        cur[last] = [[line substringFromIndex:c.location + 1]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    if (cur.count) [out addObject:cur];
    return out;
}

// apt's file name for a URI: scheme dropped, '/' to '_' (apt-pkg/strutl URItoFileName).
static NSString *vy_list_name(NSString *uri) {
    NSRange s = [uri rangeOfString:@"://"];
    if (s.location != NSNotFound) uri = [uri substringFromIndex:s.location + 3];
    return [uri stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
}

@implementation VYPackage
- (BOOL)installed { return self.installedVersion != nil; }
- (BOOL)updatable { return self.installedVersion && VYCompareVersions(self.version, self.installedVersion) > 0; }

- (void)takeFields:(NSDictionary *)f {
    self.ident = f[@"Package"];
    self.name = [f[@"Name"] length] ? f[@"Name"] : f[@"Package"];
    self.version = f[@"Version"];
    self.section = [f[@"Section"] stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    NSArray *desc = [f[@"Description"] componentsSeparatedByString:@"\n"];
    self.summary = desc.firstObject;
    NSMutableArray *rest = [NSMutableArray array];
    for (NSUInteger i = 1; i < desc.count; i++) [rest addObject:[desc[i] isEqualToString:@"."] ? @"" : desc[i]];
    self.details = [rest componentsJoinedByString:@"\n"];
    NSString *who = f[@"Author"] ?: f[@"Maintainer"];
    NSRange lt = [who rangeOfString:@"<"];         // drop e-mail addresses
    self.author = [(lt.location != NSNotFound ? [who substringToIndex:lt.location] : who)
                   stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    self.downloadSize = [f[@"Size"] longLongValue];
    NSString *icon = f[@"Icon"];
    if ([icon hasPrefix:@"file://"]) icon = [icon substringFromIndex:7];
    self.iconURL = icon.length ? icon : nil;
    self.depictionURL = [f[@"SileoDepiction"] length] ? f[@"SileoDepiction"] : nil;
    self.depends = f[@"Depends"];
    self.installedSize = [f[@"Installed-Size"] longLongValue];
}
@end

@implementation VYSource
- (NSString *)displayName {
    NSString *s = self.url;
    NSRange r = [s rangeOfString:@"://"];
    if (r.location != NSNotFound) s = [s substringFromIndex:r.location + 3];
    return [s hasSuffix:@"/"] ? [s substringToIndex:s.length - 1] : s;
}
- (NSString *)iconURL { return [self.url stringByAppendingString:@"CydiaIcon.png"]; }
@end

// Whether a package can install here: its "firmware (op version)" dependencies
// hold for this Apple TV's firmware, and it doesn't need PreferenceLoader (the
// iPhone's Settings app).  Repos often carry iPhone tweaks beside TV ones.
static BOOL vy_fits_device(NSString *depends, NSString *firmware) {
    for (NSString *raw in [depends componentsSeparatedByString:@","]) {
        NSString *dep = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([dep rangeOfString:@"|"].location != NSNotFound) continue;          // alternatives: let apt decide
        NSRange paren = [dep rangeOfString:@"("];
        NSString *name = [(paren.location != NSNotFound ? [dep substringToIndex:paren.location] : dep)
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([name isEqualToString:@"preferenceloader"]) return NO;
        if (![name isEqualToString:@"firmware"] || paren.location == NSNotFound || !firmware) continue;
        NSString *cond = [[dep substringFromIndex:paren.location + 1] stringByTrimmingCharactersInSet:
                          [NSCharacterSet characterSetWithCharactersInString:@" )"]];
        NSArray *w = [[cond componentsSeparatedByString:@" "] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
        if (w.count != 2) continue;
        int c = VYCompareVersions(firmware, w[1]);
        NSString *op = w[0];
        BOOL ok = [op isEqualToString:@">="] ? c >= 0 : [op isEqualToString:@"<="] ? c <= 0 : [op isEqualToString:@">>"] ? c > 0
                : [op isEqualToString:@"<<"] ? c < 0 : [op isEqualToString:@"="] ? c == 0 : YES;
        if (!ok) return NO;
    }
    return YES;
}

static BOOL vy_iphone_host(NSString *url) {
    for (NSString *h in @[@"apt.saurik.com", @"thebigboss.org", @"modmyi.com", @"zodttd.com"])
        if ([url rangeOfString:h].location != NSNotFound) return YES;
    return NO;
}

@implementation VYCatalog

+ (instancetype)load {
    VYCatalog *c = [[VYCatalog alloc] init];
    [c read];
    return c;
}

// deb lines from sources.list and sources.list.d/*.list, each with the list
// files its Packages end up in.
- (NSArray *)readSources {
    NSMutableArray *files = [NSMutableArray arrayWithObject:SOURCES_FILE];
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:VYPath(SOURCES_DIR) error:NULL]
                      sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *n in names) if ([n hasSuffix:@".list"]) [files addObject:[SOURCES_DIR stringByAppendingPathComponent:n]];

    NSMutableArray *sources = [NSMutableArray array];
    for (NSString *file in files) {
        NSString *text = [NSString stringWithContentsOfFile:VYPath(file) encoding:NSUTF8StringEncoding error:NULL];
        for (NSString *raw in [text componentsSeparatedByString:@"\n"]) {
            NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSArray *w = [[line componentsSeparatedByString:@" "] filteredArrayUsingPredicate:
                          [NSPredicate predicateWithFormat:@"length > 0"]];
            if (w.count < 3 || ![w[0] isEqualToString:@"deb"]) continue;
            VYSource *s = [[VYSource alloc] init];
            s.url = [w[1] hasSuffix:@"/"] ? w[1] : [w[1] stringByAppendingString:@"/"];
            s.line = line;
            s.removable = [file.lastPathComponent isEqualToString:VEYRA_LIST];
            s.forIPhone = vy_iphone_host(s.url);
            NSMutableArray *lists = [NSMutableArray array];
            if ([w[2] hasSuffix:@"/"]) {                           // flat: "deb URL ./"
                [lists addObject:[vy_list_name([s.url stringByAppendingString:w[2]]) stringByAppendingString:@"Packages"]];
            } else {                                               // "deb URL dist comp..."
                for (NSUInteger i = 3; i < w.count; i++)
                    [lists addObject:[vy_list_name([NSString stringWithFormat:@"%@dists/%@/%@/binary-iphoneos-arm/",
                                                    s.url, w[2], w[i]]) stringByAppendingString:@"Packages"]];
            }
            s.listFiles = lists;
            [sources addObject:s];
        }
    }
    return sources;
}

- (void)read {
    NSArray *sources = [self readSources];

    // Newest version of each package across the Apple TV sources; the ids the
    // iPhone sources carry, so their system packages can be left out.
    NSMutableDictionary *best = [NSMutableDictionary dictionary];
    NSMutableSet *iphoneIds = [NSMutableSet set];
    for (VYSource *s in sources) {
        for (NSString *list in s.listFiles) {
            NSArray *stanzas = vy_stanzas(VYPath([LISTS_DIR stringByAppendingPathComponent:list]));
            if (!s.forIPhone) s.packageCount += stanzas.count;
            for (NSDictionary *f in stanzas) {
                NSString *ident = f[@"Package"];
                if (!ident) continue;
                if (s.forIPhone) { [iphoneIds addObject:ident]; continue; }
                VYPackage *have = best[ident];
                if (have && VYCompareVersions(f[@"Version"], have.version) <= 0) continue;
                VYPackage *p = [[VYPackage alloc] init];
                [p takeFields:f];
                p.sourceName = s.displayName;
                best[ident] = p;
            }
        }
    }

    NSArray *status = vy_stanzas(VYPath(DPKG_STATUS));
    NSString *firmware = nil;      // blackb0x's "firmware" package carries the iOS version
    for (NSDictionary *f in status)
        if ([f[@"Package"] isEqualToString:@"firmware"]) firmware = f[@"Version"];

    NSMutableArray *installed = [NSMutableArray array];
    for (NSDictionary *f in status) {
        NSString *ident = f[@"Package"];
        if (![f[@"Status"] hasSuffix:@" installed"] || !ident) continue;
        VYPackage *p = best[ident];
        if (!p) {
            // Not offered by an Apple TV source.  System packages (saurik's,
            // or the jailbreak's own) stay hidden: they carry a Priority other
            // than "extra", while Apple TV add-ons (Kodi, beigelist, nito's)
            // have none or "extra".
            NSString *prio = f[@"Priority"];
            if ([iphoneIds containsObject:ident] || [f[@"Essential"] isEqualToString:@"yes"] ||
                (prio.length && ![prio isEqualToString:@"extra"]) || [ident hasPrefix:@"cy+"] || [ident hasPrefix:@"gsc."])
                continue;
            p = [[VYPackage alloc] init];
            [p takeFields:f];
            best[ident] = p;
        }
        p.installedVersion = f[@"Version"];
        [installed addObject:p];
    }

    NSSortDescriptor *byName = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES
                                                              selector:@selector(localizedCaseInsensitiveCompare:)];
    _installed = [installed sortedArrayUsingDescriptors:@[byName]];
    _updates = [_installed filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"updatable == YES"]];
    NSMutableArray *available = [NSMutableArray array];
    for (VYPackage *p in best.allValues)
        if (!p.installed && vy_fits_device(p.depends, firmware)) [available addObject:p];
    _available = [available sortedArrayUsingDescriptors:@[byName]];
    _sources = sources;
}
@end
