#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

@interface WebProbe : UIResponder <UIApplicationDelegate,WKNavigationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UILabel *result;
@property(nonatomic,strong) WKWebView *webView;
@end
@implementation WebProbe
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller=[UIViewController new];
    self.window.rootViewController=controller;
    controller.view.backgroundColor=UIColor.systemBackgroundColor;
    self.result=[[UILabel alloc] initWithFrame:CGRectMake(10,70,355,130)];
    self.result.numberOfLines=0;
    self.result.text=@"Starting an offline WebKit page…";
    [controller.view addSubview:self.result];
    [self.window makeKeyAndVisible];
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    self.webView = [[WKWebView alloc] initWithFrame:CGRectMake(10,220,350,290) configuration:config];
    self.webView.navigationDelegate=self;
    [controller.view addSubview:self.webView];
    [self.webView loadHTMLString:@"<!doctype html><meta name='viewport' content='width=device-width'><h2>Local document rendered</h2><script>window.localCheck = [2,3,7].reduce((a,b) => a+b,0)</script>" baseURL:nil];
    return YES;
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    self.result.text=@"WebKit terminated before it could render the offline document.";
    webView.navigationDelegate=nil;
    [webView stopLoading];
    [webView removeFromSuperview];
    self.webView=nil;
}
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)nav {
    // The title may arrive after navigation finishes. Ask the page for
    // the inline script's result in the page's own JavaScript context.
    [webView evaluateJavaScript:@"window.localCheck" completionHandler:^(id value, NSError *error) {
        if (self.webView != webView) return;
        if (error) {
            self.result.text=[NSString stringWithFormat:@"JavaScript error %ld", (long)error.code];
        } else {
            self.result.text=[value isEqual:@12] ? @"Offline HTML and JavaScript passed."
                                               : @"Page script did not return 12.";
        }
    }];
}
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)nav withError:(NSError *)error {
    self.result.text=[NSString stringWithFormat:@"Offline navigation error %ld",(long)error.code];
}
@end
int main(int argc, char **argv) {
    @autoreleasepool {return UIApplicationMain(argc,argv,nil,NSStringFromClass(WebProbe.class));}
}
