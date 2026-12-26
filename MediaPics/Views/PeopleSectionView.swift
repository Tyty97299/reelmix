import SwiftUI

/// Small People section on the library screen. Face groups the app already makes can be
/// named, renamed or forgotten. Names stay on this iPhone and are never uploaded.
struct PeopleSectionView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editingGroup: PersonGroup?
    @State private var nameDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "person.2.fill")
                    .foregroundStyle(Theme.accent)
                Text("People")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text("Names stay on this iPhone")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            if model.personGroups.isEmpty {
                Text("No face groups yet. Grouped faces appear here after tagging.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: Theme.Space.tight) {
                    ForEach(model.personGroups) { group in
                        personRow(group)
                    }
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("People")
        .sheet(item: $editingGroup) { group in
            nameSheet(group)
        }
    }

    private func personRow(_ group: PersonGroup) -> some View {
        HStack(alignment: .center, spacing: Theme.Space.small) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(group.name == nil ? Theme.textSecondary : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.displayName)
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                Text("\(group.photoCount) photos · \(group.id)")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 6)
            Button(group.name == nil ? "Name" : "Rename") {
                nameDraft = group.name ?? ""
                editingGroup = group
            }
            .font(Theme.TypeScale.caption)
            .foregroundStyle(Theme.accent)
            .accessibilityLabel(group.name == nil ? "Name \(group.id)" : "Rename \(group.displayName)")
            if group.name != nil {
                Button("Forget") {
                    model.forgetPersonName(personID: group.id)
                }
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.danger)
                .accessibilityLabel("Forget name for \(group.displayName)")
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("person-\(group.id.replacingOccurrences(of: " ", with: "-"))")
    }

    private func nameSheet(_ group: PersonGroup) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Space.medium) {
                Text(group.name == nil ? "Name \(group.id)" : "Rename \(group.displayName)")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Only stored on this iPhone. It is never uploaded.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                TextField("Name", text: $nameDraft)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .padding(Theme.Space.small)
                    .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                    .accessibilityLabel("Person name")
                HStack(spacing: Theme.Space.small) {
                    Button("Save name") {
                        model.setPersonName(personID: group.id, name: nameDraft)
                        editingGroup = nil
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Cancel") { editingGroup = nil }
                        .buttonStyle(.bordered)
                }
                Spacer()
            }
            .padding(Theme.Space.screen)
            .background(Theme.softBackground.ignoresSafeArea())
        }
    }
}
