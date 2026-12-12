import Combine
import Foundation

public enum MainScreenUiState: Equatable, Sendable {
    case loading
    case error(String)
    case success([String])
}

@MainActor
public final class MainScreenViewModel: ObservableObject {
    @Published public private(set) var uiState: MainScreenUiState = .loading

    private var cancellable: AnyCancellable?

    public init(dataRepository: DataRepository) {
        cancellable = dataRepository.data
            .map { MainScreenUiState.success($0) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] next in
                self?.uiState = next
            }
    }
}
