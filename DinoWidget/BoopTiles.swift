import SwiftUI
import UIKit
import WidgetKit

struct BoopTiles: View {
    // A plain fill turns white on a tinted Home Screen; a full-color image does not.
    private static let olive = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
        UIColor(red: 0x60 / 255, green: 0x6C / 255, blue: 0x38 / 255, alpha: 1).setFill()
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    }
    let status: BoopStatus?

    var body: some View {
        VStack(spacing: 8) {
            row(HomeBoops.all.prefix(3))
            row(HomeBoops.all.dropFirst(3).prefix(3))
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func row(_ messages: ArraySlice<String>) -> some View {
        HStack(spacing: 8) {
            ForEach(messages, id: \.self) { message in
                // Invalidatable content inside a button that runs in the app kills the tap, so it sits behind.
                ZStack {
                    label(message).accessibilityHidden(true)
                    Button(intent: SendBoopIntent(message: message)) {
                        Color.white.opacity(0.01).contentShape(.rect(cornerRadius: 15))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(status?.message == message ? status?.label ?? message : "Send \(message)")
                }
            }
        }
    }

    private func label(_ message: String) -> some View {
        let text = status?.message == message ? status?.label ?? message : message
        return Text(text)
            .font(.custom("Fredoka", size: text.count == 1 ? 30 : 13.5).weight(.medium))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .invalidatableContent()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Image(uiImage: Self.olive).resizable().widgetAccentedRenderingMode(.fullColor)
            }
            .clipShape(.rect(cornerRadius: 15))
    }
}
