import SwiftUI

struct MeetingProperty<Content: View>: View {
    let name: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: icon).frame(width: 14)
                Text(name)
            }
            .font(Theme.meta).foregroundStyle(Theme.ink3)
            .frame(width: 90, alignment: .leading)
            content().font(Theme.ui).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, minHeight: 25, alignment: .leading)
    }
}
