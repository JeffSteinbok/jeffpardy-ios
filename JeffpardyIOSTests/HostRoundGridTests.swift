import SwiftUI
import XCTest
@testable import JeffpardyIOS

@MainActor
final class HostRoundGridTests: XCTestCase {
    /// Content width on the narrowest supported iPhone (375pt) minus the host display's
    /// 24pt padding on each side.
    private let contentWidth: CGFloat = 327

    /// Vertical space the grid gets on that phone: the safe area minus the nav bar, the
    /// connection header, and the surrounding padding.
    private let availableHeight: CGFloat = 560

    private func round(categoryCount: Int, comment: String?) -> HostGameRound {
        HostGameRound(
            id: 0,
            categories: (0..<categoryCount).map { index in
                HostCategory(
                    title: "POTENT POTABLES \(index + 1)",
                    comment: comment,
                    airDate: "2004-03-15"
                )
            }
        )
    }

    private func renderedHeight(for round: HostGameRound) throws -> CGFloat {
        let renderer = ImageRenderer(
            content: HostRoundGrid(round: round)
                .frame(width: contentWidth)
        )
        let size = try XCTUnwrap(renderer.uiImage?.size)
        return size.height
    }

    func testSixCategoryRoundFitsWithoutScrolling() throws {
        let height = try renderedHeight(for: round(categoryCount: 6, comment: nil))

        XCTAssertLessThan(
            height,
            availableHeight,
            "A six-category round should fit on a phone without scrolling."
        )
    }

    func testSixCategoryRoundWithCommentsFitsWithoutScrolling() throws {
        let height = try renderedHeight(
            for: round(
                categoryCount: 6,
                comment: "Answers must name the beverage in the form of a question."
            )
        )

        XCTAssertLessThan(
            height,
            availableHeight,
            "Category comments should not push a six-category round off the screen."
        )
    }
}

@MainActor
final class HostReadingLayoutTests: XCTestCase {
    func testLongClueAndResponseCanScrollIndependently() throws {
        for size in [CGSize(width: 327, height: 400), CGSize(width: 680, height: 130)] {
            let reading = HostReadingLayout {
                Text(String(repeating: "Long clue ", count: 150))
            } answer: {
                Text(String(repeating: "Long answer ", count: 150))
            }
            .dynamicTypeSize(.accessibility3)

            let controller = UIHostingController(rootView: reading)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIViewController()
            window.isHidden = false
            defer { window.isHidden = true }
            let parent = try XCTUnwrap(window.rootViewController)
            parent.addChild(controller)
            let view = try XCTUnwrap(controller.view)
            parent.view.addSubview(view)
            controller.didMove(toParent: parent)
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutIfNeeded()
            let panels = scrollViews(in: view)
            XCTAssertEqual(panels.count, 2)
            let clue = try XCTUnwrap(panels.first)
            let answer = try XCTUnwrap(panels.last)
            for panel in panels {
                XCTAssertGreaterThan(panel.bounds.height, 0)
                XCTAssertGreaterThan(panel.contentSize.height, panel.bounds.height)
                XCTAssertTrue(view.bounds.contains(panel.convert(panel.bounds, to: view)))
            }
            let initialAnswer = answer.convert(answer.bounds, to: view)
            let initialOffset = answer.contentOffset
            clue.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
            XCTAssertEqual(clue.contentOffset.y, 100)
            XCTAssertEqual(answer.convert(answer.bounds, to: view), initialAnswer)
            XCTAssertEqual(answer.contentOffset, initialOffset)
            answer.setContentOffset(CGPoint(x: 0, y: 120), animated: false)
            XCTAssertEqual(answer.contentOffset.y, 120)
            XCTAssertEqual(clue.contentOffset.y, 100)
        }
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        if let scroll = view as? UIScrollView { return [scroll] }
        return view.subviews.flatMap { scrollViews(in: $0) }
    }
}
