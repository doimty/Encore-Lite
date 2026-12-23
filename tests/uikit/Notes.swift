import UIKit

@objc(EncoreNotesController) final class NotesController: UIViewController {
    let note = UITextView()
    @objc func appendLine() {
        note.text.append("\nSaved")
        note.stopScrollingAndZooming()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        note.inlinePredictionType = .no
        note.text = "UIKit on iOS 16"
        note.keyboardLayoutGuide.usesBottomSafeArea = true
        let button = UIButton(type: .system)
        button.setTitle("Append note", for: .normal)
        button.addTarget(self, action: #selector(appendLine), for: .primaryActionTriggered)
        let stack = UIStackView(arrangedSubviews: [note, button])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = .systemBackground
        view.addSubview(stack)
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: area.trailingAnchor),
            stack.topAnchor.constraint(equalTo: area.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)])
        button.performPrimaryAction()
        let passed = note.text.hasSuffix("Saved") && note.inlinePredictionType == .no && !note.isScrollAnimating
        note.backgroundColor = passed ? .systemGreen : .systemRed
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? (passed ? "PASS" : "FAIL").write(to: dir.appendingPathComponent("Result.txt"), atomically: true, encoding: .utf8)
    }
}
