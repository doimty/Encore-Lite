import Metal
// SwiftUI 27 harness for the EncoreModern stack: host a view off-screen, report layout, layers and pixels.
//   encore-swiftui-harness [width] [height] [--plain-button] [--verify] [--archive] [--bridges]
import UIKit
import SwiftUI
import Observation
private struct HarnessMarker: EnvironmentKey { static let defaultValue = "missing" }
extension EnvironmentValues {
    var harnessMarker: String { get { self[HarnessMarker.self] } set { self[HarnessMarker.self] = newValue } }
}

struct Sample: View {
    var body: some View {
        let _ = print("Sample.body evaluated")
        VStack(spacing: 12) {
            Text("Hello SwiftUI 27").font(.title).foregroundStyle(.red)
            Image(systemName: "star.fill").foregroundStyle(.orange)
            Rectangle().fill(Color(uiColor: .systemBlue)).frame(width: 120, height: 40)
            Label("First", systemImage: "star.fill").labelStyle(.titleAndIcon)
            Text("Second").multilineTextAlignment(.center)
            Text("Third").multilineTextAlignment(.trailing)
            if CommandLine.arguments.contains("--plain-button") {
                Button("Tap me") { print("tapped") }.buttonStyle(.plain)
            } else {
                Button("Tap me") { print("tapped") }
            }
        }
        .padding()
    }
}

setvbuf(stdout, nil, _IONBF, 0)
let args = CommandLine.arguments

// shaders <dir>: draw FoilSweep(.metallib and -original) offscreen and print the middle pixel. On 22 December 2026
// all three matched: the ported SwiftUI applies no custom shader, converted or not.
if args.count > 2, args[1] == "shaders" {
    MainActor.assumeIsolated {
        for name in ["none", "FoilSweep", "FoilSweep-original"] {
            let canvas = Canvas { context, size in
                if name != "none", #available(iOS 17.0, *) {
                    let library = ShaderLibrary(url: URL(fileURLWithPath: args[2]).appendingPathComponent(name + ".metallib"))
                    context.addFilter(.colorShader(library.foilSweep(.float2(Float(size.width), Float(size.height)), .float(0.5))))
                }
                context.drawLayer { $0.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.indigo)) }
            }.frame(width: 104, height: 70)
            if #available(iOS 17.0, *) {
                let renderer = ImageRenderer(content: canvas)
                guard let image = renderer.cgImage, let data = image.dataProvider?.data as Data? else { print(name, "no image"); continue }
                let middle = (image.height / 2) * image.bytesPerRow + (image.width / 2) * 4
                print(name, image.width, image.height, Array(data[middle ..< middle + 4]))
            }
        }
    }
    exit(0)
}

// sizing: the ways UIKit code asks a hosted view how tall it is (self-sizing cells).
if args.count > 1, args[1] == "sizing" {
    MainActor.assumeIsolated {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 812))
        let content = HStack { Color.red.frame(width: 56, height: 56); Text("Nearby") }.padding(.vertical, 8)
        let host = UIHostingController(rootView: content)
        window.addSubview(host.view)
        host.view.frame = CGRect(x: 0, y: 200, width: 351, height: 150)
        window.isHidden = false
        host.view.layoutIfNeeded()
        var cls: AnyClass? = type(of: host.view!)
        while let c = cls, c !== NSObject.self {
            var n: UInt32 = 0
            let methods = class_copyMethodList(c, &n)
            var found: [String] = []
            for i in 0..<Int(n) {
                let name = NSStringFromSelector(method_getName(methods![i]))
                if name.range(of: "intrinsic|LayoutSize|layoutSize|hostsLayoutEngine|LayoutFitting|layoutHeight|AxesForDeriving|BaselineOffsets", options: .regularExpression) != nil { found.append(name) }
            }
            free(methods)
            print("class", NSStringFromClass(c).prefix(60), found.prefix(14).joined(separator: " "))
            cls = class_getSuperclass(c)
            if c === UIView.self { break }
        }
        print("sizeThatFits", host.sizeThatFits(in: CGSize(width: 351, height: CGFloat.greatestFiniteMagnitude)))
        print("view sizeThatFits", host.view.sizeThatFits(CGSize(width: 351, height: CGFloat.greatestFiniteMagnitude)))
        print("intrinsic", host.view.intrinsicContentSize)
        print("fitting", host.view.systemLayoutSizeFitting(CGSize(width: 351, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel))
        print("fitting compressed", host.view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize))
        if #available(iOS 16.0, *) {
            host.sizingOptions = .intrinsicContentSize
            host.view.setNeedsLayout(); host.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            print("intrinsic with option", host.view.intrinsicContentSize)
            print("fitting with option", host.view.systemLayoutSizeFitting(CGSize(width: 351, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel))
        }
        // A self-sizing cell: a container whose height comes only from constraints to the hosted view.
        for option in [false, true] {
            let cell = UIView(frame: CGRect(x: 0, y: 400, width: 351, height: 150))
            let inner = UIHostingController(rootView: content)
            if option, #available(iOS 16.0, *) { inner.sizingOptions = .intrinsicContentSize }
            window.addSubview(cell); cell.addSubview(inner.view)
            inner.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([inner.view.leadingAnchor.constraint(equalTo: cell.leadingAnchor), inner.view.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
                                         inner.view.topAnchor.constraint(equalTo: cell.topAnchor), inner.view.bottomAnchor.constraint(equalTo: cell.bottomAnchor)])
            cell.layoutIfNeeded()
            print("cell option", option, cell.systemLayoutSizeFitting(CGSize(width: 351, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel))
        }
    }
    exit(0)
}

// nested: the environment (objects, custom keys, colour scheme) reaching a hosting view inside a platform view
// controller, and later changes to it. grid: the height of a horizontally scrolling LazyHGrid of three rows; native
// SwiftUI 27 on a Mac gives 160 and 176.
if args.count > 1, args[1] == "nested" || args[1] == "grid" {
    final class Model: ObservableObject { @Published var name = "first" }
    struct Inner: View {
        @EnvironmentObject var model: Model
        @Environment(\.self) var values
        var body: some View {
            let _ = print("inner object:", model.name, "key:", values.harnessMarker, "scheme:", values.colorScheme)
            Text(model.name)
        }
    }
    struct Bridge: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> UIViewController {
            let parent = UIViewController(), child = UIHostingController(rootView: Inner())
            parent.addChild(child); parent.view.addSubview(child.view); child.view.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
            child.didMove(toParent: parent)
            return parent
        }
        func updateUIViewController(_ controller: UIViewController, context: Context) {}
    }
    struct Outer: View {
        @ObservedObject var model: Model
        var body: some View {
            Bridge().environmentObject(model).environment(\.harnessMarker, model.name + " marker").environment(\.colorScheme, .dark)
        }
    }
    struct Row: View {
        var body: some View { HStack { Color.red.frame(width: 48, height: 48); Text("Title"); Spacer() }.frame(width: 300) }
    }
    struct Grid: View {
        let spacing: CGFloat
        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    ScrollView(.horizontal) {
                        LazyHGrid(rows: Array(repeating: GridItem(.flexible(), spacing: spacing), count: 3), spacing: 0) {
                            ForEach(0..<9, id: \.self) { _ in Row() }
                        }
                    }.background(GeometryReader { proxy in Color.clear.onAppear { print("grid spacing", spacing, "size", proxy.size) } })
                }
            }
        }
    }
    MainActor.assumeIsolated {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 812))
        window.isHidden = false
        func show<V: View>(_ view: V) {
            window.rootViewController = UIHostingController(rootView: view)
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        }
        if args[1] == "grid" { show(Grid(spacing: 8)); show(Grid(spacing: 16)) } else {
            let model = Model()
            show(Outer(model: model))
            print("child controllers of the host:", window.rootViewController!.children.count)
            model.name = "second"
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            let host = window.rootViewController!
            window.rootViewController = UIViewController()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            print("child controllers after leaving the window:", host.children.count)
        }
    }
    exit(0)
}

// menu: a Menu's button must be drawn at its label's size, with the default and with an app's own button style.
if args.count > 1, args[1] == "menu" {
    struct Boxed: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.padding(8).background(Color.yellow) }
    }
    struct Menus: View {
        var body: some View {
            HStack {
                Menu { Button("a") {} } label: { Color.red.frame(width: 20, height: 20) }
                Menu { Button("b") {} } label: { Color.blue.frame(width: 24, height: 24) }.buttonStyle(Boxed())
            }
        }
    }
    func tree(_ view: UIView, _ depth: Int) {
        print(String(repeating: "  ", count: depth) + "\(String(describing: type(of: view)).prefix(60)) \(view.frame) alpha=\(view.alpha) hidden=\(view.isHidden)")
        view.subviews.forEach { tree($0, depth + 1) }
    }
    MainActor.assumeIsolated {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 200))
        window.isHidden = false
        window.rootViewController = UIHostingController(rootView: Menus())
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        tree(window.rootViewController!.view, 0)
    }
    exit(0)
}

// clips: several clip shapes per view, over drawn and platform content, with the clip set changing while on
// screen (SwiftUI keeps one mask layer per clip and rebuilds the sublayer array).
if args.count > 1, args[1] == "clips" {
    final class Model: ObservableObject { @Published var step = 0 }
    struct Platform: UIViewRepresentable {
        func makeUIView(context: Context) -> UIView { let v = UIView(); v.backgroundColor = .systemBlue; return v }
        func updateUIView(_ uiView: UIView, context: Context) {}
    }
    struct Clips: View {
        @ObservedObject var model: Model
        @ViewBuilder func clipped<V: View>(_ view: V, _ count: Int) -> some View {
            switch count {
            case 0: view
            case 1: view.clipShape(Circle())
            case 2: view.clipShape(Circle()).offset(x: 8).clipShape(Capsule())
            default: view.clipShape(Circle()).offset(x: 8).clipShape(Capsule()).offset(x: -4)
                    .clipShape(RoundedRectangle(cornerRadius: 8)).offset(y: 6).clipShape(Ellipse())
            }
        }
        var body: some View {
            VStack {
                clipped(Platform().frame(width: 100, height: 60), model.step % 4)
                clipped(Platform().frame(width: 100, height: 60), (model.step + 3) % 4)
                clipped(Text("drawn").padding().background(Color.red), (model.step + 1) % 4)
                clipped(Platform().frame(width: 100, height: 60).blur(radius: 1), (model.step + 2) % 4)
            }
        }
    }
    let selector = NSSelectorFromString("setSublayers:")
    let method = class_getInstanceMethod(CALayer.self, selector)!
    typealias Set = @convention(c) (CALayer, Selector, CFArray?) -> Void
    let original = unsafeBitCast(method_getImplementation(method), to: Set.self)
    let logged: @convention(block) (CALayer, CFArray?) -> Void = { layer, array in
        if let array { print("setSublayers", type(of: layer), (0..<CFArrayGetCount(array)).map { CFArrayGetValueAtIndex(array, $0).map { "\(Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue())".prefix(60) } ?? "NULL" }, "array", type(of: array as AnyObject)) }
        original(layer, selector, array)
    }
    method_setImplementation(method, imp_implementationWithBlock(logged))
    let model = Model()
    let host = UIHostingController(rootView: Clips(model: model))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 700))
    window.rootViewController = host
    window.isHidden = false
    host.view.frame = window.bounds
    for step in 0..<12 {
        model.step = step
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        print("step", step, "ok")
    }
    func layers(_ l: CALayer, _ d: Int) {
        print(String(repeating: " ", count: d) + "layer \(type(of: l)) sublayers=\(l.sublayers?.count ?? 0) mask=\(l.mask.map { "\(type(of: $0))(\($0.sublayers?.count ?? 0))" } ?? "-")")
        l.sublayers?.forEach { layers($0, d + 1) }
    }
    layers(host.view.layer, 0)
    exit(0)
}

// metal: content SwiftUI renders through RenderBox's Metal shaders.
if args.count > 1, args[1] == "metal" {
    struct Metal: View {
        var body: some View {
            VStack {
                ZStack { LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom); Text("group").foregroundColor(.white) }
                    .frame(width: 200, height: 80).drawingGroup()
                Circle().fill(.angularGradient(colors: [.green, .yellow], center: .center, startAngle: .zero, endAngle: .degrees(360)))
                    .frame(width: 80, height: 80).blur(radius: 3).drawingGroup()
                Canvas { c, size in c.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(.orange)) }
                    .frame(width: 60, height: 60).drawingGroup()
            }
        }
    }
    let host = UIHostingController(rootView: Metal())
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 500))
    window.rootViewController = host
    window.isHidden = false
    host.view.frame = window.bounds
    host.view.layoutIfNeeded()
    CATransaction.flush()
    RunLoop.main.run(until: Date().addingTimeInterval(4))
    print("metal done")
    exit(0)
}

// metallib <path>: which functions of a shader library this GPU stack can load and specialize.
if args.count > 2, args[1] == "metallib" {
    let device = MTLCreateSystemDefaultDevice()!
    var info = Dl_info()
    dladdr(unsafeBitCast(type(of: device as AnyObject), to: UnsafeRawPointer.self), &info)
    print("device", type(of: device as AnyObject), info.dli_fname.map { String(cString: $0) } ?? "?")
    do {
        let library = try device.makeLibrary(URL: URL(fileURLWithPath: args[2]))
        print("library loaded, functions:", library.functionNames.count, library.functionNames.sorted().prefix(12))
        let names = library.functionNames.sorted()
        let plain = names.compactMap { library.makeFunction(name: $0) }
        let vertices = plain.filter { $0.functionType == .vertex }, fragments = plain.filter { $0.functionType == .fragment }
        print("vertex", vertices.count, "fragment", fragments.count, "kernel", plain.filter { $0.functionType == .kernel }.count)
        var made = 0, errors: [String: Int] = [:]
        for function in plain.filter({ $0.functionType == .fragment || $0.functionType == .kernel }) {
            guard function.functionConstantsDictionary.isEmpty else { continue }
            do {
                if function.functionType == .kernel { _ = try device.makeComputePipelineState(function: function) }
                else {
                    let d = MTLRenderPipelineDescriptor()
                    d.vertexFunction = vertices.first { $0.functionConstantsDictionary.isEmpty }
                    d.fragmentFunction = function
                    d.colorAttachments[0].pixelFormat = .bgra8Unorm
                    _ = try device.makeRenderPipelineState(descriptor: d)
                }
                made += 1
            } catch { errors[String(error.localizedDescription.prefix(120)), default: 0] += 1 }
        }
        if args.count > 3 {
            // asynchronous creation of every render pipeline, repeated, as apps do while launching
            let group = DispatchGroup()
            for _ in 0..<20 {
                for function in plain.filter({ $0.functionType == .fragment && $0.functionConstantsDictionary.isEmpty }) {
                    let d = MTLRenderPipelineDescriptor()
                    d.vertexFunction = vertices.first { $0.functionConstantsDictionary.isEmpty }
                    d.fragmentFunction = function
                    d.colorAttachments[0].pixelFormat = .bgra8Unorm
                    group.enter()
                    device.makeRenderPipelineState(descriptor: d) { _, error in group.leave() }
                }
            }
            print("async wait:", group.wait(timeout: .now() + 30) == .success ? "all answered" : "timed out")
        }
        print("compiled", made, "errors", errors.count)
        errors.prefix(5).forEach { print(" ", $0.value, $0.key) }
    } catch { print("library error:", error.localizedDescription) }
    exit(0)
}

// Apps' own SwiftUI shader effects, converted by retarget_metallib.py. Shown when
// /private/var/tmp/encore-harness-shaders exists; copy the libraries into the app bundle. (An unconverted library
// cannot be stitched on iOS 16: the compiler service aborts.)
@available(iOS 18.0, *)
struct ShaderCheck: View {
    func library(_ name: String) -> ShaderLibrary {
        ShaderLibrary(url: Bundle.main.bundleURL.appendingPathComponent(name + ".metallib"))
    }
    var card: some View {
        Text("Encore").font(.title2).bold().foregroundStyle(.white).frame(width: 104, height: 70)
            .background(.linearGradient(colors: [.indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
    func row(_ suffix: String) -> some View {
        VStack(spacing: 8) {
            Text(suffix.isEmpty ? "converted" : "original").font(.headline)
            HStack(spacing: 8) {
                card.colorEffect(library("HoloFinish" + suffix).holoMirror(.float2(104, 70), .float(0.3), .float(0.2), .float(0.5),
                    .float(0.4), .float(2), .float(1.2), .float(0.5), .float(0.2)))
                card.colorEffect(library("FoilSweep" + suffix).foilSweep(.float2(104, 70), .float(0.5)))
                card.layerEffect(library("Strokes" + suffix).strokePixels(.boundingRect, .color(.red), .float(4), .float(1),
                    .float(16), .float(3)), maxSampleOffset: CGSize(width: 8, height: 8))
            }
            card.layerEffect(library("Sticker" + suffix).StickerPeel(.float2(104, 70), .float2(60, 30), .float2(104, 70),
                .float2(0, 0), .float2(104, 70)), maxSampleOffset: CGSize(width: 104, height: 70))
        }
    }
    func canvas(_ suffix: String) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.addFilter(.colorShader(library("FoilSweep" + suffix).foilSweep(.float2(Float(size.width), Float(size.height)), .float(0.5))))
            context.drawLayer { layer in layer.fill(Path(rect), with: .color(.indigo)) }
        }.frame(width: 104, height: 70)
    }
    var body: some View {
        VStack(spacing: 16) {
            row("")
            Text("canvas filter")
            canvas("")
        }
            .task {
                for suffix in [""] {
                    let shaders: [(String, Shader, Shader.UsageType)] = [
                        ("holo", library("HoloFinish" + suffix).holoMirror(.float2(104, 70), .float(0.3), .float(0.2), .float(0.5),
                            .float(0.4), .float(2), .float(1.2), .float(0.5), .float(0.2)), .colorEffect),
                        ("foil", library("FoilSweep" + suffix).foilSweep(.float2(104, 70), .float(0.5)), .colorEffect),
                    ]
                    for (name, shader, use) in shaders {
                        do { try await shader.compile(as: use); NSLog("harness-shader %@%@ compiled", name, suffix) }
                        catch { NSLog("harness-shader %@%@ failed: %@", name, suffix, String(describing: error)) }
                    }
                }
                NSLog("harness-shader done")
            }
    }
}

// Installed as an app (build.py --app): SwiftUI animations on screen, which a command-line process cannot show.
@available(iOS 18.0, *)
struct SlideRenderer: TextRenderer {
    var progress: Double
    var animatableData: Double { get { progress } set { progress = newValue } }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var runs = 0
        for line in layout { for _ in line { runs += 1 } }
        NSLog("harness-view draw progress=%.2f lines=%d runs=%d clip=%@", progress, layout.count, runs, NSCoder.string(for: context.clipBoundingRect))
        for line in layout {
            var copy = context
            copy.translateBy(x: (1 - progress) * 100, y: 0)
            copy.draw(line)
        }
    }
}

struct AnimationCheck: View {
    final class Model: ObservableObject { @Published var shown = false }
    @ObservedObject var model = AnimationCheck.shared
    static let shared = Model()
    var body: some View {
        let shown = model.shown
        return VStack(spacing: 24) {
            Text("offset animation").font(.title2).offset(x: shown ? 0 : 150)
            if shown { Text("transition").font(.title2).transition(.move(edge: .trailing)) }
            Rectangle().frame(width: shown ? 200 : 20, height: 20)
            if #available(iOS 18.0, *) {
                Text("renderer animation").font(.title2).textRenderer(SlideRenderer(progress: shown ? 1 : 0))
                Text("renderer static").font(.title2).textRenderer(SlideRenderer(progress: 1))
                Text("centred renderer text that wraps onto\nshort").font(.title2).multilineTextAlignment(.center)
                    .textRenderer(SlideRenderer(progress: 1)).frame(width: 260).border(.blue)
                Text("centred plain text that wraps onto\nshort").font(.title2).multilineTextAlignment(.center)
                    .frame(width: 260).border(.blue)
            }
            TimelineView(.animation) { context in
                Text("timeline \(Int(context.date.timeIntervalSince1970 * 10) % 1000)")
            }
            Text(shown ? "toggled" : "waiting")
            if #available(iOS 18.0, *) {
                // Drawn by RenderBox's own shaders: shows whether the retargeted metallib renders.
                MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: [.red, .yellow, .blue, .green])
                    .frame(width: 200, height: 40)
                HStack(spacing: 16) {
                    Canvas { context, size in
                        context.addFilter(.alphaThreshold(min: 0.5, color: .purple))
                        context.addFilter(.blur(radius: 8))
                        context.drawLayer { layer in
                            for x in [30.0, 62.0] { layer.fill(Circle().path(in: CGRect(x: x, y: 6, width: 40, height: 40)), with: .color(.black)) }
                        }
                    }.frame(width: 130, height: 52)
                    VStack { Text("group").font(.title).bold().foregroundStyle(.linearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)) }
                        .padding(6).background(.yellow).saturation(0.5).hueRotation(.degrees(40)).drawingGroup()
                }
            }
        }
        .onAppear {
            NSLog("harness-view appeared")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                withAnimation(.easeInOut(duration: 1)) { model.shown = true }
            }
        }
    }
}

// Flag /private/var/tmp/encore-harness-dark (app declares no style, so the window is forced dark as an app's
// Info.plist would): every way of colouring text, to see which resolves against the wrong appearance.
struct DarkCheck: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var hsize
    @Environment(\.verticalSizeClass) private var vsize
    @Environment(\.layoutDirection) private var direction
    @Environment(\.displayScale) private var scale
    @Environment(\.legibilityWeight) private var weight
    var body: some View {
        let _ = NSLog("harness-view scheme %@ contrast %@ type %@ h %@ v %@ dir %@ scale %f weight %@", scheme == .dark ? "dark" : "light",
                      String(describing: contrast), String(describing: typeSize), String(describing: hsize), String(describing: vsize),
                      String(describing: direction), Double(scale), String(describing: weight))
        VStack(alignment: .leading, spacing: 10) {
            Text(scheme == .dark ? "scheme dark" : "scheme light").foregroundStyle(.gray)
            Text("plain")
            Text("title2 bold").font(.title2).bold()
            Text("headline").font(.headline)
            Text("body semibold").fontWeight(.semibold)
            Text("style primary").foregroundStyle(.primary)
            Text("colour primary").foregroundColor(.primary)
            Text("UIColor label").foregroundColor(Color(uiColor: .label))
            Text("UIFont").font(Font(UIFont.systemFont(ofSize: 17, weight: .semibold) as CTFont))
            Text(AttributedString("attributed"))
            Label("label", systemImage: "star")
            Text("nil colour").foregroundColor(nil).font(.headline)
            HStack { Text("in HStack").font(.headline); Spacer() }
        }
        .padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.35))
    }
}

// Flag /private/var/tmp/encore-harness-tap: does the first tap after launch act? The same button plain, in a
// ScrollView, and in a paged TabView.
struct TapCheck: View {
    final class Model: ObservableObject { @Published var a = 0; @Published var b = 0 }
    @StateObject private var model = Model()
    var body: some View {
        VStack(spacing: 30) {
            Button("plain \(model.a)") { model.a += 1 }.font(.title).frame(height: 80)
            ScrollView { Button("scrolled \(model.b)") { model.b += 1 }.font(.title).frame(maxWidth: .infinity, minHeight: 80) }.frame(height: 120)
        }
    }
}

@available(iOS 17.0, *)
// Flag /private/var/tmp/encore-harness-observe: do later changes reach the screen? Observation (by hand, without the
// macro), ObservableObject, .task and an AsyncStream; each number should end at 2.
final class Tracked: Observable {
    private let registrar = ObservationRegistrar()
    private var stored = 0
    var value: Int {
        get { registrar.access(self, keyPath: \.value); return stored }
        set { registrar.withMutation(of: self, keyPath: \.value) { stored = newValue } }
    }
}
@available(iOS 17.0, *)
struct ObserveCheck: View {
    final class Model: ObservableObject { @Published var object = 0; @Published var task = 0; @Published var stream = 0 }
    @StateObject private var model = Model()
    let tracked: Tracked
    var body: some View {
        VStack(spacing: 20) {
            Text("observation \(tracked.value)")
            Text("object \(model.object)")
            Text("task \(model.task)")
            Text("stream \(model.stream)")
            Child(tracked: tracked)
        }
        .font(.title)
        .onAppear {
            let probe = Tracked()
            withObservationTracking { _ = probe.value } onChange: { NSLog("harness-view observe onChange fired") }
            probe.value = 1
            NSLog("harness-view observe after write")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { tracked.value = 1; model.object = 2 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { tracked.value = 2 }
        }
        .task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            model.task = 2
            let (stream, continuation) = AsyncStream<Int>.makeStream()
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) { continuation.yield(2); continuation.finish() }
            for await value in stream { model.stream = value }
        }
    }
    struct Child: View {
        let tracked: Tracked
        var body: some View { Text("child observation \(tracked.value)") }
    }
}

// Flag /private/var/tmp/encore-harness-toggle: switches must sit inside the padding, not half off the screen.
struct ToggleCheck: View {
    var body: some View {
        VStack(spacing: 24) {
            Toggle("Toggle in padding", isOn: .constant(true))
            Toggle(isOn: .constant(true)) { VStack(alignment: .leading) { Text("Two lines"); Text("A longer second line that wraps onto another line to fill the row completely").font(.caption) } }
            HStack { Text("Hidden label"); Spacer(); Toggle("x", isOn: .constant(true)).labelsHidden() }
            HStack { Toggle("fixed", isOn: .constant(true)).labelsHidden().border(Color.red); Spacer() }
            List { Toggle("In a list", isOn: .constant(true)) }.frame(height: 140)
        }.padding(20)
    }
}

final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        dlopen(Bundle.main.bundlePath + "/rbspy.dylib", RTLD_NOW)   // optional call logger, when copied into the bundle
        window?.rootViewController = UIHostingController(rootView: AnimationCheck())
        if #available(iOS 18.0, *), FileManager.default.fileExists(atPath: "/private/var/tmp/encore-harness-shaders") {
            window?.rootViewController = UIHostingController(rootView: ShaderCheck())
        }
        if FileManager.default.fileExists(atPath: "/private/var/tmp/encore-harness-dark") {
            window?.overrideUserInterfaceStyle = .dark
            let host = UIHostingController(rootView: DarkCheck())
            window?.rootViewController = host
            for (delay, style) in [(5.0, UIUserInterfaceStyle.light)] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [window] in
                    window?.overrideUserInterfaceStyle = style
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        NSLog("harness-view set %ld window %ld host %ld view %ld", style.rawValue,
                              window?.traitCollection.userInterfaceStyle.rawValue ?? -1,
                              host.traitCollection.userInterfaceStyle.rawValue, host.view.traitCollection.userInterfaceStyle.rawValue)
                    }
                }
            }
        }
        if FileManager.default.fileExists(atPath: "/private/var/tmp/encore-harness-tap") {
            window?.rootViewController = UIHostingController(rootView: TapCheck())
        }
        if #available(iOS 17.0, *), FileManager.default.fileExists(atPath: "/private/var/tmp/encore-harness-observe") {
            window?.rootViewController = UIHostingController(rootView: ObserveCheck(tracked: Tracked()))
        }
        if FileManager.default.fileExists(atPath: "/private/var/tmp/encore-harness-toggle") {
            window?.rootViewController = UIHostingController(rootView: ToggleCheck())
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [window] in
                func find(_ v: UIView) {
                    if let s = v as? UISwitch {
                        NSLog("harness-view switch frame %@ intrinsic %@ fits %@ super %@ %@", NSCoder.string(for: s.convert(s.bounds, to: nil)),
                              NSCoder.string(for: s.intrinsicContentSize), NSCoder.string(for: s.sizeThatFits(.zero)),
                              "\(type(of: s.superview!))", NSCoder.string(for: s.superview!.convert(s.superview!.bounds, to: nil)))
                    }
                    v.subviews.forEach(find)
                }
                window.map(find)
            }
        }
        window?.makeKeyAndVisible()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [window] in
            func dump(_ v: UIView, _ d: Int) {
                NSLog("harness-view %@%@ %@ hidden=%d contents=%d", String(repeating: " ", count: d), "\(type(of: v))", NSCoder.string(for: v.frame), v.isHidden ? 1 : 0, v.layer.contents != nil ? 1 : 0)
                if d < 6 { v.subviews.forEach { dump($0, d + 1) } }
            }
            window.map { dump($0, 0) }
        }
        NSLog("harness-view launched")
        return true
    }
}

if args[0].contains("EncoreHarness.app") {
    UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
}

// symbol <bundle path> <asset name>: how UIKit and SwiftUI draw a custom symbol.
if args.count > 3, args[1] == "symbol" {
    let bundle = Bundle(path: args[2])!
    let name = args[3]
    let ui = UIImage(named: name, in: bundle, compatibleWith: nil)
    print("UIImage:", ui as Any, "symbol:", ui?.isSymbolImage as Any, "cgImage:", ui?.cgImage != nil)
    struct Rows: View {
        let name: String, bundle: Bundle
        var body: some View {
            // Lists draw Label icons at large scale, and resizable symbols take the vector path, so cover both.
            VStack {
                HStack {
                    Image(name, bundle: bundle).imageScale(.small)
                    Image(name, bundle: bundle)
                    Image(name, bundle: bundle).imageScale(.large)
                    Image(name, bundle: bundle).resizable().frame(width: 40, height: 40)
                    Image(systemName: "clock").resizable().frame(width: 40, height: 40)
                    Image(systemName: "xmark").resizable().scaledToFit().frame(width: 24, height: 24)
                }
                List {
                    Label { Text("Label custom") } icon: { Image(name, bundle: bundle) }
                    Label { Text("Label system") } icon: { Image(systemName: "star.fill") }
                    Label { Text("Label resizable") } icon: { Image(name, bundle: bundle).resizable().frame(width: 20, height: 20) }
                    HStack { Image(name, bundle: bundle); Text("HStack custom") }
                }
            }
        }
    }
    let rows = UIHostingController(rootView: Rows(name: name, bundle: bundle))
    let rowsWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 700))
    rowsWindow.rootViewController = rows
    rowsWindow.isHidden = false
    rows.view.frame = rowsWindow.bounds
    rows.view.layoutIfNeeded()
    CATransaction.flush()
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    func tree(_ v: UIView, _ d: Int) {
        let extra = (v as? UIImageView).map { "image=\($0.image as Any) tint=\($0.tintColor as Any)" } ?? ""
        print(String(repeating: " ", count: d) + "\(type(of: v)) \(v.frame) \(v.layer.contents != nil ? "contents" : "") \(v.isHidden ? "hidden" : "") alpha=\(v.alpha) \(extra)".prefix(400))
        if d < 14 { v.subviews.forEach { tree($0, d + 1) } }
    }
    tree(rows.view, 0)
    let shot = UIGraphicsImageRenderer(size: rows.view.bounds.size).image { _ in _ = rows.view.drawHierarchy(in: rows.view.bounds, afterScreenUpdates: true) }
    let layered = UIGraphicsImageRenderer(size: rows.view.bounds.size).image { c in rows.view.layer.render(in: c.cgContext) }
    try? layered.pngData()?.write(to: URL(fileURLWithPath: "/tmp/rows.png"))
    _ = shot
    exit(0)
    for (label, view) in [("SwiftUI Image(name)", AnyView(Image(name, bundle: bundle).foregroundColor(.black))),
                          ("SwiftUI template", AnyView(Image(name, bundle: bundle).renderingMode(.template).foregroundColor(.black))),
                          ("SwiftUI Image(uiImage)", AnyView(Image(uiImage: ui ?? UIImage()).foregroundColor(.black))),
                          ("SwiftUI system", AnyView(Image(systemName: "star.fill").foregroundColor(.black)))] {
        let hc = UIHostingController(rootView: view.frame(width: 100, height: 100))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.rootViewController = hc
        window.isHidden = false
        hc.view.frame = window.bounds
        hc.view.layoutIfNeeded()
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let renderer = UIGraphicsImageRenderer(size: hc.view.bounds.size)
        let image = renderer.image { ctx in UIColor.white.setFill(); ctx.fill(hc.view.bounds); hc.view.layer.render(in: ctx.cgContext) }
        var dark = 0
        if let cg = image.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) {
            for i in stride(from: 0, to: CFDataGetLength(data) - 3, by: 4) where p[i] < 128 { dark += 1 }
        }
        func layers(_ l: CALayer) -> [String] { ["\(type(of: l)) \(l.frame.size) \(l.contents != nil ? "contents" : "")"] + (l.sublayers ?? []).flatMap(layers) }
        print(label, "intrinsic:", hc.sizeThatFits(in: CGSize(width: 100, height: 100)), "dark pixels:", dark, layers(hc.view.layer).dropFirst())
    }
    exit(0)
}
let dimensions = args.dropFirst().filter { !$0.hasPrefix("--") }.compactMap { Double($0) }
let width = CGFloat(dimensions.first ?? 375)
let height = CGFloat(dimensions.dropFirst().first ?? 400)

// Exercise both UIKit bridges in one graph, including in-place state propagation.
private struct LabelBridge: UIViewRepresentable {
    var value: String
    func makeUIView(context: Context) -> UILabel { UILabel() }
    func updateUIView(_ view: UILabel, context: Context) { view.text = "label-" + value }
}

private struct ControllerBridge: UIViewControllerRepresentable {
    var value: String
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view = UILabel()
        return controller
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {
        (controller.view as? UILabel)?.text = "controller-" + value
    }
}

private struct Bridges: View {
    var value: String
    var body: some View {
        VStack {
            LabelBridge(value: value).frame(width: 220, height: 40)
            ControllerBridge(value: value).frame(width: 220, height: 40)
        }
    }
}

private func verifyBridges() {
    let start = ProcessInfo.processInfo.systemUptime
    let host = UIHostingController(rootView: Bridges(value: "first"))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 400))
    window.rootViewController = host
    window.isHidden = false
    func labels(_ view: UIView) -> [UILabel] {
        if let label = view as? UILabel { return [label] }
        return view.subviews.flatMap(labels)
    }
    func check(_ value: String) -> Set<ObjectIdentifier> {
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        repeat {
            window.layoutIfNeeded()
            CATransaction.flush()
            let attached = labels(host.view).filter {
                $0.window === window && !$0.isHidden && !$0.bounds.isEmpty &&
                window.bounds.intersects($0.convert($0.bounds, to: window))
            }
            if attached.compactMap({ $0.text }).sorted() == ["controller-" + value, "label-" + value] {
                print("bridges", value, "elapsed ms", (ProcessInfo.processInfo.systemUptime - start) * 1000)
                return Set(attached.map(ObjectIdentifier.init))
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        } while ProcessInfo.processInfo.systemUptime < deadline
        print("bridge failure", value, labels(host.view).map { ($0.text ?? "", $0.frame) })
        exit(1)
    }
    let first = check("first")
    host.rootView = Bridges(value: "second")
    guard check("second") == first else { print("bridges replaced"); exit(1) }
    print("verified both UIKit bridges")
}

if args.contains("--bridges") {
    verifyBridges()
    exit(0)
}

struct Plain: View {
    var body: some View {
        let _ = print("Plain.body evaluated")
        Text("plain")
    }
}
let plain = UIHostingController(rootView: Plain())
print("plain sizeThatFits:", plain.sizeThatFits(in: CGSize(width: 300, height: 300)))
print("Text direct sizeThatFits:", UIHostingController(rootView: Text("x")).sizeThatFits(in: CGSize(width: 300, height: 300)))
let fixed = UIHostingController(rootView: Color.red.frame(width: 50, height: 20)).sizeThatFits(in: CGSize(width: 300, height: 300))
print("Color sizeThatFits:", fixed)
let hc = UIHostingController(rootView: Sample())
print("sizeThatFits:", hc.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)))
// Archiving invokes debug descriptions, which can read expired graph attributes.
func archiveGraph(_ filename: String) {
    guard args.contains("--archive") else { return }
    typealias ArchiveJSON = @convention(c) (UnsafePointer<CChar>) -> Void
    if let ag = dlopen("/usr/lib/encore27/AttributeGraph.framework/AttributeGraph", RTLD_NOLOAD | RTLD_LAZY),
       let sym = dlsym(ag, "AGGraphArchiveJSON") {
        filename.withCString { unsafeBitCast(sym, to: ArchiveJSON.self)($0) }
    }
}
archiveGraph("harness-graph.json")
let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
window.rootViewController = hc
window.isHidden = false
let view = hc.view!
view.frame = window.bounds
view.setNeedsLayout()
view.layoutIfNeeded()
CATransaction.flush()
RunLoop.main.run(until: Date().addingTimeInterval(1))
view.layoutIfNeeded()
print("attached:", view.window === window, "sizeThatFits:", hc.sizeThatFits(in: view.bounds.size))
archiveGraph("harness-attached.json")
print("view:", type(of: view), view.frame, "intrinsic:", view.intrinsicContentSize)

func dump(_ layer: CALayer, _ depth: Int) {
    guard depth < 12 else { return }
    let contents = layer.contents.map { "contents=\(type(of: $0))" } ?? ""
    print(String(repeating: "  ", count: depth) + "\(type(of: layer)) \(layer.frame) hidden=\(layer.isHidden) \(contents)")
    layer.sublayers?.forEach { dump($0, depth + 1) }
}
func dumpViews(_ v: UIView, _ depth: Int) {
    guard depth < 12 else { return }
    print(String(repeating: "  ", count: depth) + "\(type(of: v)) \(v.frame)")
    v.subviews.forEach { dumpViews($0, depth + 1) }
}
print("--- views"); dumpViews(view, 0)
print("--- layers"); dump(view.layer, 0)

let renderer = UIGraphicsImageRenderer(size: view.bounds.size)
let image = renderer.image { ctx in
    UIColor.white.setFill(); ctx.fill(view.bounds)
    view.layer.render(in: ctx.cgContext)
}
let drawn = renderer.image { _ in
    UIColor.white.setFill(); UIRectFill(view.bounds)
    _ = view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
}
func inked(_ img: UIImage) -> Int {
    guard let cg = img.cgImage,
          let ctx = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
          let data = ctx.data else { return -1 }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    var n = 0
    for row in 0..<cg.height {
        let p = data.advanced(by: row * ctx.bytesPerRow).assumingMemoryBound(to: UInt8.self)
        for i in stride(from: 0, to: cg.width * 4, by: 4) where p[i] < 240 || p[i + 1] < 240 || p[i + 2] < 240 { n += 1 }
    }
    return n
}
print("non-white pixels: layer.render=\(inked(image)) drawHierarchy=\(inked(drawn))")
try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/harness-render.png"))
try? drawn.pngData()?.write(to: URL(fileURLWithPath: "/tmp/harness-draw.png"))
if args.contains("--verify") {
    // Check each glyph layer independently. A large solid rectangle alone
    // can give an apparently healthy total even when all the text is blank.
    let textLayers = (view.layer.sublayers ?? []).filter { String(describing: type(of: $0)) == "CGDrawingLayer" }
    let visible = textLayers.filter { layer in
        guard view.bounds.contains(layer.frame), let cg = image.cgImage else { return false }
        let rect = layer.frame.applying(CGAffineTransform(scaleX: image.scale, y: image.scale))
        guard let crop = cg.cropping(to: rect) else { return false }
        return inked(UIImage(cgImage: crop)) > 0
    }
    print("visible text layers:", visible.count, "of", textLayers.count)
    guard fixed == CGSize(width: 50, height: 20), view.window === window,
          visible.count == 5, visible.count == textLayers.count else { exit(1) }
}
print("done")
