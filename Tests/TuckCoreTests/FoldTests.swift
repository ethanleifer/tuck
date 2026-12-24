import CoreGraphics
import Testing
@testable import TuckCore

@Test(arguments: [1280, 1470, 1512, 1728, 2056, 2560, 3840] as [CGFloat])
func lengthLandsInsideTheCleanBand(width: CGFloat) {
    let occupied = Fold.spacerLength(screenWidths: [width])
    #expect(occupied > width * 3 / 8)
    #expect(occupied < width / 2)
}

@Test func narrowestDisplayDecides() {
    #expect(Fold.spacerLength(screenWidths: [2560, 1512]) == Fold.spacerLength(screenWidths: [1512]))
    #expect(Fold.spacerLength(screenWidths: []) == 0)
}

@Test func retriesShrinkAndStop() {
    var length: CGFloat? = 900
    var tries = 0
    while let current = length {
        let next = Fold.retryLength(after: current)
        if let next { #expect(next < current) }
        length = next
        tries += 1
    }
    #expect(tries < 10)
}

@Test func arrangement() {
    let chevron = CGRect(x: 1594, y: 0, width: 28, height: 39)
    func spacer(at x: CGFloat) -> CGRect { CGRect(x: x, y: 0, width: 0, height: 39) }
    #expect(Arrangement(spacer: spacer(at: 1594), chevron: chevron) == .ready)
    #expect(Arrangement(spacer: spacer(at: 1564), chevron: chevron) == .separated)
    #expect(Arrangement(spacer: spacer(at: 1622), chevron: chevron) == .swapped)
}

@Test func clickStripStopsAtTheNotch() {
    let screen = CGRect(x: 0, y: 0, width: 2056, height: 1329)
    let near = ClickTarget.strip(chevron: CGRect(x: 1200, y: 1290, width: 40, height: 39), screen: screen, notchRightEdge: 1138)
    #expect(near.minX == 1138)
    #expect(near.maxX == 1200)
    let far = ClickTarget.strip(chevron: CGRect(x: 1630, y: 1290, width: 40, height: 39), screen: screen, notchRightEdge: 1138)
    #expect(far.width == ClickTarget.reach)
}

@Test(arguments: [(330.5, 420.0...455.0), (900.5, 30.0...41.0), (10_000.5, 510.0...530.0), (330.5, 330.0...350.0)])
func slotSearchConverges(guess: Double, slot: ClosedRange<Double>) {
    var search = SlotSearch(guess: guess)
    var tries = 0
    while let position = search.next {
        tries += 1
        search.record(slot.contains(position) ? .ready : position < slot.lowerBound ? .swapped : .separated)
    }
    #expect(search.found.map(slot.contains) == true)
    #expect(tries <= 9)
}

@Test func slotSearchGivesUp() {
    var search = SlotSearch(guess: 300)
    var tries = 0
    while search.next != nil, tries < 100 { tries += 1; search.record(.separated) }
    #expect(search.found == nil)
    #expect(tries <= 14)
}
