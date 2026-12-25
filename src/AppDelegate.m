#import "AppDelegate.h"
#import "PitchBendViewController.h"
#import "MIDIEngine.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [UIApplication sharedApplication].idleTimerDisabled = YES;

    [[MIDIEngine sharedEngine] start];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor colorWithRed:0.04 green:0.043 blue:0.055 alpha:1.0];
    self.window.rootViewController = [[PitchBendViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [[MIDIEngine sharedEngine] stop];
}

@end
