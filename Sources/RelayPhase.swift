import Foundation

enum RelayPhase: Equatable {
    case off, starting, running, stopping, error

    static func resolve(_ state: String?, requested: Bool?) -> Self {
        if let requested { return requested ? .starting : .stopping }
        switch state {
        case "running": return .running
        case "starting": return .starting
        case "stopping": return .stopping
        case "error": return .error
        default: return .off
        }
    }
    var label: String {
        switch self {
        case .off: return "Aktarıcı kapalı"
        case .starting: return "Başlatılıyor…"
        case .running: return "Aktarıcı açık"
        case .stopping: return "Durduruluyor…"
        case .error: return "Kontrol gerekiyor"
        }
    }
    var transitioning: Bool { self == .starting || self == .stopping }
}
