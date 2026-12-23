#include <JavaScriptCore/JavaScript.h>
#include <stdio.h>

int main(void) {
    setbuf(stdout, NULL);
    puts("Creating a local JavaScript context");
    JSGlobalContextRef context = JSGlobalContextCreate(NULL);
    JSStringRef expression = JSStringCreateWithUTF8CString("[2,3,7].reduce((s, x) => s+x, 0)");
    JSValueRef error = NULL;
    JSValueRef result = JSEvaluateScript(context, expression, NULL, NULL, 1, &error);
    int pass = !error && result && JSValueIsNumber(context, result) &&
               JSValueToNumber(context, result, NULL) == 12;
    JSStringRelease(expression);
    JSGlobalContextRelease(context);
    puts(pass ? "Local JavaScript passed" : "Local JavaScript failed");
    return !pass;
}
