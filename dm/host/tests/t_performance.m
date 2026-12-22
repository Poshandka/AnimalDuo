// Bounded, opt-in performance windows using synthetic presentation times.
#import "../performance_apple.m"
#include <assert.h>
int main(int argc, const char **argv) { @autoreleasepool {
    assert(argc==3);
    NSInteger minutes=atoi(argv[1]),expected=atoi(argv[2]);
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    [defaults registerDefaults:@{@"DmPerformanceRecord":@(minutes>=0),@"DmPerformanceRecordMinutes":@(minutes)}];
    NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    setenv("DM_ROOT",root.fileSystemRepresentation,1);
    dm_performance_presented(100);
    assert(dm_performance_has_presented());
    NSString *folder=[root stringByAppendingPathComponent:@"performance"];
    NSFileManager *fm=NSFileManager.defaultManager;
    if(!expected){assert(![fm fileExistsAtPath:root]);return 0;}
    dm_performance_presented(100.033);
    dm_performance_presented(100.015); // stale callback
    dm_performance_presented(100.066);
    dm_performance_presented(100+expected);
    dm_performance_presented(100+expected+20);
    dm_performance_flush();
    NSArray *files=[fm contentsOfDirectoryAtPath:folder error:nil];assert(files.count==1);
    NSString *file=[folder stringByAppendingPathComponent:files.firstObject];
    NSString *text=[NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil];
    NSArray<NSString *> *lines=[text componentsSeparatedByString:@"\n"];assert(lines.count==3);
    NSDictionary *start=[NSJSONSerialization JSONObjectWithData:[lines[0] dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    NSDictionary *end=[NSJSONSerialization JSONObjectWithData:[lines[1] dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    assert([start[@"limit_seconds"] integerValue]==expected);
    assert([end[@"event"] isEqual:@"complete"] && [end[@"elapsed_s"] integerValue]==expected);
    assert([end[@"displayed_intervals"] integerValue]==2 && [end[@"p99_ms"] integerValue]==33);
    assert([end[@"gaps_over_2_s"] integerValue]==1);
    assert([fm removeItemAtPath:root error:nil]);
    return 0;
} }
