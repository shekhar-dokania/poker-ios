import Combine
import Foundation

public protocol DataRepository: Sendable {
    var data: AnyPublisher<[String], Never> { get }
}

public final class DefaultDataRepository: DataRepository {
    public init() {}

    public var data: AnyPublisher<[String], Never> {
        Just(["iOS"]).eraseToAnyPublisher()
    }
}
