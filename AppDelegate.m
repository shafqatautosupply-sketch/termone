#import "AppDelegate.h"
#import "TerminalViewController.h"
#import "Settings.h"
#include <signal.h>
#include <errno.h>
#include <string.h>
#include <sys/wait.h>

/* Reap the app's own local-mode shells. Do NOT use signal(SIGCHLD, SIG_IGN) for this: an ignored
 * SIGCHLD is inherited across exec(), so the shell and everything it runs (git, make, dpkg, ssh...)
 * would get no child exit status - waitpid() fails with ECHILD and git push / package installs break.
 * A real handler is reset to SIG_DFL on exec, so children keep normal behaviour. */
static void reapChildren(int sig)
{
    int saved = errno;
    (void)sig;
    while (waitpid(-1, NULL, WNOHANG) > 0) { }
    errno = saved;
}

@interface AppDelegate () {
    TerminalViewController *_vc;
    UIBackgroundTaskIdentifier _bgTask;
}
@end

@implementation AppDelegate

@synthesize window = _window;

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts
{
    signal(SIGPIPE, SIG_IGN);
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = reapChildren;             /* local-mode shells get reaped; children keep SIG_DFL */
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = SA_RESTART | SA_NOCLDSTOP;
    sigaction(SIGCHLD, &sa, NULL);
    _bgTask = UIBackgroundTaskInvalid;

    [Settings shared];
    app.statusBarStyle = UIStatusBarStyleBlackOpaque;

    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.backgroundColor = [UIColor blackColor];
    _vc = [[TerminalViewController alloc] init];
    self.window.rootViewController = _vc;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)app
{
    /* Local-mode shells get a few extra minutes; daemon-mode shells keep running regardless. */
    if (_bgTask != UIBackgroundTaskInvalid) return;
    _bgTask = [app beginBackgroundTaskWithExpirationHandler:^{
        [app endBackgroundTask:_bgTask];
        _bgTask = UIBackgroundTaskInvalid;
    }];
}

- (void)applicationWillEnterForeground:(UIApplication *)app
{
    if (_bgTask != UIBackgroundTaskInvalid) {
        [app endBackgroundTask:_bgTask];
        _bgTask = UIBackgroundTaskInvalid;
    }
    [_vc reconnectAll];
}

@end
