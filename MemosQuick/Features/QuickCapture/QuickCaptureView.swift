import SwiftUI
import UniformTypeIdentifiers

struct QuickCaptureView: View {
    @EnvironmentObject var viewModel: QuickCaptureViewModel
    @EnvironmentObject var settings: AppSettings

    var onClose: (() -> Void)?

    @State private var isDroppingFile = false
    @State private var showMarkdownPreview = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            scrollArea
            Divider()
            bottomBar
        }
        .background(.regularMaterial)
        .frame(width: 560, height: 460)
        .onChange(of: viewModel.shouldClose) { close in
            if close { onClose?() }
        }
        .alert("Błąd", isPresented: .init(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 10) {
            Image(systemName: "note.text.badge.plus")
                .foregroundStyle(Color.accentColor)
            Text("Nowa notatka")
                .font(.headline)
            Spacer()

            if let success = viewModel.successMessage {
                Label(success, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }

            // Podgląd Markdown
            Button {
                showMarkdownPreview.toggle()
            } label: {
                Image(systemName: showMarkdownPreview ? "pencil" : "eye")
                    .font(.system(size: 13))
            }
            .buttonStyle(.borderless)
            .help(showMarkdownPreview ? "Tryb edycji" : "Podgląd Markdown")

            statusBadge
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(settings.isConfigured ? Color.green : Color.red)
                .frame(width: 6, height: 6)
            Text(settings.isConfigured ? "Połączony" : "Nieskonfigurowany")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Scroll Area

    private var scrollArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {

                // Przypięte tagi
                if !settings.pinnedTags.isEmpty {
                    pinnedTagsSection
                }

                // TextEditor lub podgląd Markdown
                if showMarkdownPreview {
                    markdownPreview
                } else {
                    noteEditor
                }

                // Miniatury załączników
                if !viewModel.attachments.isEmpty {
                    attachmentsGrid
                }

                // Sugerowane tagi od AI
                if !viewModel.suggestedTags.isEmpty || viewModel.isGeneratingTags {
                    tagSuggestionsSection
                }
            }
            .padding(16)
        }
        .onDrop(of: [.image, .fileURL, .png, .jpeg, .tiff],
                isTargeted: $isDroppingFile) { providers in
            handleDrop(providers: providers)
        }
        .overlay {
            if isDroppingFile {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.blue, lineWidth: 2)
                    .background(.blue.opacity(0.05))
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.badge.plus")
                                .font(.largeTitle)
                            Text("Upuść obrazek")
                                .font(.headline)
                        }
                        .foregroundStyle(.blue)
                    }
            }
        }
    }

    private var noteEditor: some View {
        ZStack(alignment: .topLeading) {
            if viewModel.noteText.isEmpty {
                Text("Zacznij pisać notatkę... (obsługiwany Markdown)")
                    .foregroundStyle(.tertiary)
                    .padding(.top, 8)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $viewModel.noteText)
                .frame(minHeight: 120)
                .font(.body)
                .scrollContentBackground(.hidden)
        }
    }

    private var markdownPreview: some View {
        Group {
            if viewModel.noteText.isEmpty {
                Text("Brak treści do podglądu")
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            } else {
                Text(.init(viewModel.noteText))
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                    .textSelection(.enabled)
            }
        }
        .padding(6)
        .background(.background.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var pinnedTagsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Przypięte tagi")
                .font(.caption2)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(settings.pinnedTags, id: \.self) { tag in
                        Button("#\(tag)") {
                            viewModel.insertTag(tag)
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.blue.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private var attachmentsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80, maximum: 120))],
            spacing: 8
        ) {
            ForEach(viewModel.attachments) { attachment in
                AttachmentThumbnailView(
                    attachment: attachment,
                    onRemove: { viewModel.removeAttachment(id: attachment.id) }
                )
            }
        }
    }

    private var tagSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.purple)
                let providerName = settings.aiProvider == "openai" ? "OpenAI" : "Claude AI"
                Text("Sugestie \(providerName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if viewModel.isGeneratingTags {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                }
            }

            FlowLayout(spacing: 6) {
                ForEach(viewModel.suggestedTags, id: \.self) { tag in
                    HStack(spacing: 2) {
                        Button("#\(tag)") {
                            viewModel.insertTag(tag)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.purple)
                        .font(.callout)

                        Button {
                            viewModel.dismissSuggestedTag(tag)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.purple.opacity(0.1))
                    .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack(spacing: 10) {
            // Screenshot
            Button {
                Task {
                    await viewModel.captureScreenshot(
                        hidePanel: { NSApp.windows.first(where: { $0 is QuickCapturePanel })?.orderOut(nil) },
                        showPanel: { NSApp.windows.first(where: { $0 is QuickCapturePanel })?.makeKeyAndOrderFront(nil) }
                    )
                }
            } label: {
                Label("Zrzut", systemImage: "camera.viewfinder")
            }
            .buttonStyle(.borderless)
            .help("Przechwyć zaznaczony fragment ekranu")

            // Wklej ze schowka
            Button {
                viewModel.pasteFromClipboard()
            } label: {
                Label("Wklej", systemImage: "doc.on.clipboard")
            }
            .buttonStyle(.borderless)
            .help("Wklej obrazek ze schowka")

            Spacer()

            // Licznik znaków
            let charCount = viewModel.noteText.count
            if charCount > 0 {
                Text("\(charCount)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if viewModel.isSubmitting {
                ProgressView()
                    .controlSize(.small)
            }

            // Zapisz (⌘Return)
            Button {
                Task { await viewModel.submitNote() }
            } label: {
                Label("Zapisz", systemImage: "paperplane.fill")
                    .fontWeight(.semibold)
            }
            .buttonStyle(.borderedProminent)
            .disabled(
                (viewModel.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                 && viewModel.attachments.isEmpty)
                || viewModel.isSubmitting
            )
            .keyboardShortcut(.return, modifiers: .command)
            .help("Zapisz notatkę do Memos (⌘Return)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Drag & Drop

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadObject(ofClass: NSImage.self) { image, _ in
                    if let image = image as? NSImage {
                        DispatchQueue.main.async {
                            self.viewModel.addAttachment(image)
                        }
                    }
                }
                handled = true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                    if let urlData = data as? Data,
                       let url = URL(dataRepresentation: urlData, relativeTo: nil),
                       let image = NSImage(contentsOf: url) {
                        DispatchQueue.main.async {
                            self.viewModel.addAttachment(image)
                        }
                    }
                }
                handled = true
            }
        }
        return handled
    }
}

// MARK: - Attachment Thumbnail

struct AttachmentThumbnailView: View {
    let attachment: QuickCaptureViewModel.AttachmentItem
    let onRemove: () -> Void

    @State private var isHovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: attachment.image)
                .resizable()
                .scaledToFill()
                .frame(width: 90, height: 70)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if attachment.isUploading {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.black.opacity(0.4))
                        ProgressView()
                            .tint(.white)
                    }
                }

            if isHovering && !attachment.isUploading {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white, .black.opacity(0.7))
                        .font(.system(size: 16))
                }
                .buttonStyle(.borderless)
                .padding(3)
            }
        }
        .onHover { isHovering = $0 }
    }
}

// MARK: - Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.replacingUnspecifiedDimensions().width, subviews: subviews, spacing: spacing)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    struct FlowResult {
        var frames: [CGRect] = []
        var size: CGSize = .zero

        init(in width: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var maxHeight: CGFloat = 0

            for subview in subviews {
                let viewSize = subview.sizeThatFits(.unspecified)
                if x + viewSize.width > width && x > 0 {
                    x = 0
                    y += maxHeight + spacing
                    maxHeight = 0
                }
                frames.append(CGRect(origin: CGPoint(x: x, y: y), size: viewSize))
                x += viewSize.width + spacing
                maxHeight = max(maxHeight, viewSize.height)
            }
            size = CGSize(width: width, height: y + maxHeight)
        }
    }
}
