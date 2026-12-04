import Contacts
import SwiftUI

enum ParticipantPhoto {
    static var allowed: Bool {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        return status == .authorized
    }

    static func thumbnail(for identity: String) async -> Data? {
        guard allowed else { return nil }
        let email = identity.contains("@")
        let predicate = email ? CNContact.predicateForContacts(matchingEmailAddress: identity)
                              : CNContact.predicateForContacts(matchingName: identity)
        let keys = [CNContactThumbnailImageDataKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey] as [CNKeyDescriptor]
        guard let contacts = try? CNContactStore().unifiedContacts(matching: predicate, keysToFetch: keys) else { return nil }
        let matches = contacts.filter { contact in
            email || [contact.givenName, contact.nickname, [contact.givenName, contact.familyName].joined(separator: " ")]
                .contains { $0.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(identity) == .orderedSame }
        }
        return matches.count == 1 ? matches[0].thumbnailImageData : nil
    }
}

struct ParticipantAvatar: View {
    let identity: String
    let label: String
    let size: CGFloat
    let enabled: Bool
    @State private var photo: NSImage?

    var body: some View {
        ZStack {
            Circle().fill(Theme.raised)
            if enabled, let photo {
                Image(nsImage: photo).resizable().scaledToFill()
            } else {
                Text(String(label.prefix(1)).uppercased()).font(.system(size: size * 0.44, weight: .semibold))
            }
        }
        .frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
        .task(id: (enabled ? "photo:" : "initial:") + identity) {
            photo = nil
            guard enabled, let data = await ParticipantPhoto.thumbnail(for: identity), !Task.isCancelled else { return }
            photo = NSImage(data: data)
        }
    }
}
