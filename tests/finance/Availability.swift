import FinanceKit

@inline(never)
func available(_ type: FinanceStore.DataType) -> Bool {
    FinanceStore.isDataAvailable(type)
}

@main struct Availability {
    static func main() {
        precondition(!available(.financialData))
        print("FinanceStore reports financial data unavailable on iOS 16")
    }
}
