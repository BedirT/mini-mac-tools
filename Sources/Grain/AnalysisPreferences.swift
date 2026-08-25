import Foundation

@MainActor
struct AnalysisPreferences {
  private static let selectedTierKey = "grain.analysisTier"
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var selectedTier: AnalysisTier? {
    defaults.string(forKey: Self.selectedTierKey).flatMap(AnalysisTier.init(rawValue:))
  }

  func save(_ tier: AnalysisTier?) {
    if let tier {
      defaults.set(tier.rawValue, forKey: Self.selectedTierKey)
    } else {
      defaults.removeObject(forKey: Self.selectedTierKey)
    }
  }
}
