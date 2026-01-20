//
//  ContentView.swift
//  NFCPassportPOC
//
//  Created by meshal on 1/20/26.
//

import NFCPassportReader
import SwiftUI

struct ContentView: View {
    @State private var isScanningMRZ = false
    @State private var scannedKey: String?
    @State private var passport: NFCPassportModel?
    @State private var errorMessage: String?
    @State private var isReading = false

    private let reader: PassportReader = {
        let reader = PassportReader()
        reader.logHandler = PassportLogHandlers.osLog()
        return reader
    }()

    var body: some View {
        NavigationStack {
            Form {
                Button(isReading ? "Reading chip…" : "Scan passport") {
                    scannedKey = nil
                    isScanningMRZ = true
                }
                .disabled(isReading)

                if let scannedKey {
                    Section("Scanned from the page") {
                        LabeledContent("Document", value: field(scannedKey, 0..<9))
                        LabeledContent("Born", value: field(scannedKey, 10..<16))
                        LabeledContent("Expires", value: field(scannedKey, 17..<23))
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }

                if let passport {
                    Section("Chip data") {
                        if let photo = passport.passportImage {
                            Image(uiImage: photo)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 220)
                        }
                        LabeledContent("Name", value: "\(passport.firstName) \(passport.lastName)")
                        LabeledContent("Nationality", value: passport.nationality)
                        LabeledContent("Document", value: passport.documentNumber)
                        LabeledContent("Born", value: passport.dateOfBirth)
                        LabeledContent("Expires", value: passport.documentExpiryDate)
                        LabeledContent("Sex", value: passport.gender)
                    }
                }
            }
            .navigationTitle("Passport Reader")
            .sheet(isPresented: $isScanningMRZ, onDismiss: readChip) {
                MRZScannerView { key in
                    scannedKey = key
                    isScanningMRZ = false
                }
                .ignoresSafeArea()
            }
        }
    }

    private func field(_ key: String, _ range: Range<Int>) -> String {
        String(Array(key)[range]).replacingOccurrences(of: "<", with: "")
    }

    private func readChip() {
        guard let key = scannedKey else { return }
        isReading = true
        errorMessage = nil
        passport = nil
        Task {
            do {
                passport = try await reader.readPassport(accessKey: .mrz(key), tags: [.COM, .DG1, .DG2])
            } catch {
                errorMessage = error.localizedDescription
            }
            isReading = false
        }
    }
}

#Preview {
    ContentView()
}
