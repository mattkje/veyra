#import "VYImages.h"
#import <ImageIO/ImageIO.h>

// ---- fetching and the disk cache ------------------------------------------------------------

static NSString *vy_cache_dir(void) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        dir = [caches ?: NSTemporaryDirectory() stringByAppendingPathComponent:@"Veyra"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    });
    return dir;
}

// FNV-1a: a file name for a URL.
static NSString *vy_cache_path(NSString *url) {
    unsigned long long h = 14695981039346656037ULL;
    for (const char *p = url.UTF8String; *p; p++) { h ^= (unsigned char)*p; h *= 1099511628211ULL; }
    return [vy_cache_dir() stringByAppendingPathComponent:[NSString stringWithFormat:@"%016llx", h]];
}

static NSURL *vy_fetch_url(NSString *url) {
    if ([url hasPrefix:@"https://"]) url = [@"http://" stringByAppendingString:[url substringFromIndex:8]];
    if ([url hasPrefix:@"/"]) return [NSURL fileURLWithPath:url];
    return [NSURL URLWithString:url];
}

static NSOperationQueue *vy_net_queue(void) {
    static NSOperationQueue *q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = [[NSOperationQueue alloc] init]; q.maxConcurrentOperationCount = 3; });
    return q;
}

// The bytes at `url`: from the disk cache when younger than maxAge (or when the
// network fails), else downloaded and cached.  On a background queue.
static NSData *vy_fetch(NSString *url, NSTimeInterval maxAge) {
    NSURL *u = vy_fetch_url(url);
    if (!u) return nil;
    if (u.isFileURL) return [NSData dataWithContentsOfURL:u];
    NSString *path = vy_cache_path(url);
    NSDate *mod = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL].fileModificationDate;
    if (mod && -[mod timeIntervalSinceNow] < maxAge) return [NSData dataWithContentsOfFile:path];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:15];
    NSHTTPURLResponse *resp = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:req returningResponse:&resp error:NULL];
    if (data.length && resp.statusCode == 200) {
        [data writeToFile:path atomically:YES];
        return data;
    }
    return mod ? [NSData dataWithContentsOfFile:path] : nil;
}

// ---- images ---------------------------------------------------------------------------------

static NSCache *vy_images(void) {
    static NSCache *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [[NSCache alloc] init]; c.totalCostLimit = 24 * 1024 * 1024; });
    return c;
}

// Decodes at no more than the size needed (a 1920x1080 screenshot shown at
// 320x180 never becomes a full-size bitmap), then draws it rounded.
static UIImage *vy_render(NSData *data, CGSize size, VYImageMode mode, CGFloat radius) {
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) return nil;
    NSDictionary *props = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
    CGFloat w = [props[(id)kCGImagePropertyPixelWidth] doubleValue], h = [props[(id)kCGImagePropertyPixelHeight] doubleValue];
    if (w < 1 || h < 1) { CFRelease(src); return nil; }
    CGFloat s = mode == VYImageFill ? MAX(size.width / w, size.height / h) : MIN(size.width / w, size.height / h);
    NSDictionary *opts = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                           (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                           (id)kCGImageSourceThumbnailMaxPixelSize: @(ceil(MAX(w, h) * MIN(s, 1)))};
    CGImageRef img = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if (!img) return nil;

    CGSize out = mode == VYImageFill ? size : CGSizeMake(round(w * s), round(h * s));
    CGRect draw = CGRectMake((out.width - w * s) / 2, (out.height - h * s) / 2, w * s, h * s);
    UIGraphicsBeginImageContextWithOptions(out, NO, 1);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    if (radius > 0)
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, out.width, out.height) cornerRadius:radius] addClip];
    // UIKit's context is flipped relative to CoreGraphics'.
    CGContextTranslateCTM(ctx, 0, out.height);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextDrawImage(ctx, CGRectMake(draw.origin.x, out.height - CGRectGetMaxY(draw), draw.size.width, draw.size.height), img);
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGImageRelease(img);
    return result;
}

void VYLoadImage(NSString *url, CGSize size, VYImageMode mode, CGFloat radius, void (^done)(UIImage *)) {
    if (!url.length) { done(nil); return; }
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f|%d|%.0f", url, size.width, size.height, mode, radius];
    UIImage *have = [vy_images() objectForKey:key];
    if (have) { done(have); return; }

    // One fetch per key; everyone asking meanwhile is called back together.
    static NSMutableDictionary *waiting;
    if (!waiting) waiting = [NSMutableDictionary dictionary];
    NSMutableArray *callbacks = waiting[key];
    if (callbacks) { [callbacks addObject:[done copy]]; return; }
    waiting[key] = [NSMutableArray arrayWithObject:[done copy]];

    [vy_net_queue() addOperationWithBlock:^{
        NSData *data = vy_fetch(url, 7 * 24 * 3600);     // icon URLs change with the icon (?v=)
        UIImage *img = data ? vy_render(data, size, mode, radius) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (img) [vy_images() setObject:img forKey:key cost:(NSUInteger)(img.size.width * img.size.height * 4)];
            NSArray *cbs = waiting[key];
            [waiting removeObjectForKey:key];
            for (void (^cb)(UIImage *) in cbs) cb(img);
        });
    }];
}

// ---- depictions -----------------------------------------------------------------------------

@implementation VYDepiction

// Text from Markdown, enough for a TV screen: no emphasis marks, links as their text.
static NSString *vy_plain(NSString *md) {
    NSMutableString *s = [md mutableCopy];
    for (NSString *mark in @[@"**", @"__", @"`"]) [s replaceOccurrencesOfString:mark withString:@"" options:0 range:NSMakeRange(0, s.length)];
    NSRegularExpression *link = [NSRegularExpression regularExpressionWithPattern:@"\\[([^\\]]*)\\]\\([^)]*\\)" options:0 error:NULL];
    [link replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    NSRegularExpression *html = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:NULL];
    [html replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static void vy_walk(id node, void (^visit)(NSDictionary *view)) {
    if ([node isKindOfClass:[NSArray class]]) { for (id n in node) vy_walk(n, visit); return; }
    if (![node isKindOfClass:[NSDictionary class]]) return;
    visit(node);
    vy_walk(node[@"views"], visit);
    vy_walk(node[@"tabs"], visit);
}

static UIColor *vy_hex(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]] || ![hex hasPrefix:@"#"] || hex.length != 7) return nil;
    unsigned v = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}

- (instancetype)initWithJSON:(NSDictionary *)json {
    if (!(self = [super init])) return nil;
    _tint = vy_hex(json[@"tintColor"]);
    NSMutableArray *shots = [NSMutableArray array];
    vy_walk(json, ^(NSDictionary *v) {
        if (![v[@"class"] isEqual:@"DepictionScreenshotsView"] || ![v[@"screenshots"] isKindOfClass:[NSArray class]]) return;
        for (NSDictionary *s in v[@"screenshots"])
            if ([s isKindOfClass:[NSDictionary class]] && [s[@"url"] isKindOfClass:[NSString class]] && ![shots containsObject:s[@"url"]])
                [shots addObject:s[@"url"]];
    });
    _screenshots = shots;

    // The changes tab: the first subheader is the newest version, the text after it what changed.
    for (NSDictionary *tab in [json[@"tabs"] isKindOfClass:[NSArray class]] ? json[@"tabs"] : @[]) {
        if (![tab isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = [tab[@"tabname"] isKindOfClass:[NSString class]] ? [tab[@"tabname"] lowercaseString] : @"";
        if (![name hasPrefix:@"change"]) continue;
        __block NSString *version = nil;
        __block NSMutableArray *text = [NSMutableArray array];
        __block BOOL stop = NO;
        vy_walk(tab[@"views"], ^(NSDictionary *v) {
            if (stop) return;
            NSString *cls = v[@"class"];
            if ([cls isEqual:@"DepictionSubheaderView"] || [cls isEqual:@"DepictionHeaderView"]) {
                if (version) { stop = YES; return; }
                version = v[@"title"];
            } else if (version && [cls isEqual:@"DepictionMarkdownView"] && [v[@"markdown"] isKindOfClass:[NSString class]]) {
                [text addObject:vy_plain(v[@"markdown"])];
            } else if (version && [cls isEqual:@"DepictionLabelView"] && [v[@"text"] isKindOfClass:[NSString class]]) {
                [text addObject:v[@"text"]];
            }
        });
        if ([version isKindOfClass:[NSString class]] && text.count) {
            _latestVersion = version;
            _latestChanges = [text componentsJoinedByString:@"\n"];
        }
        break;
    }
    return self;
}
@end

void VYLoadDepiction(NSString *url, void (^done)(VYDepiction *)) {
    if (!url.length) { done(nil); return; }
    [vy_net_queue() addOperationWithBlock:^{
        NSData *data = vy_fetch(url, 3600);
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        VYDepiction *d = [json isKindOfClass:[NSDictionary class]] ? [[VYDepiction alloc] initWithJSON:json] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(d); });
    }];
}
