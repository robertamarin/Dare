import SwiftUI

/// Game options, comfort filters and app settings.
struct OptionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Group {
                Section {
                    Picker(L("options.heat"), selection: $model.prefs.heat) {
                        ForEach(Heat.allCases) { heat in
                            Text(L("heat." + heat.rawValue)).tag(heat)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(L("heat." + model.prefs.heat.rawValue + ".detail"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text(L("options.heat"))
                }

                Section {
                    Picker(L("options.limit"), selection: $model.prefs.strikeLimit) {
                        ForEach([5, 10, 15], id: \.self) { limit in
                            Text(String(limit)).tag(limit)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(L("options.limit"))
                }

                Section {
                    Toggle(isOn: $model.prefs.groupCards) {
                        label(L("options.group"), detail: L("options.group.detail"))
                    }
                } header: {
                    Text(L("options.game"))
                }

                Section {
                    ForEach(CardTag.all, id: \.self) { tag in
                        Toggle(isOn: blockedBinding(tag)) {
                            label(L("filter." + tag), detail: L("filter." + tag + ".detail"))
                        }
                    }
                } header: {
                    Text(L("options.comfort"))
                } footer: {
                    Text(L("options.comfort.detail"))
                }

                Section {
                    Button(L("options.memory.reset")) {
                        model.forgetPlayedCards()
                    }
                    .disabled(model.rememberedCount == 0)
                } header: {
                    Text(L("options.memory"))
                } footer: {
                    Text(L("options.memory.detail", ["n": String(model.rememberedCount)]))
                }

                Section {
                    Toggle(L("options.sound"), isOn: $model.prefs.sound)
                    Toggle(L("options.haptics"), isOn: $model.prefs.haptics)
                    // Only worth showing while some deck is paid.
                    if model.content.manifest.decks.contains(where: { $0.premium }) {
                        Button(L("options.restore")) {
                            Task {
                                await model.store.restore()
                            }
                        }
                        .disabled(model.store.isWorking)
                    }
                    #if DEBUG
                    Toggle(L("options.unlockDebug"), isOn: debugBinding)
                    #endif
                } header: {
                    Text(L("options.app"))
                }
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.backgroundDeep)
            .tint(Theme.success)
            .navigationTitle(L("options.title"))
            .toolbarBackground(Theme.backgroundDeep, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("options.done")) {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func label(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func blockedBinding(_ tag: String) -> Binding<Bool> {
        Binding(
            get: { model.isBlocked(tag) },
            set: { model.setBlocked(tag, $0) }
        )
    }

    private var debugBinding: Binding<Bool> {
        Binding(
            get: { model.store.debugUnlocked },
            set: { model.store.setDebugUnlocked($0) }
        )
    }
}

/// Shown when a locked deck is tapped.
struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let store = model.store
        SheetScaffold(title: L("paywall.title")) {
            HStack(spacing: -4) {
                ForEach(model.content.manifest.decks.filter { $0.premium }) { deck in
                    DeckIcon(deck: deck, size: 60)
                }
            }
            .padding(.leading, -6)
            ForEach(["paywall.line1", "paywall.line2", "paywall.line3"], id: \.self) { key in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Theme.success)
                    Text(L(key))
                        .font(Theme.rounded(16, .bold))
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
            }

            if let product = store.product {
                Button(L("paywall.buy", ["price": product.displayPrice])) {
                    Task {
                        await store.purchase()
                    }
                }
                .buttonStyle(BigButtonStyle.deck(model.content.manifest.decks.first))
                .disabled(store.isWorking)
                .padding(.top, 10)
            } else {
                Text(L("paywall.unavailable"))
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 10)
            }

            Button(L("paywall.restore")) {
                Task {
                    await store.restore()
                }
            }
            .buttonStyle(BigButtonStyle.plain)
            .disabled(store.isWorking)

            Button(L("paywall.close")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.plain)
        }
        .task {
            await store.refresh()
        }
        .onChange(of: store.isUnlocked) { _, unlocked in
            if unlocked {
                dismiss()
            }
        }
    }
}

/// Asked once, the first time an adult deck is picked.
struct AgeGateView: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        SheetScaffold(title: L("age.title")) {
            Text(L("age.body"))
                .font(Theme.rounded(16, .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 10)
            Button(L("age.confirm"), action: onConfirm)
                .buttonStyle(BigButtonStyle.white)
            Button(L("age.cancel"), action: onCancel)
                .buttonStyle(BigButtonStyle.plain)
        }
    }
}
