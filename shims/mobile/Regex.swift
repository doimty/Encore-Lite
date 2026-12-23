import _StringProcessing

extension _RegexFactory {
    // Keep the complete matching tree and select the whole match as the
    // typed output. Concatenation with an empty literal consumes no text.
    @_silgen_name("$s17_StringProcessing13_RegexFactoryV27ignoreCapturesInTypedOutputyAA0C0VySsGxAA0C9ComponentRzlF")
    public func encoreWholeMatch<C: RegexComponent>(_ child: C) -> Regex<Substring> {
        accumulate(child, Regex<Substring>(verbatim: ""))
    }
}
