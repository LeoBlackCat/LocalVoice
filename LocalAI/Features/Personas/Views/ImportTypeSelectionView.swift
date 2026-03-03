//
//  ImportTypeSelectionView.swift
//  PersonaBuilder Integration
//
//  Centered modal dialog for choosing import type (Social Media vs Book)
//

import SwiftUI
import NeoBrutalism

@available(iOS 18.0, *)
struct ImportTypeSelectionView: View {
    @EnvironmentObject var styleManager: StyleManager

    let onSelectSocialMedia: () -> Void
    let onSelectBook: () -> Void
    let onSelectLocalVoicePackage: (() -> Void)?
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel()
                }

            // Modal content
            if styleManager.isNeo {
                neoBrutalismContent
            } else {
                classicContent
            }
        }
    }

    // MARK: - NeoBrutalism Style

    private var neoBrutalismContent: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 4) {
                Text("IMPORT PERSONA")
                    .font(.headline.weight(.black))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.black)

                Text("Choose what you'd like to import")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.top, 8)
            }
            .padding(.bottom, 16)

            // Options
            VStack(spacing: 12) {
                // Social Media option
                Button {
                    onSelectSocialMedia()
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.title2)
                            .foregroundColor(styleManager.neoAccentForeground)
                            .frame(width: 44, height: 44)
                            .background(styleManager.currentNeoColor.theme.main)
                            .border(Color.primary, width: 2)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("SOCIAL MEDIA")
                                .font(.subheadline.weight(.black))
                                .foregroundColor(.primary)
                            Text("WhatsApp, Instagram, Facebook exports")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundColor(.primary)
                    }
                    .padding(12)
                    .background(styleManager.inputBackground)
                    .border(Color.primary, width: 2)
                }
                .buttonStyle(.plain)

                // Book option
                Button {
                    onSelectBook()
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "book.fill")
                            .font(.title2)
                            .foregroundColor(styleManager.neoAccentForeground)
                            .frame(width: 44, height: 44)
                            .background(styleManager.currentNeoColor.theme.main)
                            .border(Color.primary, width: 2)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("BOOK / TEXT FILES")
                                .font(.subheadline.weight(.black))
                                .foregroundColor(.primary)
                            Text("Markdown (.md) and text (.txt) files")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundColor(.primary)
                    }
                    .padding(12)
                    .background(styleManager.inputBackground)
                    .border(Color.primary, width: 2)
                }
                .buttonStyle(.plain)

                // LocalVoice Package option
                if let onSelectLocalVoicePackage {
                    Button {
                        onSelectLocalVoicePackage()
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "shippingbox.fill")
                                .font(.title2)
                                .foregroundColor(styleManager.neoAccentForeground)
                                .frame(width: 44, height: 44)
                                .background(styleManager.currentNeoColor.theme.main)
                                .border(Color.primary, width: 2)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("LOCALVOICE PACKAGE")
                                    .font(.subheadline.weight(.black))
                                    .foregroundColor(.primary)
                                Text("Import exported .localvoice persona")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundColor(.primary)
                        }
                        .padding(12)
                        .background(styleManager.inputBackground)
                        .border(Color.primary, width: 2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            // Cancel button
            Button {
                onCancel()
            } label: {
                Text("Cancel")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.neoBrutalism(type: .neutral))
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .padding(.vertical, 20)
        .background(Color(.systemGray6))
        .border(Color.primary, width: 3)
        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
        .padding(.horizontal, 32)
    }

    // MARK: - Classic Style

    private var classicContent: some View {
        VStack(spacing: 20) {
            // Header
            VStack(spacing: 8) {
                Text("Import Persona")
                    .font(.title2.bold())
                Text("Choose what you'd like to import")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 4)

            // Options
            VStack(spacing: 12) {
                // Social Media option
                Button {
                    onSelectSocialMedia()
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.title2)
                            .foregroundColor(.blue)
                            .frame(width: 44, height: 44)
                            .background(Color.blue.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Social Media")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("WhatsApp, Instagram, Facebook exports")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundColor(.secondary)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                // Book option
                Button {
                    onSelectBook()
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "book.fill")
                            .font(.title2)
                            .foregroundColor(.orange)
                            .frame(width: 44, height: 44)
                            .background(Color.orange.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Book / Text Files")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("Markdown (.md) and text (.txt) files")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundColor(.secondary)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                // LocalVoice Package option
                if let onSelectLocalVoicePackage {
                    Button {
                        onSelectLocalVoicePackage()
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "shippingbox.fill")
                                .font(.title2)
                                .foregroundColor(.purple)
                                .frame(width: 44, height: 44)
                                .background(Color.purple.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("LocalVoice Package")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text("Import exported .localvoice persona")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Cancel button
            Button {
                onCancel()
            } label: {
                Text("Cancel")
                    .font(.body)
                    .foregroundColor(.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(radius: 20)
        .padding(.horizontal, 32)
    }
}
