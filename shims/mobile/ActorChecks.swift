import _Concurrency

extension GlobalActor {
    // Use the SDK's back-deployed Actor implementation on the actual
    // shared instance, preserving lazy evaluation of the message.
    @_silgen_name("$ss11GlobalActorPsE14assertIsolated_4file4lineySSyXK_s12StaticStringVSutFZ")
    public static func encoreAssertIsolated(_ message: @autoclosure () -> String,
                                            file: StaticString, line: UInt) {
        shared.assertIsolated(message(), file: file, line: line)
    }
}
