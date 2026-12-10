import SwiftUI

struct SourceBadge: View {
    let profile: SourceProfile
    var account: String?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: profile.systemImage)
            Text(profile.name)
            if let account = account?.nilIfBlank {
                Text("· \(account)").foregroundStyle(profile.color.opacity(0.75))
            }
        }
        .font(.caption2.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(profile.color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(profile.color.opacity(0.12), in: Capsule())
    }
}

struct ItemRow: View {
    let item: InboxItem
    let profile: SourceProfile
    let now: Date

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(item.isRead ? Color.clear : Color.accentColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    SourceBadge(profile: profile, account: item.account)
                    Spacer(minLength: 4)
                    trailingMeta
                }
                if let sender = item.senderDisplayName {
                    Text(sender)
                        .font(.subheadline.weight(item.isRead ? .regular : .semibold))
                        .lineLimit(1)
                }
                Text(item.title)
                    .font(.body.weight(item.isRead ? .regular : .semibold))
                    .lineLimit(2)
                if !item.body.isEmpty {
                    Text(item.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var trailingMeta: some View {
        HStack(spacing: 4) {
            if let last = item.lastOutbound {
                OutboundStateIcon(state: last.state)
            }
            if item.status == .snoozed, let until = item.snoozedUntil, until > now {
                Label(until.formatted(.relative(presentation: .named)), systemImage: "clock")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.orange)
            } else {
                Text(item.receivedAt.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }
}

struct OutboundStateIcon: View {
    let state: DispatchState

    var body: some View {
        switch state {
        case .pending: Image(systemName: "arrow.up.circle.dotted").foregroundStyle(.secondary)
        case .sent: Image(systemName: "arrowshape.turn.up.left.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
        case .cancelled: Image(systemName: "xmark.circle").foregroundStyle(.secondary)
        }
    }
}
