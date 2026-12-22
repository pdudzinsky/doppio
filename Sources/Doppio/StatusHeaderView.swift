import AppKit
import DoppioMenu
import Observation
import SwiftUI

/// The header's content; MenuController sets it, SwiftUI redraws what changed (also while the menu tracks).
@MainActor
@Observable
final class HeaderModel {
    var header: Header

    init(_ header: Header) { self.header = header }
}

/// Where the header sits in the menu. The menu draws item images in a column from x = 16 and titles from
/// x = 36 (macOS 26.7, with the 16 pt cup images); the header's text starts with the titles and its row
/// symbols sit on the item images' axis.
enum HeaderMetrics {
    static let width: CGFloat = 300
    static let leading: CGFloat = 5
    static let trailing: CGFloat = 14
    static let glyph: CGFloat = 26
    static let glyphGap: CGFloat = 5
    /// Rows start at the menu's image column.
    static let rowIndent: CGFloat = 16 - leading
    static let rowSymbol: CGFloat = 16
    static let rowGap: CGFloat = 4
    static var textWidth: CGFloat { width - leading - glyph - glyphGap - trailing }
}

/// The live status header: glyph, title, lines and rows. VoiceOver reads it as one text, `header.spoken`, from
/// HeaderHostingView; nothing in the SwiftUI tree reaches VoiceOver.
struct StatusHeaderView: View {
    let model: HeaderModel
    /// The height the content needs; the controller resizes the item view to it.
    let onHeight: (CGFloat) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let header = model.header
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: HeaderMetrics.glyphGap) {
                StatusHeaderGlyph(glyph: header.glyph)
                VStack(alignment: .leading, spacing: 2) {
                    Text(header.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .labelColor))
                    ForEach(Array(header.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 12)).monospacedDigit()
                            .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    }
                }
                .padding(.top, 4)
                .frame(width: HeaderMetrics.textWidth, alignment: .leading)
            }
            ForEach(Array(header.rows.enumerated()), id: \.offset) { _, row in
                HeaderRowView(row: row, reduceMotion: reduceMotion)
                    .padding(.top, 8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, HeaderMetrics.leading)
        .padding(.trailing, HeaderMetrics.trailing)
        .padding(.top, 6)
        .padding(.bottom, 9)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        .frame(width: HeaderMetrics.width, alignment: .leading)
        // While the item view catches up with a new height, the content stays at the top.
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct HeaderRowView: View {
    let row: Header.Row
    let reduceMotion: Bool

    private var warning: Bool { row.style == .warning }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: HeaderMetrics.rowGap) {
            symbol.frame(width: HeaderMetrics.rowSymbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.system(size: 12, weight: warning ? .medium : .regular))
                    .foregroundStyle(Color(nsColor: warning ? .labelColor : .secondaryLabelColor))
                if let detail = row.detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: HeaderMetrics.textWidth, alignment: .leading)
        }
        .padding(.leading, HeaderMetrics.rowIndent)
    }

    /// The row's symbol, or a progress indicator; with Reduce Motion the symbol stands still instead.
    @ViewBuilder private var symbol: some View {
        if row.spinner && !reduceMotion {
            ProgressView()
                .controlSize(.small)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        } else {
            Image(systemName: row.symbol)
                .font(.system(size: Self.pointSize(row.symbol)))
                .foregroundStyle(Color(nsColor: warning ? .systemOrange : .secondaryLabelColor))
        }
    }

    /// 12 pt, or less for a symbol wider than its column (the battery), so it keeps a gap to the text.
    private static func pointSize(_ symbol: String) -> CGFloat {
        let size: CGFloat = 12
        let fits = HeaderMetrics.rowSymbol + 1
        guard let width = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: size, weight: .regular))?.size.width,
              width > fits else { return size }
        return size * fits / width
    }
}

/// The header as one static text for VoiceOver: no children, no subrole, the spoken form of the header on
/// screen as its value (the way AppKit labels read). It reads the same model as the view, so the two never part.
final class HeaderHostingView: NSHostingView<StatusHeaderView> {
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { nil }
    override func accessibilityValue() -> Any? { rootView.model.header.spoken }
    override func accessibilityLabel() -> String? { nil }
    override func accessibilityChildren() -> [Any]? { [] }
}
