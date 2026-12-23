// FinanceKit has no backing store on iOS 16. A feature availability
// check must fail before an app asks for access to financial data.
public final class FinanceStore {
    private init() {}

    public enum DataType {
        case financialData
    }

    public static func isDataAvailable(_ type: DataType) -> Bool { false }
}
