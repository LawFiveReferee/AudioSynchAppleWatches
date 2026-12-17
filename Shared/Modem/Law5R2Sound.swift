// Law5R2Sound.swift
// Self-contained: no UI dependencies. An R2-D2-style "rapid code, then whistle" played when a handshake
// completes. The code is a short score of tones (time in ms, frequency in Hz, level 0...100 for each
// breakpoint, joined by straight lines); the whistle is a smooth arch. Both are made of plain sine tones.

import Foundation

public enum Law5R2Sound {
  /// Each tone is a flat list of (ms, Hz, level) breakpoints.
  static let codeScore: [[Int]] = [
    [0, 575, 0, 8, 551, 3, 15, 614, 6, 22, 558, 6, 25, 560, 6, 30, 610, 7, 40, 568, 7, 47, 600, 8, 55, 567, 7, 62, 592, 8, 72, 579, 7, 120, 593, 0],
    [0, 2350, 0, 2, 2350, 20, 57, 2400, 23, 85, 2355, 20, 92, 2374, 6, 100, 2391, 0],
    [147, 6085, 0, 155, 6125, 4, 160, 6072, 0],
    [152, 4265, 0, 155, 4265, 11, 160, 3713, 19, 162, 3542, 13, 165, 3542, 0],
    [157, 3189, 0, 162, 3115, 22, 165, 3026, 24, 170, 3014, 0],
    [165, 2145, 0, 167, 2145, 8, 170, 2168, 27, 172, 2035, 38, 175, 1879, 39, 177, 1879, 0],
    [180, 1395, 0, 182, 1395, 54, 187, 1205, 64, 195, 1004, 65, 197, 946, 61, 204, 804, 21, 207, 763, 13, 214, 656, 1, 217, 656, 0],
    [259, 565, 0, 262, 565, 2, 264, 523, 16, 269, 527, 63, 272, 546, 69, 277, 593, 71, 289, 790, 67, 299, 1070, 59, 302, 1070, 0],
    [299, 1167, 0, 302, 1167, 58, 304, 1265, 59, 307, 1374, 54, 309, 1374, 0],
    [307, 1505, 0, 309, 1505, 53, 317, 1820, 58, 322, 1950, 49, 327, 2035, 25, 332, 2061, 11, 342, 2082, 0],
    [359, 2245, 0, 362, 2245, 4, 364, 2306, 19, 367, 2320, 41, 369, 2322, 55, 382, 2310, 63, 399, 2311, 65, 402, 2297, 64, 407, 2119, 47, 414, 1707, 52, 426, 1241, 9, 432, 1115, 2, 436, 1086, 0],
    [459, 552, 0, 466, 518, 4, 469, 518, 0],
    [466, 621, 0, 471, 607, 48, 474, 581, 63, 479, 538, 70, 491, 532, 71, 499, 541, 69, 504, 594, 68, 511, 599, 68, 514, 600, 60, 519, 624, 33, 524, 663, 11, 529, 715, 2, 534, 715, 0],
    [554, 1709, 0, 556, 1709, 4, 564, 1841, 55, 566, 1874, 61, 581, 2154, 65, 586, 2256, 52, 594, 2339, 63, 609, 2341, 58, 619, 2341, 13, 624, 2349, 3, 629, 2346, 0],
    [651, 2149, 0, 654, 2149, 2, 656, 2126, 13, 661, 2068, 50, 664, 2011, 55, 681, 1735, 66, 686, 1704, 63, 693, 1692, 68, 701, 1687, 64, 703, 1690, 56, 711, 1692, 16, 716, 1697, 4, 721, 1696, 0],
    [746, 1901, 0, 748, 1901, 2, 751, 1957, 15, 753, 2006, 35, 756, 2065, 48, 758, 2137, 54, 776, 2536, 58, 786, 2648, 52, 796, 2663, 11, 806, 2647, 0],
    [813, 3000, 0, 816, 3000, 5, 821, 3009, 37, 823, 3010, 46, 833, 3012, 50, 846, 2914, 43, 853, 2501, 42, 868, 1875, 61, 880, 1546, 61, 890, 1254, 65, 893, 1193, 62, 903, 971, 13, 910, 915, 0],
    [918, 2069, 0, 920, 2069, 1, 923, 2057, 9, 928, 2067, 38, 930, 2076, 43, 938, 2101, 49, 950, 2170, 50, 955, 2212, 47, 965, 2267, 10, 973, 2292, 0],
    [940, 989, 0, 963, 993, 8, 998, 989, 0],
    [1000, 2392, 0, 1003, 2392, 6, 1008, 2393, 33, 1018, 2384, 42, 1038, 2373, 38, 1048, 2378, 8, 1060, 2377, 0],
    [1020, 985, 0, 1045, 986, 7, 1078, 986, 0],
    [1063, 2366, 0, 1073, 2360, 0, 1075, 2207, 2, 1078, 2170, 11, 1082, 2136, 40, 1090, 2076, 47, 1108, 1950, 45, 1110, 1930, 42, 1120, 1871, 6, 1127, 1822, 0],
    [1092, 985, 0, 1108, 984, 5, 1115, 901, 7, 1150, 896, 0],
    [1147, 1742, 0, 1150, 1742, 1, 1152, 1711, 11, 1157, 1704, 43, 1160, 1698, 48, 1167, 1678, 50, 1182, 1685, 47, 1192, 1677, 11, 1197, 1671, 4, 1220, 1698, 1, 1225, 1827, 3, 1227, 1827, 0],
    [1170, 896, 0, 1190, 898, 7, 1225, 900, 0],
    [1222, 1928, 0, 1225, 1928, 3, 1230, 1929, 33, 1232, 1940, 43, 1250, 2059, 48, 1257, 2108, 43, 1267, 2139, 8, 1275, 2129, 0],
    [1242, 898, 0, 1265, 904, 7, 1295, 899, 0],
    [1292, 2209, 0, 1295, 2209, 1, 1297, 2228, 10, 1302, 2231, 38, 1304, 2224, 42, 1322, 2107, 47, 1330, 2028, 42, 1340, 1950, 10, 1349, 1944, 0],
    [1314, 905, 0, 1340, 911, 7, 1372, 921, 0],
    [1367, 1857, 0, 1369, 1857, 4, 1374, 1858, 35, 1377, 1858, 45, 1402, 1892, 52, 1407, 1932, 45, 1417, 2034, 8, 1424, 2113, 0],
    [1389, 916, 0, 1414, 918, 7, 1447, 930, 0],
    [1449, 2483, 0, 1454, 2423, 7, 1459, 2436, 35, 1462, 2445, 41, 1479, 2495, 46, 1484, 2508, 42, 1489, 2499, 21, 1494, 2513, 6, 1502, 2530, 0],
    [1472, 926, 0, 1489, 931, 7, 1499, 932, 0],
    [1494, 1537, 0, 1502, 1583, 5, 1524, 1579, 0],
    [1517, 2522, 0, 1522, 2600, 4, 1526, 2624, 31, 1532, 2647, 39, 1566, 2854, 38, 1606, 2894, 38, 1614, 2822, 35, 1624, 2684, 42, 1666, 2210, 49, 1681, 2140, 44, 1689, 2117, 14, 1696, 2094, 0],
    [1539, 1591, 0, 1569, 1598, 6, 1689, 1616, 7, 1719, 1617, 0],
    [1746, 1189, 0, 1748, 1189, 5, 1751, 1268, 20, 1754, 1256, 41, 1756, 1218, 55, 1761, 1248, 60, 1778, 1259, 53, 1788, 1232, 23, 1791, 1272, 18, 1798, 1238, 2, 1801, 1205, 2, 1803, 1284, 2, 1813, 1334, 0, 1823, 1286, 0],
    [1781, 1613, 0, 1783, 1613, 9, 1788, 1609, 11, 1823, 1614, 0]
  ]
  static let codeMs = 1823

  /// Whistle contour: (seconds, Hz) and (seconds, dB).
  static let whistleHz: [(Double, Double)] = [(0, 1603), (0.03, 1645), (0.06, 1740), (0.12, 1850), (0.18, 1960), (0.24, 2100),
    (0.30, 2160), (0.36, 2200), (0.40, 2195), (0.46, 2166), (0.52, 2098), (0.58, 1978), (0.64, 1846), (0.66, 1699),
    (0.70, 1640), (0.72, 1590)]
  static let whistleDb: [(Double, Double)] = [(0, -30), (0.04, -13), (0.10, -9), (0.30, -6), (0.50, -7), (0.58, -10),
    (0.62, -14), (0.66, -24), (0.70, -38), (0.72, -60)]

  private static func interpolate(_ table: [(Double, Double)], at t: Double) -> Double {
    guard let first = table.first, let last = table.last else { return 0 }
    if t <= first.0 { return first.1 }
    for i in 1..<table.count where t <= table[i].0 {
      let (t0, v0) = table[i - 1], (t1, v1) = table[i]
      return v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    }
    return last.1
  }

  /// The rapid code: a chain of short pitch glides with chord bursts underneath. About 1.8 s.
  public static func code(volume: Float, sampleRate sr: Double = 48000) -> [Float] {
    let n = Int(Double(codeMs) / 1000 * sr) + 1
    var out = [Float](repeating: 0, count: n)
    for tone in codeScore {
      let count = tone.count / 3
      guard count >= 2 else { continue }
      var seg = 0
      var phase = 0.0
      let startSample = Int(Double(tone[0]) / 1000 * sr), endSample = min(n - 1, Int(Double(tone[(count - 1) * 3]) / 1000 * sr))
      guard endSample > startSample else { continue }
      let fade = min(Int(0.003 * sr), (endSample - startSample) / 2)
      for s in startSample...endSample {
        let ms = Double(s) / sr * 1000
        while seg < count - 2 && ms > Double(tone[(seg + 1) * 3]) { seg += 1 }
        let t0 = Double(tone[seg * 3]), t1 = Double(tone[(seg + 1) * 3])
        let u = t1 > t0 ? min(1, max(0, (ms - t0) / (t1 - t0))) : 1
        let f = Double(tone[seg * 3 + 1]) + (Double(tone[(seg + 1) * 3 + 1]) - Double(tone[seg * 3 + 1])) * u
        var a = (Double(tone[seg * 3 + 2]) + (Double(tone[(seg + 1) * 3 + 2]) - Double(tone[seg * 3 + 2])) * u) / 100
        let k = s - startSample
        if k < fade { a *= Double(k) / Double(fade) } else if endSample - s < fade { a *= Double(endSample - s) / Double(fade) }
        phase += 2 * Double.pi * f / sr
        out[s] += Float(a * sin(phase))
      }
    }
    return normalized(out, to: volume)
  }

  /// The closing whistle: 0.72 s, an arch from about 1600 Hz up to 2200 Hz and back, with a faint overtone.
  public static func whistle(volume: Float, sampleRate sr: Double = 48000) -> [Float] {
    let n = Int(0.72 * sr)
    var out = [Float](repeating: 0, count: n)
    var phase = 0.0
    for i in 0..<n {
      let t = Double(i) / sr
      phase += 2 * Double.pi * interpolate(whistleHz, at: t) / sr
      let a = pow(10, interpolate(whistleDb, at: t) / 20)
      out[i] = Float(a * (sin(phase) + 0.07 * sin(2 * phase)))
    }
    return normalized(out, to: volume)
  }

  /// Code, a breath of silence, then the whistle.
  public static func codeAndWhistle(volume: Float, sampleRate sr: Double = 48000) -> [Float] {
    code(volume: volume, sampleRate: sr) + [Float](repeating: 0, count: Int(0.01 * sr)) + whistle(volume: volume, sampleRate: sr)
  }

  private static func normalized(_ x: [Float], to volume: Float) -> [Float] {
    let peak = max(x.map { abs($0) }.max() ?? 1, 1e-6)
    let gain = max(0.2, min(1, volume)) * 0.85 / peak
    return x.map { $0 * gain }
  }
}
