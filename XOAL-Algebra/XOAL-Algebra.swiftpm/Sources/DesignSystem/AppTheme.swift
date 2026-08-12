import SwiftUI

enum AppTheme {
    static let workspace = Color(.systemGroupedBackground)
    static let documentBorder = Color(.separator).opacity(0.55)
    static let controlSpacing: CGFloat = 8
    static let panelCornerRadius: CGFloat = 28
}

extension Color {
    static let deepIndigo = Color(
        red: 45.0 / 255.0,
        green: 50.0 / 255.0,
        blue: 80.0 / 255.0
    )
}

private struct MaterialPanelModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.72), lineWidth: 0.75)
            }
            .shadow(color: Color.black.opacity(0.10), radius: 18, y: 8)
    }
}

extension View {
    func materialPanel(cornerRadius: CGFloat = AppTheme.panelCornerRadius) -> some View {
        modifier(MaterialPanelModifier(cornerRadius: cornerRadius))
    }
}
