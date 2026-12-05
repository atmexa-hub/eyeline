import Foundation

@main
enum LinuxCoreCheck {
    static func main() {
        let failures = CoreChecks.failures()
        if failures.isEmpty {
            fputs("Eyeline core checks passed.\n", stdout)
            return
        }
        for failure in failures {
            fputs("FAIL \(failure)\n", stderr)
        }
        exit(EXIT_FAILURE)
    }
}
