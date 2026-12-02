import SwiftUI
import PDFKit

struct AdvicePDFView: View {
    @EnvironmentObject private var store: NasihatStore
    let book: AdviceBook
    let page: Int
    var body: some View {
        PDFReader(url: store.localPDF(book), page: page)
            .menuHeader(book.title)
    }
}

private struct PDFReader: UIViewControllerRepresentable {
    let url: URL
    let page: Int
    func makeUIViewController(context: Context) -> AdvicePDFController {
        AdvicePDFController(url: url, page: page)
    }
    func updateUIViewController(_ controller: AdvicePDFController, context: Context) {}
}

private final class AdvicePDFController: UIViewController {
    private let url: URL
    private let page: Int
    private var positioned = false

    init(url: URL, page: Int) {
        self.url = url
        self.page = page
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("Use init(url:page:)") }

    override func loadView() {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else {
            let container = UIView()
            container.backgroundColor = UIColor(Palette.paper)
            let message = UILabel()
            message.text = "Kitob faylini ochib bo‘lmadi. Manbalar bo‘limidan kitobni qayta yuklab oling."
            message.textColor = .secondaryLabel
            message.font = .preferredFont(forTextStyle: .body)
            message.adjustsFontForContentSizeCategory = true
            message.numberOfLines = 0
            message.textAlignment = .center
            message.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(message)
            NSLayoutConstraint.activate([
                message.leadingAnchor.constraint(equalTo: container.layoutMarginsGuide.leadingAnchor),
                message.trailingAnchor.constraint(equalTo: container.layoutMarginsGuide.trailingAnchor),
                message.centerYAnchor.constraint(equalTo: container.safeAreaLayoutGuide.centerYAnchor)
            ])
            self.view = container
            return
        }
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        self.view = view
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !positioned, let pdf = view as? PDFView,
              let destination = pdf.document?.page(at: page - 1) else { return }
        // PDFKit resets an early destination while its first layout is calculated.
        pdf.go(to: destination)
        positioned = true
    }
}
