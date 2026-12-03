import Flutter
import XCTest

@testable import gnowt_store

class RunnerTests: XCTestCase {
  private let plugin = GnowtStorePlugin()

  private func callPlugin(_ method: String, arguments: Any? = nil) -> Any? {
    let replyExpectation = expectation(description: "\(method) replies")
    var reply: Any?
    plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
      reply = $0
      replyExpectation.fulfill()
    }
    waitForExpectations(timeout: 5)
    return reply
  }

  override func setUp() {
    super.setUp()
    XCTAssertNil(callPlugin("wipeSeed"))
  }

  func testHasNoStoredSeedAfterWipe() {
    XCTAssertEqual(callPlugin("hasStoredSeed") as? Bool, false)
  }

  func testReadSeedReportsSeedNotFoundWhenNoneIsStored() {
    let reply = callPlugin("readSeed", arguments: ["promptReason": "Approve send"])

    XCTAssertEqual((reply as? FlutterError)?.code, "seedNotFound")
  }

  func testReadSeedRejectsMissingPromptReason() {
    let reply = callPlugin("readSeed", arguments: [:])

    XCTAssertEqual((reply as? FlutterError)?.code, "invalidArgument")
  }
}
