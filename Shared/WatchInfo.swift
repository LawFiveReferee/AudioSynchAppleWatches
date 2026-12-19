import Foundation
#if os(watchOS)
import WatchKit
#endif

/// What a watch tells the iPhone about itself. The iPhone cannot read any of this from the system (it never
/// learns a watch's name or the app version on it), so each watch reports it when its app runs, and the
/// iPhone remembers every watch that has reported, including ones that are no longer paired.
struct WatchInfo: Codable, Identifiable, Equatable {
  var id: String          // stable per watch and install
  var name: String        // the name the watch reports; may be generic ("Apple Watch")
  var model: String       // e.g. "49 mm Ultra", "40 mm"
  var version: String
  var build: String

  var versionText: String { "\(version) (build \(build))" }
  private var hasCustomName: Bool {
    let n = name.trimmingCharacters(in: .whitespaces).lowercased()
    return !n.isEmpty && n != "apple watch"
  }
  /// What to call this watch in a list.
  var title: String { hasCustomName ? name : (model.isEmpty ? "Apple Watch" : "Apple Watch \(model)") }
  /// The model line shown under the title when the title is a custom name.
  var subtitle: String { hasCustomName ? model : "" }

  static let contextKey = "watchInfo"
  var context: [String: Any] { (try? JSONEncoder().encode(self)).map { [Self.contextKey: $0] } ?? [:] }
  static func from(context: [String: Any]) -> WatchInfo? {
    guard let d = context[contextKey] as? Data else { return nil }
    return try? JSONDecoder().decode(WatchInfo.self, from: d)
  }

  #if os(watchOS)
  /// This watch, described from the watch itself.
  static func current() -> WatchInfo {
    let dev = WKInterfaceDevice.current()
    let key = "watchInfoID"
    let id = dev.identifierForVendor?.uuidString
      ?? UserDefaults.standard.string(forKey: key)
      ?? { let new = UUID().uuidString; UserDefaults.standard.set(new, forKey: key); return new }()
    let info = Bundle.main.infoDictionary
    return WatchInfo(id: id, name: dev.name, model: sizeDescription(dev.screenBounds.width),
                     version: info?["CFBundleShortVersionString"] as? String ?? "?",
                     build: info?["CFBundleVersion"] as? String ?? "?")
  }

  /// Case size from the screen width in points. 49 mm is the Ultra, the only watch that size.
  private static func sizeDescription(_ width: CGFloat) -> String {
    switch Int(width.rounded()) {
    case 136, 156: return "38 mm"
    case 162: return "40 mm"
    case 176: return "41 mm"
    case 187: return "42 mm"
    case 184: return "44 mm"
    case 198: return "45 mm"
    case 208: return "46 mm"
    case 205: return "49 mm Ultra"
    default: return ""
    }
  }
  #endif
}
