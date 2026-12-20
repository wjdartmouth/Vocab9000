import SwiftUI

struct OnboardingView: View {
    var onFinished: () -> Void

    @State private var goal = SettingsStore.studyGoal
    @State private var dailyGoal = Double(SettingsStore.dailyGoal)
    @State private var enableReminder = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(L10n.t("onboarding.blurb"))
                        .font(.body)
                } header: {
                    Text(L10n.t("onboarding.title"))
                }

                Section(L10n.t("onboarding.goal")) {
                    Picker(L10n.t("onboarding.goal"), selection: $goal) {
                        Text(L10n.t("onboarding.goal_conversation")).tag("conversation")
                        Text(L10n.t("onboarding.goal_exam")).tag("exam")
                        Text(L10n.t("onboarding.goal_school")).tag("school")
                    }
                    .pickerStyle(.inline)
                }

                Section(L10n.t("settings.daily_goal")) {
                    Stepper(value: $dailyGoal, in: 5...80, step: 5) {
                        Text(L10n.format("settings.daily_goal_value", Int(dailyGoal)))
                    }
                }

                Section {
                    Toggle(L10n.t("settings.reminder_toggle"), isOn: $enableReminder)
                } footer: {
                    Text(L10n.t("onboarding.reminder_footer"))
                }

                Section {
                    Button(L10n.t("onboarding.start")) {
                        Task { await finish() }
                    }
                    .font(.headline)
                }
            }
            .navigationTitle(L10n.t("onboarding.title"))
        }
    }

    private func finish() async {
        SettingsStore.studyGoal = goal
        SettingsStore.dailyGoal = Int(dailyGoal)
        if goal == "exam" {
            SettingsStore.newCardCap = 15
        } else if goal == "school" {
            SettingsStore.newCardCap = 10
        } else {
            SettingsStore.newCardCap = 20
        }
        if enableReminder {
            let ok = await NotificationService.requestPermission()
            NotificationService.isEnabled = ok
        }
        SettingsStore.onboardingDone = true
        onFinished()
    }
}
