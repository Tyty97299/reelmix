import SwiftUI

/// Small People section on the library screen. Face groups the app already makes can be
/// named, renamed, forgotten or merged. Names and merges stay on this iPhone and are
/// never uploaded.
struct PeopleSectionView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editingGroup: PersonGroup?
    @State private var nameDraft = ""
    @State private var showMerge = false
    @State private var mergeSelection: [String] = []
    @State private var mergeName = ""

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
                if model.personGroups.count >= 2 {
                    Button {
                        mergeSelection = []
                        mergeName = ""
                        showMerge = true
                    } label: {
                        Label("Merge people", systemImage: "person.2.badge.gearshape")
                            .font(Theme.TypeScale.secondaryMedium)
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Merge people")
                    .accessibilityIdentifier("mediapics.peopleMerge")
                }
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
        .sheet(isPresented: $showMerge) {
            mergeSheet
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

    // MARK: - Merge sheet

    private var mergeSheet: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Merge two people")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Text("Pick two face groups that are the same person. Their photos join into one group with one name. The merge is saved only on this iPhone.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        VStack(spacing: Theme.Space.tight) {
                            ForEach(model.personGroups) { group in
                                mergeRow(group)
                            }
                        }
                        Text("\(mergeSelection.count) of 2 selected")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityLabel("Selection count")
                            .accessibilityValue("\(mergeSelection.count) of 2 selected")
                            .accessibilityIdentifier("mediapics.mergeCount")
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ONE NAME")
                                .font(Theme.TypeScale.label)
                                .foregroundStyle(Theme.textSecondary)
                            TextField("Name", text: $mergeName)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .padding(Theme.Space.small)
                                .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                                .accessibilityLabel("Merged person name")
                                .accessibilityIdentifier("mediapics.mergeName")
                        }
                        PrimaryButton(title: "Merge into one person",
                                      systemImage: "person.2.fill",
                                      isEnabled: canMerge) {
                            guard mergeSelection.count == 2 else { return }
                            let primary = mergeSelection[0]
                            let secondary = mergeSelection[1]
                            model.mergePersonGroups(primaryID: primary, secondaryID: secondary, name: mergeName)
                            showMerge = false
                        }
                        .accessibilityLabel("Merge into one person")
                        .accessibilityIdentifier("mediapics.mergeConfirm")
                    }
                    .padding(Theme.Space.screen)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .navigationTitle("Merge people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showMerge = false }
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Cancel merge")
                }
            }
        }
        .presentationDetents([.large])
        .onChange(of: mergeSelection) { _, newValue in
            let groups = model.personGroups
            let existing = newValue.compactMap { id in groups.first { $0.id == id }?.name }.first ?? ""
            mergeName = existing
        }
    }

    private var canMerge: Bool {
        mergeSelection.count == 2 && !mergeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func mergeRow(_ group: PersonGroup) -> some View {
        let isSelected = mergeSelection.contains(group.id)
        return Button {
            if isSelected {
                mergeSelection.removeAll { $0 == group.id }
            } else if mergeSelection.count < 2 {
                mergeSelection.append(group.id)
            } else {
                mergeSelection.removeFirst()
                mergeSelection.append(group.id)
            }
        } label: {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.displayName)
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(group.photoCount) photos · \(group.id)")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 4)
                if isSelected {
                    Text("Selected")
                        .font(Theme.TypeScale.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(Theme.Space.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSelected ? "Selected \(group.displayName)" : "Select \(group.displayName)")
        .accessibilityIdentifier("mediapics.mergePerson.\(group.id.replacingOccurrences(of: " ", with: "-"))")
    }
}
