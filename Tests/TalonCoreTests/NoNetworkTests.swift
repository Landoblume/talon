import XCTest

/// Talon is trusted with Accessibility, so it must never be able to talk to another machine.
/// This test reads the app's own source and fails if any networking API appears in it.
/// It backs the promise in the README's "What Talon can and cannot do".
final class NoNetworkTests: XCTestCase {
    private let forbidden = [
        "URLSession", "URLRequest", "NSURLConnection", "import Network", "NWConnection", "NWListener",
        "CFSocket", "CFStream", "socket(", "WKWebView", "import WebKit", "MultipeerConnectivity",
        "NSXPCConnection", "curl ", "/usr/bin/nc", "/usr/bin/ssh", "/usr/bin/scp",
    ]

    func testAppSourceHasNoNetworkingCode() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }
            .filter { ["swift", "c", "h", "m"].contains($0.pathExtension) } ?? []
        XCTAssertGreaterThan(files.count, 5, "The source folder was not found, so nothing was checked.")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in forbidden where text.contains(word) {
                XCTFail("\(file.lastPathComponent) contains \"\(word)\". Talon must not have networking code.")
            }
        }
    }
}
