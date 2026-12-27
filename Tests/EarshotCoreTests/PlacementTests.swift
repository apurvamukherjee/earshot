import CoreGraphics
@testable import EarshotCore
import Testing

private let desktop = CGRect(x: 0, y: 0, width: 1600, height: 1000)
private let player: Int32 = 1
private let editor: Int32 = 2

private func place(_ windows: [WindowFrame], on desktop: CGRect = desktop) -> Placement {
    Placement(of: player, in: windows, desktop: desktop)
}

@Suite struct PlacementTests {
    @Test func sideFollowsTheWindow() {
        let left = place([WindowFrame(pid: player, frame: CGRect(x: 0, y: 0, width: 400, height: 300))])
        let right = place([WindowFrame(pid: player, frame: CGRect(x: 1200, y: 0, width: 400, height: 300))])
        #expect(left.pan == -0.75)
        #expect(right.pan == 0.75)
        #expect(left.depth == 0 && right.depth == 0)
    }

    @Test func fullWidthWindowStaysCentred() {
        #expect(place([WindowFrame(pid: player, frame: desktop)]) == Placement(pan: 0, depth: 0))
    }

    @Test func secondDisplayOnTheLeftHasNegativeCoordinates() {
        let both = CGRect(x: -1600, y: 0, width: 3200, height: 1000)
        let window = WindowFrame(pid: player, frame: CGRect(x: -1600, y: 0, width: 1600, height: 1000))
        #expect(place([window], on: both).pan == -0.5)
    }

    @Test func windowDraggedOffTheEdgeStopsAtTheEdge() {
        #expect(place([WindowFrame(pid: player, frame: CGRect(x: -900, y: 0, width: 1000, height: 300))]).pan == -1)
    }

    @Test func coveredWindowGoesToTheNextRoom() {
        let window = CGRect(x: 100, y: 100, width: 600, height: 400)
        let behind = place([WindowFrame(pid: editor, frame: desktop), WindowFrame(pid: player, frame: window)])
        let front = place([WindowFrame(pid: player, frame: window), WindowFrame(pid: editor, frame: desktop)])
        #expect(behind.depth == 1)
        #expect(front.depth == 0)
        #expect(behind.pan == front.pan)
    }

    @Test func smallOverlapIsStillInFront() {
        let window = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let sliver = CGRect(x: 900, y: 0, width: 600, height: 500)
        #expect(place([WindowFrame(pid: editor, frame: sliver), WindowFrame(pid: player, frame: window)]).depth == 0)
    }

    @Test func overlappingBlockersAreNotCountedTwice() {
        let window = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let half = CGRect(x: 0, y: 0, width: 500, height: 500)
        #expect(Placement.covered(window, by: [half, half], desktop: desktop) == 0.5)
    }

    @Test func noWindowIsOutOfSight() {
        #expect(place([WindowFrame(pid: editor, frame: desktop)]) == .outOfSight)
        #expect(place([]) == .outOfSight)
    }

    @Test func frontWindowOfAnAppWins() {
        let placement = place([
            WindowFrame(pid: player, frame: CGRect(x: 1200, y: 0, width: 400, height: 300)),
            WindowFrame(pid: player, frame: CGRect(x: 0, y: 0, width: 400, height: 300)),
        ])
        #expect(placement.pan == 0.75)
    }

    @Test func phrases() {
        #expect(Placement(pan: 0, depth: 0).phrase == "Centre")
        #expect(Placement(pan: -0.75, depth: 1).phrase == "Left, next room")
        #expect(Placement(pan: 0.3, depth: 0.5).phrase == "Slightly right, partly covered")
        #expect(Placement.outOfSight.phrase == "Next room")
    }
}
