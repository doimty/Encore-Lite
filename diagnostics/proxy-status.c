// Report only whether routing is direct, manual or configured automatically.
// Avoid logging hostnames, addresses, account information or configuration URLs.
#include <CoreFoundation/CoreFoundation.h>
#include <CFNetwork/CFNetwork.h>
#include <stdio.h>
static int enabled(CFDictionaryRef d, CFStringRef key) {
    CFTypeRef value = CFDictionaryGetValue(d, key);
    int flag = 0;
    if (!value) return 0;
    if (CFGetTypeID(value) == CFBooleanGetTypeID()) return CFBooleanGetValue(value);
    if (CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue(value,kCFNumberIntType,&flag);
    return !!flag;
}
int main(void) {
    CFDictionaryRef settings = CFNetworkCopySystemProxySettings();
    if (!settings) return 1;
    printf("HTTP=%d HTTPS=%d SOCKS=%d PAC=%d auto-discovery=%d\n",
           enabled(settings,CFSTR("HTTPEnable")),enabled(settings,CFSTR("HTTPSEnable")),
           enabled(settings,CFSTR("SOCKSEnable")),enabled(settings,CFSTR("ProxyAutoConfigEnable")),
           enabled(settings,CFSTR("ProxyAutoDiscoveryEnable")));
    CFURLRef url=CFURLCreateWithString(NULL,CFSTR("https://cursor.com/"),NULL);
    CFArrayRef proxies=CFNetworkCopyProxiesForURL(url,settings);
    if (!proxies) return 2;
    for (CFIndex i=0;i<CFArrayGetCount(proxies);i++) {
        CFDictionaryRef d=CFArrayGetValueAtIndex(proxies,i);
        CFStringRef type=CFDictionaryGetValue(d,kCFProxyTypeKey);
        printf("Route %ld: %s\n", (long)i+1, (type && CFEqual(type,kCFProxyTypeNone)) ? "direct" : "proxy or auto-config");
    }
    CFRelease(proxies); CFRelease(url); CFRelease(settings);
    return 0;
}
