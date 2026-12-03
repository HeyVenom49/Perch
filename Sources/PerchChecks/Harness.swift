import Foundation

/// Minimal check runner: XCTest and Swift Testing are unavailable without Xcode.
@MainActor enum Harness {
    static var expectations = 0
    static var failures: [String] = []
    static var currentSuite = ""
}

@MainActor func suite(_ name: String, _ body: () throws -> Void) {
    Harness.currentSuite = name
    do { try body() } catch {
        Harness.failures.append("FAIL \(name) threw: \(error)")
    }
}

@MainActor func expect(_ cond: @autoclosure () -> Bool, _ msg: String = "",
                       file: StaticString = #filePath, line: UInt = #line) {
    Harness.expectations += 1
    if !cond() {
        let f = URL(fileURLWithPath: "\(file)").lastPathComponent
        Harness.failures.append("FAIL \(Harness.currentSuite) \(f):\(line) \(msg)")
    }
}

@MainActor func expectEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "",
                                          file: StaticString = #filePath, line: UInt = #line) {
    expect(a == b, "\(msg) expected \(b), got \(a)", file: file, line: line)
}

/// Fresh temp directory per check.
func tempFileURL(_ name: String = "perch.json") -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("perch-checks-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent(name)
}
