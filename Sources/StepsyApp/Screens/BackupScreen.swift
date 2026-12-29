// SPDX-License-Identifier: GPL-3.0-only
// Screens/BackupScreen.swift - Full JSON backup, legacy CSV export, auto-backup scheduling, and file import.

import SwiftUI
import UniformTypeIdentifiers
import StepsyCore

public struct BackupScreen: View {
    @ObservedObject public var vm: BackupViewModel
    @Environment(\.stepsyPalette) private var palette
    public let onBack: () -> Void

    @State private var showFullExporter = false
    @State private var showCsvExporter = false
    @State private var showImporter = false
    @State private var showLocationPrompt = false
    @State private var pendingLocationPath = ""
    @State private var openFrequencyAfterLocation = false

    public init(vm: BackupViewModel, onBack: @escaping () -> Void) {
        self.vm = vm
        self.onBack = onBack
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScreenHeaderView(title: "Backup", onBack: onBack)

                ScrollView {
                    VStack(spacing: 12) {
                        SectionLabelView("Import", topPadding: 8)
                        SettingGroupView {
                            SettingRowView(
                                title: "Import",
                                summary: "Restore from a Stepsy backup .json or a legacy .csv file.",
                                systemIcon: "square.and.arrow.down",
                                action: { showImporter = true }
                            )
                            .accessibilityIdentifier("backup_import_row")
                        }

                        SectionLabelView("Export")
                        SettingGroupView {
                            SettingRowView(
                                title: "Auto backup frequency",
                                summary: vm.frequencySummary,
                                systemIcon: "clock.arrow.circlepath",
                                action: {
                                    if vm.locationSet {
                                        vm.showFrequencyDialog = true
                                    } else {
                                        openFrequencyAfterLocation = true
                                        pendingLocationPath = "Documents/StepsyBackups"
                                        showLocationPrompt = true
                                    }
                                }
                            )
                            .accessibilityIdentifier("backup_frequency_row")

                            if vm.frequency > 0 {
                                SettingDividerView()
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Number of backups to keep")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(palette.onSurface)
                                    PillSelectorView(
                                        options: vm.retentionOptions,
                                        selected: vm.retention,
                                        onSelect: { val in vm.setRetention(val) }
                                    )
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                            }

                            SettingDividerView()
                            SettingRowView(
                                title: "Auto backup location",
                                summary: vm.locationSummary,
                                systemIcon: "folder.fill",
                                action: {
                                    openFrequencyAfterLocation = false
                                    pendingLocationPath = vm.locationDisplayPath ?? "Documents/StepsyBackups"
                                    showLocationPrompt = true
                                }
                            )
                            .accessibilityIdentifier("backup_location_row")

                            SettingDividerView()
                            SettingRowView(
                                title: "Backup all data now",
                                summary: "Save your history, hourly data and settings to a .json file.",
                                systemIcon: "square.and.arrow.up",
                                action: {
                                    if vm.locationSet {
                                        _ = vm.runImmediateBackupIfConfigured()
                                    } else {
                                        showFullExporter = true
                                    }
                                }
                            )
                            .accessibilityIdentifier("backup_manual_row")
                        }

                        SectionLabelView("Legacy")
                        SettingGroupView {
                            SettingRowView(
                                title: "Export to CSV",
                                summary: "Steps only (date,steps), no hourly data. For spreadsheets and older versions.",
                                systemIcon: "tablecells",
                                action: { showCsvExporter = true }
                            )
                            .accessibilityIdentifier("backup_csv_row")
                        }

                        Spacer().frame(height: 40)
                    }
                    .padding(.horizontal, 16)
                }
            }

            if let toast = vm.toastMessage {
                ToastBannerView(message: toast, isSuccess: !vm.toastIsError)
                    .padding(.bottom, 24)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                            vm.toastMessage = nil
                        }
                    }
            }
        }
        .onAppear { vm.load() }
        .sheet(isPresented: $vm.showFrequencyDialog) {
            ChoiceOptionDialog(
                title: "Auto backup frequency",
                options: vm.frequencyOptions,
                selected: vm.frequency,
                onSelect: { val in vm.setFrequency(val) },
                onDismiss: { vm.showFrequencyDialog = false }
            )
            .presentationDetents([.medium])
            .presentationBackground(.clear)
        }
        .sheet(isPresented: $showLocationPrompt) {
            StepsyDialogShell(
                title: "Auto backup location",
                confirmTitle: "Set folder",
                dismissTitle: "Cancel",
                confirmEnabled: !pendingLocationPath.trimmingCharacters(in: .whitespaces).isEmpty,
                onDismiss: { showLocationPrompt = false },
                onConfirm: {
                    let path = pendingLocationPath.trimmingCharacters(in: .whitespaces)
                    showLocationPrompt = false
                    vm.setLocation(path)
                    if openFrequencyAfterLocation {
                        vm.showFrequencyDialog = true
                    }
                }
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Enter a local folder path for automatic backups (stored privately on this device).")
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                    TextField("Folder name or path", text: $pendingLocationPath)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("backup_location_field")
                }
            }
            .presentationDetents([.medium])
            .presentationBackground(.clear)
        }
        .fileExporter(
            isPresented: $showFullExporter,
            document: BackupDocument(data: vm.exportFullJSON(), contentType: .json),
            contentType: .json,
            defaultFilename: BackupScheduler.nextBackupFilename()
        ) { result in
            if case .success = result {
                vm.toastMessage = "Manual backup successful"
                vm.toastIsError = false
            }
        }
        .fileExporter(
            isPresented: $showCsvExporter,
            document: BackupDocument(data: vm.exportLegacyCSV().data(using: .utf8) ?? Data(), contentType: .commaSeparatedText),
            contentType: .commaSeparatedText,
            defaultFilename: BackupScheduler.nextBackupFilename().replacingOccurrences(of: ".json", with: ".csv")
        ) { result in
            if case .success = result {
                vm.toastMessage = "Manual backup successful"
                vm.toastIsError = false
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .commaSeparatedText, .data, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    vm.inspectImportFile(data: data)
                } else {
                    vm.toastMessage = "Cannot open file"
                    vm.toastIsError = true
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { vm.pendingImportData != nil },
            set: { if !$0 { vm.pendingImportData = nil } }
        )) {
            StepsyDialogShell(
                title: "Replace step data",
                confirmTitle: "Continue",
                dismissTitle: "Cancel",
                onDismiss: { vm.pendingImportData = nil },
                onConfirm: { vm.confirmPendingImport() }
            ) {
                Text(vm.importWarningMessage)
                    .font(.system(size: 15))
                    .foregroundColor(palette.onSurface)
            }
            .presentationDetents([.medium])
            .presentationBackground(.clear)
        }
    }
}

public struct BackupDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    public var data: Data

    public init(data: Data, contentType: UTType) {
        self.data = data
        _ = contentType
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
