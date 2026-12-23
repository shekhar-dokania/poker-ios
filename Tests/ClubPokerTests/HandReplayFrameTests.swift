import XCTest
@testable import ClubPokerCore

final class HandReplayFrameTests: XCTestCase {

    private func sampleReplay(events: [ReplayTimelineEvent], boardB: [Int]?) -> HandReplayView {
        HandReplayView(
            handId: 1,
            tableId: 1,
            variant: "Nlh",
            smallBlind: 10,
            bigBlind: 20,
            dealerSeat: 0,
            totalPot: 2000,
            boardA: [0, 1, 2, 3, 4],
            boardB: boardB,
            rabbitHuntCards: [],
            participants: [
                ReplayParticipant(
                    seat: 0,
                    userId: 1,
                    displayName: "Alice",
                    startingStack: 1000,
                    endingStack: 1000,
                    netDelta: 0,
                    holeCards: [10, 11],
                    revealedMask: 3
                ),
                ReplayParticipant(
                    seat: 1,
                    userId: 2,
                    displayName: "Bob",
                    startingStack: 1000,
                    endingStack: 1000,
                    netDelta: 0,
                    holeCards: [20, 21],
                    revealedMask: 3
                ),
            ],
            timeline: events,
            anonymized: false,
            textSummary: ""
        )
    }

    func testRunItTwiceFromTurnAlignsBoardBTurnAndRiverUnderBoardA() {
        let events = [
            ReplayTimelineEvent(street: "Flop", kind: "board_dealt", boardIndex: 0, cards: [0, 1, 2]),
            ReplayTimelineEvent(street: "Turn", kind: "board_dealt", boardIndex: 0, cards: [3]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 0, cards: [4]),
            ReplayTimelineEvent(street: "Turn", kind: "board_dealt", boardIndex: 1, cards: [15]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 1, cards: [16]),
        ]
        let replay = sampleReplay(events: events, boardB: [0, 1, 2, 15, 16])

        let frameBeforeRun2 = computeReplayFrame(replay, stepCount: 3)
        XCTAssertFalse(frameBeforeRun2.hasBoardB)
        XCTAssertEqual([0, 1, 2, 3, 4].map { PokerCard($0) }, frameBeforeRun2.boardA)

        let frameFinal = computeReplayFrame(replay, stepCount: 5)
        XCTAssertTrue(frameFinal.hasBoardB)
        XCTAssertNil(frameFinal.boardB[0])
        XCTAssertNil(frameFinal.boardB[1])
        XCTAssertNil(frameFinal.boardB[2])
        XCTAssertEqual(PokerCard(15), frameFinal.boardB[3])
        XCTAssertEqual(PokerCard(16), frameFinal.boardB[4])
    }

    func testRunItTwiceFromRiverAlignsBoardBRiverAtSlot4() {
        let events = [
            ReplayTimelineEvent(street: "Flop", kind: "board_dealt", boardIndex: 0, cards: [0, 1, 2]),
            ReplayTimelineEvent(street: "Turn", kind: "board_dealt", boardIndex: 0, cards: [3]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 0, cards: [4]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 1, cards: [29]),
        ]
        let replay = sampleReplay(events: events, boardB: [0, 1, 2, 3, 29])

        let frame = computeReplayFrame(replay, stepCount: 4)
        XCTAssertTrue(frame.hasBoardB)
        XCTAssertNil(frame.boardB[0])
        XCTAssertNil(frame.boardB[1])
        XCTAssertNil(frame.boardB[2])
        XCTAssertNil(frame.boardB[3])
        XCTAssertEqual(PokerCard(29), frame.boardB[4])
    }

    func testRunItTwiceFromPreflopPopulatesAll5SlotsOnBothBoards() {
        let events = [
            ReplayTimelineEvent(street: "Flop", kind: "board_dealt", boardIndex: 0, cards: [0, 1, 2]),
            ReplayTimelineEvent(street: "Turn", kind: "board_dealt", boardIndex: 0, cards: [3]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 0, cards: [4]),
            ReplayTimelineEvent(street: "Flop", kind: "board_dealt", boardIndex: 1, cards: [10, 11, 12]),
            ReplayTimelineEvent(street: "Turn", kind: "board_dealt", boardIndex: 1, cards: [13]),
            ReplayTimelineEvent(street: "River", kind: "board_dealt", boardIndex: 1, cards: [14]),
        ]
        let replay = sampleReplay(events: events, boardB: [10, 11, 12, 13, 14])

        let frame = computeReplayFrame(replay, stepCount: 6)
        XCTAssertEqual([0, 1, 2, 3, 4].map { PokerCard($0) }, frame.boardA)
        XCTAssertEqual([10, 11, 12, 13, 14].map { PokerCard($0) }, frame.boardB)
    }

    func testComputeReplayBlindSeatsExtractsSbBbAndOptionalStraddle() {
        let withStraddle = sampleReplay(
            events: [
                ReplayTimelineEvent(street: "Preflop", kind: "post_sb", seat: 1, amount: 10),
                ReplayTimelineEvent(street: "Preflop", kind: "post_bb", seat: 2, amount: 20),
                ReplayTimelineEvent(street: "Preflop", kind: "straddle", seat: 3, amount: 40),
            ],
            boardB: nil
        )
        let blindsWithStr = computeReplayBlindSeats(withStraddle)
        XCTAssertEqual(1, blindsWithStr.sbSeat)
        XCTAssertEqual(2, blindsWithStr.bbSeat)
        XCTAssertEqual(3, blindsWithStr.straddleSeat)

        let noStraddle = sampleReplay(
            events: [
                ReplayTimelineEvent(street: "Preflop", kind: "post_sb", seat: 0, amount: 10),
                ReplayTimelineEvent(street: "Preflop", kind: "post_bb", seat: 1, amount: 20),
            ],
            boardB: nil
        )
        let blindsNoStr = computeReplayBlindSeats(noStraddle)
        XCTAssertEqual(0, blindsNoStr.sbSeat)
        XCTAssertEqual(1, blindsNoStr.bbSeat)
        XCTAssertNil(blindsNoStr.straddleSeat)
    }
}
