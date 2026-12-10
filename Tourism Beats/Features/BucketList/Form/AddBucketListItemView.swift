import SwiftData
import SwiftUI

// MARK: - AddBucketListItemView

/// A sheet for adding a place to visit or an activity to do, or for
/// changing one already on the list.
struct AddBucketListItemView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var form: BucketListFormViewModel
    @State private var isChoosingCountry = false

    /// - Parameter item: The item to change, or `nil` to add a new one.
    init(editing item: BucketListItem? = nil) {
        self._form = State(initialValue: BucketListFormViewModel(editing: item))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: self.$form.kind) {
                        ForEach(BucketListItemKind.allCases) { kind in
                            Label(kind.title, systemImage: kind.systemImage)
                                .tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                // Both kinds share one section, a question and its answer, so
                // switching swaps only what's inside it.
                Section {
                    switch self.form.kind {
                    case .place:
                        BucketListPlaceFields(form: self.form) {
                            self.isChoosingCountry = true
                        }
                    case .activity:
                        BucketListActivityField(form: self.form)
                    }
                } header: {
                    Text(self.form.kind.prompt)
                        .contentTransition(.opacity)
                }
            }
            .animation(self.reduceMotion ? nil : AnimationTokens.snappy, value: self.form.kind)
            .navigationTitle(self.form.isEditing ? "Edit Item" : "Add to Bucket List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) {
                        self.dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(self.form.isEditing ? "Save" : "Add", systemImage: "checkmark", action: self.add)
                        .disabled(!self.form.canAdd)
                }
            }
            .keyboardDismissal()
            // Presented from here, not from the form's lazy rows.
            .sheet(isPresented: self.$isChoosingCountry) {
                BucketListPlacePicker(form: self.form)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func add() {
        guard self.form.add(to: BucketListViewModel(modelContext: self.modelContext)) else { return }
        self.dismiss()
    }
}
