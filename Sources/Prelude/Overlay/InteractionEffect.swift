import Foundation

enum InteractionEffect: String, CaseIterable, Identifiable {
    case island, subtitles
    static let preferenceKey = "interactionEffect"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .island: "灵动岛"
        case .subtitles: "悬浮面板"
        }
    }
    var description: String {
        switch self {
        case .island: "从屏幕顶部展开"
        case .subtitles: "在屏幕右下角显示"
        }
    }
}
