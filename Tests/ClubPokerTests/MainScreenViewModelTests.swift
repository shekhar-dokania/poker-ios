import Combine
import XCTest
@testable import ClubPokerCore

private final class FakeMyModelRepository: DataRepository, @unchecked Sendable {
    private let subject = PassthroughSubject<[String], Never>()

    var data: AnyPublisher<[String], Never> {
        subject.eraseToAnyPublisher()
    }

    func emit(_ items: [String]) {
        subject.send(items)
    }
}

final class MainScreenViewModelTests: XCTestCase {

    @MainActor
    func testUiStateInitiallyLoading() {
        let viewModel = MainScreenViewModel(dataRepository: FakeMyModelRepository())
        XCTAssertEqual(.loading, viewModel.uiState)
    }

    @MainActor
    func testUiStateOnItemSavedIsDisplayed() {
        let repo = FakeMyModelRepository()
        let viewModel = MainScreenViewModel(dataRepository: repo)
        XCTAssertEqual(.loading, viewModel.uiState)

        let exp = expectation(description: "uiState updates to success")
        let cancellable = viewModel.$uiState.dropFirst().sink { state in
            if state == .success(["Sample"]) {
                exp.fulfill()
            }
        }
        repo.emit(["Sample"])
        wait(for: [exp], timeout: 1.0)
        cancellable.cancel()
        XCTAssertEqual(.success(["Sample"]), viewModel.uiState)
    }
}
