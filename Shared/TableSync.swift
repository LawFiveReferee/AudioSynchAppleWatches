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
  var reachable = false                 // iPhone: the watch app is running and can talk now
  var lastPushed: Date?
  var lastReceived: Date?
  var lastError: String?
  @ObservationIgnored private var pending: [DataTable]?
  #if os(iOS)
  /// Every watch that has reported in, newest information per watch, remembered across launches.
  var watches: [WatchInfo] = []
  /// The watch that is paired now (nil when none is, or it has not reported yet).
  var activeWatchID: String?
  #endif

  func start() {
    guard WCSession.isSupported() else { lastError = "WatchConnectivity is not available"; return }
    #if os(iOS)
    if watches.isEmpty, let d = UserDefaults.standard.data(forKey: "knownWatches"),
       let w = try? JSONDecoder().decode([WatchInfo].self, from: d) { watches = w }
    #endif
    let s = WCSession.default
    s.delegate = self
    s.activate()
  }

  #if os(watchOS)
  /// Watch side: tells the iPhone which watch this is and which version of the app is on it.
  private func sendInfo() {
    guard WCSession.default.activationState == .activated else { return }
    try? WCSession.default.updateApplicationContext(WatchInfo.current().context)
  }
  #endif

  #if os(iOS)
  /// iPhone side: remembers a watch's report. `fromPairedWatch` marks it as the active one.
  private func ingest(_ context: [String: Any]) {
    guard let info = WatchInfo.from(context: context) else { return }
    DispatchQueue.main.async {
      if let i = self.watches.firstIndex(where: { $0.id == info.id }) { self.watches[i] = info } else { self.watches.append(info) }
      self.activeWatchID = WCSession.default.isPaired ? info.id : nil
      if let d = try? JSONEncoder().encode(self.watches) { UserDefaults.standard.set(d, forKey: "knownWatches") }
    }
  }

  func forget(_ id: String) {
    watches.removeAll { $0.id == id }
    if let d = try? JSONEncoder().encode(watches) { UserDefaults.standard.set(d, forKey: "knownWatches") }
  }
  #endif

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
      self.reachable = s.isReachable
      // The context on the session is the paired watch's own last report: that is the active watch.
      if !s.isPaired { self.activeWatchID = nil }
      else if WatchInfo.from(context: s.receivedApplicationContext) == nil { self.activeWatchID = nil }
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
    sendInfo()
    #else
    ingest(session.receivedApplicationContext)
    if let p = pending { send(p) }
    #endif
  }

  func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
    #if os(iOS)
    ingest(applicationContext)
    #endif
    receive(applicationContext)
  }

  #if os(iOS)
  func sessionDidBecomeInactive(_ session: WCSession) { refreshStatus() }
  func sessionDidDeactivate(_ session: WCSession) { session.activate() }
  func sessionReachabilityDidChange(_ session: WCSession) { refreshStatus() }
  func sessionWatchStateDidChange(_ session: WCSession) {
    refreshStatus()
    ingest(session.receivedApplicationContext)
    if let p = pending { send(p) }
  }
  #endif
}
