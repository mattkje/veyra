// VYTask -- hands requests to veyra-helper (root, started by launchd when a
// file appears in its queue) and reads back how the task is going.
#import <Foundation/Foundation.h>

typedef enum { VYTaskWaiting, VYTaskRunning, VYTaskDone } VYTaskState;

@interface VYTask : NSObject
@property (nonatomic, readonly) NSString *request;   // "install org.example.app"
@property (nonatomic, readonly) VYTaskState state;
@property (nonatomic, readonly) int exitCode;        // when done
@property (nonatomic, readonly) NSString *log;       // apt's output so far
@property (nonatomic, readonly) NSTimeInterval age;  // seconds since submitted

// nil when the request could not be queued (see error).
+ (instancetype)submit:(NSString *)request error:(NSString **)error;
// The helper's current task, if it is running one (Veyra was reopened mid-task).
+ (instancetype)running;
- (void)refresh;
@end
