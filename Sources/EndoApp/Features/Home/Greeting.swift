// The Home greeting by time of day (issue #44). Pure: the time comes in, so tests pass a fixed clock.
import Foundation

enum Greeting: Equatable, CaseIterable {
    case morning, afternoon, evening, night

    /// 05:00–11:59 morning, 12:00–17:59 afternoon, 18:00–22:59 evening, otherwise a neutral hello
    /// (nobody is wished a good morning at 2 a.m.).
    static func at(_ date: Date, calendar: Calendar = .current) -> Greeting {
        switch calendar.component(.hour, from: date) {
        case 5..<12:  return .morning
        case 12..<18: return .afternoon
        case 18..<23: return .evening
        default:      return .night
        }
    }

    var text: String {
        switch self {
        case .morning:   return String(localized: "Good morning")
        case .afternoon: return String(localized: "Good afternoon")
        case .evening:   return String(localized: "Good evening")
        case .night:     return String(localized: "Hello")
        }
    }
}
