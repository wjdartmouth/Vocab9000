import Foundation

enum SettingsStore {
    private static let onboardingKey = "settings.onboarding.done"
    private static let dailyGoalKey = "settings.dailyGoal"
    private static let newCardCapKey = "settings.newCardCap"
    private static let sessionCapKey = "settings.sessionCap"
    private static let studyGoalKey = "settings.studyGoal"

    static var onboardingDone: Bool {
        get { UserDefaults.standard.bool(forKey: onboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: onboardingKey) }
    }

    static var dailyGoal: Int {
        get {
            let v = UserDefaults.standard.object(forKey: dailyGoalKey) as? Int
            return max(5, v ?? 20)
        }
        set { UserDefaults.standard.set(max(5, newValue), forKey: dailyGoalKey) }
    }

    static var newCardCap: Int {
        get {
            let v = UserDefaults.standard.object(forKey: newCardCapKey) as? Int
            return max(1, v ?? 20)
        }
        set { UserDefaults.standard.set(max(1, newValue), forKey: newCardCapKey) }
    }

    static var sessionCap: Int {
        get {
            let v = UserDefaults.standard.object(forKey: sessionCapKey) as? Int
            return max(5, v ?? 40)
        }
        set { UserDefaults.standard.set(max(5, newValue), forKey: sessionCapKey) }
    }

    /// conversation / exam / school
    static var studyGoal: String {
        get { UserDefaults.standard.string(forKey: studyGoalKey) ?? "conversation" }
        set { UserDefaults.standard.set(newValue, forKey: studyGoalKey) }
    }
}
