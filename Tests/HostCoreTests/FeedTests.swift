import Foundation
import XCTest

@testable import HostCore

final class FeedTests: XCTestCase {
    let state = HostState(
        unixTime: 1_766_189_000, utcOffset: 3600, volume: 42, muted: false, app: "Safari", input: "BRITISH",
        mic: true, camera: false, battery: 87, charging: true)

    func testEveryLineAsTheDongleReadsIt() {
        XCTAssertEqual(FeedLines.all(state), [
            "T 1766189000 3600",
            "V 42 0",
            "A Safari",
            "I BRITISH",
            "M 1 0",
            "B 87 1",
        ])
    }

    func testUnknownsAreDashesAndBlanks() {
        let bare = HostState(unixTime: 5, utcOffset: -18000)
        XCTAssertEqual(FeedLines.all(bare), ["T 5 -18000", "V - 0", "A ", "I ", "M 0 0", "B - 0"])
    }

    func testOutOfRangeNumbersAreClamped() {
        var odd = state
        odd.volume = 140
        odd.battery = -3
        XCTAssertEqual(FeedLines.all(odd)[1], "V 100 0")
        XCTAssertEqual(FeedLines.all(odd)[5], "B 0 1")
    }

    func testSendsTheTimeAndOnlyWhatChanged() {
        var next = state
        next.unixTime += 1
        next.muted = true
        XCTAssertEqual(FeedLines.changes(from: state, to: next, everything: false), ["T 1766189001 3600", "V 42 1"])
        next.muted = false
        XCTAssertEqual(FeedLines.changes(from: state, to: next, everything: false), ["T 1766189001 3600"])
    }

    func testSendsEverythingAtFirstAndWhenAsked() {
        XCTAssertEqual(FeedLines.changes(from: nil, to: state, everything: false).count, 6)
        XCTAssertEqual(FeedLines.changes(from: state, to: state, everything: true).count, 6)
    }

    func testTextIsWhatTheDongleCanDraw() {
        XCTAssertEqual(HostText.screen("Café Society", length: 15), "Cafe Society")
        XCTAssertEqual(HostText.screen("Line\nbreak", length: 15), "Line?break")
        XCTAssertEqual(HostText.screen("日本", length: 15), "??")
        XCTAssertEqual(HostText.screen("A very long application name", length: 15), "A very long app")
        XCTAssertEqual(HostText.screen("  padded  ", length: 15), "padded")
    }

    func testShortInputSourceNames() {
        XCTAssertEqual(HostText.inputSource(id: "com.apple.keylayout.British"), "BRITISH")
        XCTAssertEqual(HostText.inputSource(id: "com.apple.keylayout.US"), "US")
        XCTAssertEqual(HostText.inputSource(id: "com.apple.keylayout.Dvorak-Left"), "DVORAK")
        XCTAssertEqual(HostText.inputSource(id: "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese"), "JAPANES")
    }

    func testOnlyADonglesGreetingCounts() {
        XCTAssertEqual(DongleLink.dongle(inGreeting: "keyboard-writer shared_dongle"), "shared_dongle")
        XCTAssertEqual(DongleLink.dongle(inGreeting: "keyboard-writer  urchin_dongle "), "urchin_dongle")
        XCTAssertNil(DongleLink.dongle(inGreeting: "keyboard-writer urchin_left"))
        XCTAssertNil(DongleLink.dongle(inGreeting: "keyboard-writer"))
        XCTAssertNil(DongleLink.dongle(inGreeting: "something else_dongle"))
        XCTAssertNil(DongleLink.dongle(inGreeting: ""))
    }

    func testTheFileSinkAppendsLines() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("feed-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let sink = FileSink(file)
        XCTAssertNil(sink.connected)
        sink.send(["lost"])
        sink.connect()
        XCTAssertEqual(sink.connected, "pretend_dongle")
        sink.send(["T 1 0"])
        sink.send(["V 5 0", "A X"])
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "T 1 0\nV 5 0\nA X\n")
    }
}
