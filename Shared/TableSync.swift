import Foundation
import WatchConnectivity

/// Moves the user's tables from the iPhone to its paired watch with WatchConnectivity.
/// The iPhone calls `push`; the watch sets `onTables` and gets every table list the iPhone has sent.
@Observable final class TableSync: NSObject, WCSessionDelegate {
  static let shared = TableSync()

  /// Called on the main thread with the tables the iPhone last sent (watch side).
  @ObservationIgnored var onTables: (([DataTable]) -> Void)?

  var activated = false
  var paired = false
  var watchAppInstalled = false
  var lastPushed: Date?
  var lastReceived: Date?
  var lastError: String?
  @ObservationIgnored private var pending: [DataTable]?

  func start() {
    guard WCSession.isSupported() else { lastError = "WatchConnectivity is not available"; return }
    let s = WCSession.default
    s.delegate = self
    s.activate()
  }

  /// iPhone side: sends the user tables to the watch (kept until the session is active).
  func push(_ tables: [DataTable]) {
    pending = tables
    guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
    send(tables)
  }

  private func send(_ tables: [DataTable]) {
    #if os(iOS)
    guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
    #endif
    guard let data = try? JSONEncoder().encode(tables) else { return }
    do {
      try WCSession.default.updateApplicationContext(["tables": data, "stamp": Date().timeIntervalSince1970])
      DispatchQueue.main.async { self.lastPushed = Date(); self.lastError = nil }
    } catch { DispatchQueue.main.async { self.lastError = error.localizedDescription } }
  }

  private func receive(_ context: [String: Any]) {
    guard let data = context["tables"] as? Data, let tables = try? JSONDecoder().decode([DataTable].self, from: data) else { return }
    DispatchQueue.main.async { self.lastReceived = Date(); self.onTables?(tables) }
  }

  private func refreshStatus() {
    let s = WCSession.default
    DispatchQueue.main.async {
      self.activated = s.activationState == .activated
      #if os(iOS)
      self.paired = s.isPaired; self.watchAppInstalled = s.isWatchAppInstalled
      #endif
    }
  }

  // MARK: WCSessionDelegate

  func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
    refreshStatus()
    if let error { DispatchQueue.main.async { self.lastError = error.localizedDescription } }
    guard activationState == .activated else { return }
    #if os(watchOS)
    if !session.receivedApplicationContext.isEmpty { receive(session.receivedApplicationContext) }
    #else
    if let p = pending { send(p) }
    #endif
  }

  func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
    receive(applicationContext)
  }

  #if os(iOS)
  func sessionDidBecomeInactive(_ session: WCSession) { refreshStatus() }
  func sessionDidDeactivate(_ session: WCSession) { session.activate() }
  func sessionWatchStateDidChange(_ session: WCSession) {
    refreshStatus()
    if let p = pending { send(p) }
  }
  #endif
}
