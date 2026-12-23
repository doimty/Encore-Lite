// metallib_compile_check <library.metallib> [mode]
//
// Compiles every function of a Metal library on the phone's GPU stack, which the stock `encore-swiftui-harness metallib` does not:
// it specializes function constants (mode 0: all 0/false, mode 1: all 1/true), compiles vertex, fragment, kernel and visible/stitchable
// functions into pipelines (a stub function library supplies what a pipeline needs but the library lacks: a partner vertex or fragment
// function, vertex descriptors for [[stage_in]], attachment and depth formats, the `custom_fn`/`custom_blend` extension functions
// of RenderBox), and prints
//   OK|FAIL|SKIP <stage> <name>[: error]     FAIL = the compiler refused it; SKIP = no valid pipeline descriptor could be built
//   SUMMARY total=.. ok=.. skip(descriptor)=.. fail=.. function_fail=..
// It exists to check scripts/modern/retarget_metallib.py output: a library that was converted must show fail=0.
//
// Build (no iphoneos SDK: the macOS headers plus the iOS 16 text stubs of build/sdk131/ios16_tbds):
//   T=build/sdk131/ios16_tbds; mkdir -p /tmp/fw/Foundation.framework /tmp/fw/Metal.framework
//   cp $T/Foundation.tbd /tmp/fw/Foundation.framework/; cp $T/Metal.tbd /tmp/fw/Metal.framework/
//   clang -target arm64-apple-ios16.0 -isysroot $(xcrun --show-sdk-path) -Wno-incompatible-sysroot -fobjc-arc -O1 -c metallib-compile-check.m -o /tmp/mcc.o
//   xcrun ld -arch arm64 -platform_version ios 16.0 16.0 -o /tmp/mcc /tmp/mcc.o -F /tmp/fw -framework Foundation -framework Metal \
//       $T/libSystem.B.dylib.tbd $T/libobjc.A.dylib.tbd && codesign -f -s - /tmp/mcc
// Run: the phone only gives a process a GPU device, and lets it run, from the places the jailbreak trusts such as /usr/local/bin
// (copies under /tmp, /var/root, /var/mobile or /cores are killed or get no device), so install it there under a name of its own:
//   local/takeover/phone 'cat > /usr/local/bin/enc_mcc && chmod +x /usr/local/bin/enc_mcc' < /tmp/mcc
//   local/takeover/phone 'cat > /tmp/x.metallib' < x.metallib; local/takeover/phone '/usr/local/bin/enc_mcc /tmp/x.metallib'
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static MTLFunctionConstantValues *values(id<MTLFunction> f, int mode) {
    MTLFunctionConstantValues *v = [MTLFunctionConstantValues new];
    for (NSString *name in f.functionConstantsDictionary) {
        MTLFunctionConstant *c = f.functionConstantsDictionary[name];
        union { uint32_t u[4]; float f[4]; } buf = {{0}};
        if (mode) buf.u[0] = 1;
        switch (c.type) {
        case MTLDataTypeBool: { bool b = mode; [v setConstantValue:&b type:c.type withName:name]; break; }
        case MTLDataTypeFloat: { float x = mode; [v setConstantValue:&x type:c.type withName:name]; break; }
        default: [v setConstantValue:&buf type:c.type withName:name]; break;
        }
    }
    return v;
}

static MTLVertexDescriptor *vertex_descriptor(id<MTLFunction> f) {
    NSArray<MTLAttribute *> *attrs = f.stageInputAttributes;
    if (!attrs.count) return nil;
    MTLVertexDescriptor *vd = [MTLVertexDescriptor new];
    int buf = 20;
    for (MTLAttribute *a in attrs) {
        MTLVertexFormat fmt = MTLVertexFormatInvalid; NSUInteger size = 0;
        switch (a.attributeType) {
        case MTLDataTypeFloat: fmt = MTLVertexFormatFloat; size = 4; break;
        case MTLDataTypeFloat2: fmt = MTLVertexFormatFloat2; size = 8; break;
        case MTLDataTypeFloat3: fmt = MTLVertexFormatFloat3; size = 12; break;
        case MTLDataTypeFloat4: fmt = MTLVertexFormatFloat4; size = 16; break;
        case MTLDataTypeInt: fmt = MTLVertexFormatInt; size = 4; break;
        case MTLDataTypeInt2: fmt = MTLVertexFormatInt2; size = 8; break;
        case MTLDataTypeInt3: fmt = MTLVertexFormatInt3; size = 12; break;
        case MTLDataTypeInt4: fmt = MTLVertexFormatInt4; size = 16; break;
        case MTLDataTypeUInt: fmt = MTLVertexFormatUInt; size = 4; break;
        case MTLDataTypeUInt2: fmt = MTLVertexFormatUInt2; size = 8; break;
        case MTLDataTypeUInt3: fmt = MTLVertexFormatUInt3; size = 12; break;
        case MTLDataTypeUInt4: fmt = MTLVertexFormatUInt4; size = 16; break;
        case MTLDataTypeHalf2: fmt = MTLVertexFormatHalf2; size = 4; break;
        case MTLDataTypeHalf4: fmt = MTLVertexFormatHalf4; size = 8; break;
        default: fmt = MTLVertexFormatFloat4; size = 16; break;
        }
        vd.attributes[a.attributeIndex].format = fmt;
        vd.attributes[a.attributeIndex].offset = 0;
        vd.attributes[a.attributeIndex].bufferIndex = buf;
        vd.layouts[buf].stride = size;
        buf++;
    }
    return vd;
}

static BOOL is_validation(NSString *m) {
    for (NSString *k in @[@"pixel format", @"mismatching", @"not written by", @"RasterizationEnabled", @"enough components",
                          @"color attachment", @"Fragment input", @"must have", @"render target", @"stage_in", @"depthAttachment"])
        if ([m containsString:k]) return YES;
    return NO;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        if (argc < 2) return 2;
        int mode = argc > 2 ? atoi(argv[2]) : 0;
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) { printf("NODEVICE\n"); return 1; }
        NSError *err = nil;
        id<MTLLibrary> lib = [dev newLibraryWithURL:[NSURL fileURLWithPath:@(argv[1])] error:&err];
        if (!lib) { printf("LIBFAIL %s\n", err.localizedDescription.UTF8String); return 1; }
        id<MTLLibrary> stub = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
                               "vertex float4 stub_vs(uint i [[vertex_id]]) { return float4(0,0,0,1); }\n"
                               "fragment half4 stub_fs() { return half4(0); }\n"
                               "kernel void stub_k(device float *o [[buffer(0)]]) { o[0] = 1; }\n" options:nil error:&err];
        if (!stub) printf("(no stub library: %s)\n", err.localizedDescription.UTF8String);
        id<MTLLibrary> vis = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
            "[[visible]] half4 custom_fn(float2 p, half4 c, constant float *a, device const uchar *b, texture2d<half> t0, texture2d<half> t1, texture2d<half> t2) { return c; }\n"
            "[[visible]] half4 custom_blend(float2 p, half4 c, constant float *a, device const uchar *b, texture2d<half> t0, texture2d<half> t1, texture2d<half> t2) { return c; }\n" options:nil error:&err];
        if (!vis) printf("(no visible stub library: %s)\n", err.localizedDescription.UTF8String);
        NSArray *visFns = vis ? @[[vis newFunctionWithName:@"custom_fn"], [vis newFunctionWithName:@"custom_blend"]] : @[];
        id<MTLFunction> stubvs = [stub newFunctionWithName:@"stub_vs"], stubfs = [stub newFunctionWithName:@"stub_fs"];
        NSArray *names = [lib.functionNames sortedArrayUsingSelector:@selector(compare:)];
        NSMutableDictionary<NSString *, id<MTLFunction>> *fns = [NSMutableDictionary new];
        NSMutableArray *vertexNames = [NSMutableArray new];
        int ok = 0, fail = 0, skip = 0, fnfail = 0;
        NSMutableDictionary *hist = [NSMutableDictionary new];
        void (^note)(NSString *) = ^(NSString *m) {
            NSString *key = [m substringToIndex:MIN(m.length, 100)];
            hist[key] = @([hist[key] intValue] + 1);
        };
        for (NSString *name in names) {
            id<MTLFunction> proto = [lib newFunctionWithName:name];
            if (!proto) { printf("FNFAIL %s\n", name.UTF8String); fnfail++; continue; }
            id<MTLFunction> fn = proto;
            if (proto.functionConstantsDictionary.count) {
                NSError *e = nil;
                fn = [lib newFunctionWithName:name constantValues:values(proto, mode) error:&e];
                if (!fn) {
                    NSString *m = e.localizedDescription ?: @"?";
                    printf("FNFAIL %s: %s\n", name.UTF8String, [m substringToIndex:MIN(m.length, 150)].UTF8String);
                    note(m); fnfail++; continue;
                }
            }
            fns[name] = fn;
            if (fn.functionType == MTLFunctionTypeVertex) [vertexNames addObject:name];
        }
        NSArray *formatSets = @[@[@(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRG16Float)], @[@(MTLPixelFormatRGBA16Float)],
                                @[@(MTLPixelFormatRGBA8Unorm)], @[@(MTLPixelFormatRGBA32Float), @(MTLPixelFormatRG32Float)],
                                @[@(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRGBA16Float)],
                                @[@(MTLPixelFormatRG16Float)], @[@(MTLPixelFormatR16Float)], @[@(MTLPixelFormatRGBA32Float)],
                                @[@(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRGBA16Float)],
                                @[@(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm), @(MTLPixelFormatRGBA8Unorm)],
                                @[@(MTLPixelFormatRGBA16Float), @(MTLPixelFormatRG32Float), @(MTLPixelFormatRGBA16Float)],
                                @[]];
        for (NSString *name in names) {
            id<MTLFunction> fn = fns[name]; if (!fn) continue;
            NSError *e = nil; id pso = nil; const char *stage = "?"; NSString *lastValidation = nil; BOOL compileError = NO, linkedOK = NO;
            if (fn.functionType == MTLFunctionTypeKernel) {
                stage = "kernel";
                pso = [dev newComputePipelineStateWithFunction:fn error:&e];
            } else if (fn.functionType == MTLFunctionTypeVertex) {
                stage = "vertex";
                MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
                d.vertexFunction = fn; d.fragmentFunction = stubfs;
                d.vertexDescriptor = vertex_descriptor(fn);
                d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
                pso = [dev newRenderPipelineStateWithDescriptor:d error:&e];
            } else if (fn.functionType == MTLFunctionTypeFragment) {
                stage = "fragment";
                NSMutableArray *vs = [NSMutableArray array];
                if (stubvs) [vs addObject:stubvs];
                for (NSString *vn in vertexNames) [vs addObject:fns[vn]];
                for (id v in vs) {
                    for (NSArray *fmts in formatSets) {
                        MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
                        d.vertexFunction = v; d.fragmentFunction = fn;
                        d.vertexDescriptor = vertex_descriptor(v);
                        d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
                        for (NSUInteger i = 0; i < fmts.count; i++) d.colorAttachments[i].pixelFormat = (MTLPixelFormat)[fmts[i] unsignedIntegerValue];
                        e = nil; pso = [dev newRenderPipelineStateWithDescriptor:d error:&e];
                        if (!pso && [e.localizedDescription containsString:@"unresolved visible function reference"] && visFns.count) {
                            MTLLinkedFunctions *lf = [MTLLinkedFunctions new]; lf.functions = visFns;
                            d.fragmentLinkedFunctions = lf;
                            e = nil; pso = [dev newRenderPipelineStateWithDescriptor:d error:&e];
                            if (pso) linkedOK = YES;
                        }
                        if (pso) break;
                        NSString *m = e.localizedDescription ?: @"?";
                        if (is_validation(m)) { lastValidation = m; continue; }
                        compileError = YES; break;
                    }
                    if (pso || compileError) break;
                }
            } else {
                // visible / stitchable / other function types: link into a trivial compute pipeline
                stage = "linked";
                if (!stub) continue;
                id<MTLFunction> k = [stub newFunctionWithName:@"stub_k"];
                MTLComputePipelineDescriptor *d = [MTLComputePipelineDescriptor new];
                d.computeFunction = k;
                MTLLinkedFunctions *lf = [MTLLinkedFunctions new];
                lf.functions = @[fn];
                d.linkedFunctions = lf;
                pso = [dev newComputePipelineStateWithDescriptor:d options:MTLPipelineOptionNone reflection:nil error:&e];
            }
            if (pso) { ok++; printf("OK %s %s%s\n", stage, name.UTF8String, linkedOK ? " (with stub linked custom functions)" : ""); }
            else {
                NSString *m = e.localizedDescription ?: @"?";
                if (!compileError && is_validation(m)) {
                    NSString *lv = lastValidation ?: m;
                    skip++; printf("SKIP %s %s: %s\n", stage, name.UTF8String, [lv substringToIndex:MIN(lv.length, 100)].UTF8String);
                } else {
                    fail++; printf("FAIL %s %s: %s\n", stage, name.UTF8String, [m substringToIndex:MIN(m.length, 150)].UTF8String);
                    note(m);
                }
            }
        }
        printf("SUMMARY total=%lu ok=%d skip(descriptor)=%d fail=%d function_fail=%d\n", (unsigned long)lib.functionNames.count, ok, skip, fail, fnfail);
        for (NSString *k in hist) printf("  %d x %s\n", [hist[k] intValue], k.UTF8String);
    }
    return 0;
}
