#import "VYTask.h"
#import "VYPackages.h"

#define VY_DIR    @"/var/mobile/Library/Veyra"
#define VY_QUEUE  VY_DIR @"/queue"
#define VY_STATUS VY_DIR @"/status"
#define VY_LOG    VY_DIR @"/log.txt"

@implementation VYTask {
    NSDate *_submitted;
}

// The helper's status file: "running <request>" or "done <code> <request>".
static NSArray *vy_status(NSDate **modified) {
    NSString *path = VYPath(VY_STATUS);
    NSString *s = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    if (modified) *modified = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL].fileModificationDate;
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return s.length ? [s componentsSeparatedByString:@" "] : nil;
}

+ (instancetype)submit:(NSString *)request error:(NSString **)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:VYPath(VY_QUEUE)]) {
        if (error) *error = @"Veyra's helper is not installed. Reinstall Veyra over SSH: apt-get install --reinstall io.github.mattkje.veyra";
        return nil;
    }
    // Written beside the queue, then moved in: the helper never sees half a file.
    NSString *name = [NSString stringWithFormat:@"%.0f-%u", [NSDate date].timeIntervalSince1970 * 1000, arc4random() % 10000];
    NSString *tmp = [VYPath(VY_DIR) stringByAppendingPathComponent:[@"." stringByAppendingString:name]];
    if (![[request stringByAppendingString:@"\n"] writeToFile:tmp atomically:NO encoding:NSUTF8StringEncoding error:NULL] ||
        ![fm moveItemAtPath:tmp toPath:[VYPath(VY_QUEUE) stringByAppendingPathComponent:name] error:NULL]) {
        if (error) *error = @"Could not write to Veyra's queue folder.";
        return nil;
    }
    VYTask *t = [[VYTask alloc] init];
    t->_request = [request copy];
    // A second early: the status file's time has whole-second precision.
    t->_submitted = [NSDate dateWithTimeIntervalSinceNow:-1];
    t->_state = VYTaskWaiting;
    return t;
}

+ (instancetype)running {
    NSDate *mod;
    NSArray *w = vy_status(&mod);
    if (![w.firstObject isEqualToString:@"running"]) return nil;
    VYTask *t = [[VYTask alloc] init];
    t->_request = [[w subarrayWithRange:NSMakeRange(1, w.count - 1)] componentsJoinedByString:@" "];
    t->_submitted = mod;
    [t refresh];
    return t;
}

- (NSTimeInterval)age { return -[_submitted timeIntervalSinceNow]; }

- (void)refresh {
    NSDate *mod;
    NSArray *w = vy_status(&mod);
    // Until the helper writes a status newer than our request, it hasn't started it.
    if (!w || !mod || [mod compare:_submitted] == NSOrderedAscending) { _state = VYTaskWaiting; return; }
    if ([w.firstObject isEqualToString:@"running"]) _state = VYTaskRunning;
    else if ([w.firstObject isEqualToString:@"done"] && w.count > 1) { _state = VYTaskDone; _exitCode = [w[1] intValue]; }
    _log = [NSString stringWithContentsOfFile:VYPath(VY_LOG) encoding:NSUTF8StringEncoding error:NULL]
        ?: [NSString stringWithContentsOfFile:VYPath(VY_LOG) encoding:NSISOLatin1StringEncoding error:NULL];
}
@end
