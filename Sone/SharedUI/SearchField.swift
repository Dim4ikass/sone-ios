import SwiftUI

/// Own field instead of `.searchable`: the system cancel button would ignore the in-app language.
struct SearchField: View {
    @EnvironmentObject private var localization: LocalizationManager
    @FocusState private var isFocused: Bool

    @Binding var text: String
    var prompt = L10nKey.searchPrompt
    var height: CGFloat = 48

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(localization[prompt], text: $text)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(localization[.clearSearch])
            }
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, text.isEmpty ? Metrics.margin : 0)
        .frame(minHeight: height)
        .contentShape(ControlShape())
        .onTapGesture { isFocused = true }
        .glassSurface(in: ControlShape())
    }
}

/// Search inside of a list and its order, side by side.
struct ListTools: View {
    @EnvironmentObject private var localization: LocalizationManager

    @Binding var text: String
    @Binding var order: ListOrder
    let orders: [ListOrder]
    /// Shows a button that plays the list.
    var onPlay: (() -> Void)? = nil
    var onShuffle: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let onPlay {
                RoundGlassButton(symbolName: "play.fill", title: localization[.play], action: onPlay)
            }
            if let onShuffle {
                RoundGlassButton(symbolName: "shuffle", title: localization[.shuffle], action: onShuffle)
            }
            SearchField(text: $text, prompt: .filterPrompt, height: Metrics.touchTarget)
            Menu {
                Picker(localization[.sortOrder], selection: $order) {
                    ForEach(orders) { order in Text(localization[order.titleKey]).tag(order) }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(order == orders.first ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Circle())
            }
            .glassSurface(in: ControlShape(), interactive: true)
            .accessibilityLabel(localization[.sortOrder])
            .accessibilityValue(localization[order.titleKey])
        }
    }
}
