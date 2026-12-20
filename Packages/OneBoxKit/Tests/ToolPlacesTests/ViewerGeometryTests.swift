import CoreGraphics
import Testing

@testable import ToolPlaces

struct ViewerGeometryTests {
    private let screen = CGSize(width: 393, height: 852)

    @Test("松手速度按剩余距离归一化成弹簧初速度，手指还往下时初速度朝目标的反方向")
    func releaseVelocityKeepsDirection() {
        let draggingDown = ViewerGeometry.releaseVelocity(fingerVelocity: 1040, from: 560, to: 300)
        #expect(abs(draggingDown + 4) < 0.0001, "往下的手指速度与目标方向相反：\(draggingDown)")
        let movingToTarget = ViewerGeometry.releaseVelocity(fingerVelocity: 520, from: 300, to: 560)
        #expect(abs(movingToTarget - 2) < 0.0001)
    }

    @Test("手指没在动，或者目标就在当前处时不给初速度")
    func releaseVelocityStill() {
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 0, from: 560, to: 300) == 0)
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 1000, from: 300, to: 300.4) == 0)
    }

    @Test("特别快的甩动把归一化初速度封顶，免得飞出屏幕")
    func releaseVelocityClamps() {
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 10000, from: 560, to: 300) == -6)
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 10000, from: 300, to: 560) == 6)
    }

    @Test("往下拖的背景变淡按 320 点封顶，往上拖不改变背景")
    func dismissFraction() {
        #expect(ViewerGeometry.dismissFraction(for: 160) == 0.5)
        #expect(ViewerGeometry.dismissFraction(for: 500) == 1)
        #expect(ViewerGeometry.dismissFraction(for: -40) == 0)
    }

    // MARK: 页的位置

    @Test("照片完整放进屏幕并居中：竖图贴满宽度，特别瘦长的贴满高度")
    func fitCentersTheWholePhoto() {
        #expect(
            ViewerGeometry.fit(aspect: 0.75, in: screen) == CGRect(x: 0, y: 164, width: 393, height: 524))
        let tall = ViewerGeometry.fit(aspect: 0.4, in: screen)
        #expect(tall.height == 852 && abs(tall.width - 340.8) < 0.001 && abs(tall.midX - 196.5) < 0.001)
    }

    @Test("静止时当前页居中，邻页按屏宽加空隙排在两侧")
    func restRectLaysPagesOutSideBySide() {
        let fit = ViewerGeometry.fit(aspect: 0.75, in: screen)
        #expect(ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: 0, lifted: false) == fit)
        let next = ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: 1, lifted: false)
        #expect(next.minX == fit.minX + 393 + ViewerGeometry.pageGap)
        #expect(next.minY == fit.minY && next.size == fit.size)
        let previous = ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: -1, lifted: false)
        #expect(previous.minX == fit.minX - 393 - ViewerGeometry.pageGap)
    }

    @Test("信息卡片弹出时只有当前页缩到 86% 并上抬屏高的 10%，邻页不动")
    func restRectLiftsOnlyTheCurrentPage() {
        let fit = ViewerGeometry.fit(aspect: 0.75, in: screen)
        let lifted = ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: 0, lifted: true)
        #expect(abs(lifted.width - fit.width * 0.86) < 0.001 && abs(lifted.height - fit.height * 0.86) < 0.001)
        #expect(abs(lifted.midX - fit.midX) < 0.001)
        #expect(abs(lifted.midY - (fit.midY - 85.2)) < 0.001)
        let neighbour = ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: 1, lifted: true)
        #expect(neighbour == ViewerGeometry.restRect(aspect: 0.75, in: screen, offset: 1, lifted: false))
    }

    @Test("同时摆在场上的页只有当前页与前后各一张，两头收窄")
    func pageWindowKeepsNeighboursOnly() {
        #expect(ViewerGeometry.pageWindow(around: 2, count: 5) == 1...3)
        #expect(ViewerGeometry.pageWindow(around: 0, count: 5) == 0...1)
        #expect(ViewerGeometry.pageWindow(around: 4, count: 5) == 3...4)
        #expect(ViewerGeometry.pageWindow(around: 0, count: 1) == 0...0)
    }

    // MARK: 飞行的起点与终点

    @Test("网格里那一格不在屏幕上（滚走了、没有记录、尺寸为空）就当没有来源")
    func flightSourceMustBeOnScreen() {
        let onScreen = CGRect(x: 10, y: 200, width: 120, height: 120)
        #expect(ViewerGeometry.flightSource(onScreen, in: screen) == onScreen)
        #expect(ViewerGeometry.flightSource(nil, in: screen) == nil)
        #expect(ViewerGeometry.flightSource(CGRect(x: 10, y: 2000, width: 120, height: 120), in: screen) == nil)
        #expect(ViewerGeometry.flightSource(CGRect(x: 10, y: 200, width: 0, height: 0), in: screen) == nil)
        // 露出一半的格子照样可以飞：用户看得到它。
        let half = CGRect(x: 10, y: 800, width: 120, height: 120)
        #expect(ViewerGeometry.flightSource(half, in: screen) == half)
    }

    @Test("没有来源时大图从自己缩小到 60% 的位置出发、也飞回那里")
    func flightAnchorFallsBackToShrunkPhoto() {
        let fit = ViewerGeometry.fit(aspect: 0.75, in: screen)
        let source = CGRect(x: 10, y: 200, width: 120, height: 120)
        #expect(ViewerGeometry.flightAnchor(source: source, fit: fit) == source)
        #expect(ViewerGeometry.flightAnchor(source: nil, fit: fit) == fit.scaled(0.6))
    }

    // MARK: 拖动

    @Test("下拖：大图 1:1 跟手并缩小，背景变淡，控件淡得快五倍")
    func dragPoseFollowsFingerDownward() {
        let base = CGRect(x: 0, y: 164, width: 393, height: 524)
        let pose = ViewerGeometry.dragPose(from: base, translation: CGSize(width: 10, height: 160))
        #expect(abs(pose.rect.midX - (base.midX + 10)) < 0.001)
        #expect(abs(pose.rect.midY - (base.midY + 160)) < 0.001)
        #expect(abs(pose.rect.width - 393 * 0.85) < 0.001 && abs(pose.rect.height - 524 * 0.85) < 0.001)
        #expect(abs(pose.backdropAlpha - 0.5) < 0.001)
        #expect(pose.chromeAlpha == 0)
    }

    @Test("拖得不远时控件只淡了一部分：拖 32 点背景淡 10%、控件淡一半")
    func dragPoseFadesChromeFasterThanBackdrop() {
        let base = CGRect(x: 0, y: 164, width: 393, height: 524)
        let pose = ViewerGeometry.dragPose(from: base, translation: CGSize(width: 0, height: 32))
        #expect(abs(pose.backdropAlpha - 0.9) < 0.001)
        #expect(abs(pose.chromeAlpha - 0.5) < 0.001)
    }

    @Test("上拖：不缩小、不变淡，位移只有手指的 0.35")
    func dragPoseUpwardIsDamped() {
        let base = CGRect(x: 0, y: 164, width: 393, height: 524)
        let pose = ViewerGeometry.dragPose(from: base, translation: CGSize(width: 0, height: -100))
        #expect(pose.rect.size == base.size)
        #expect(abs(pose.rect.midY - (base.midY - 35)) < 0.001)
        #expect(pose.backdropAlpha == 1 && pose.chromeAlpha == 1)
    }

    @Test("没动时拖动的姿态就是出发时的样子")
    func dragPoseAtRestIsTheBase() {
        let base = CGRect(x: 12, y: 100, width: 200, height: 300)
        let pose = ViewerGeometry.dragPose(from: base, translation: .zero)
        #expect(pose.rect == base && pose.backdropAlpha == 1 && pose.chromeAlpha == 1)
    }

    @Test("预测的落点按手指速度再滑约半秒（UIScrollView 正常减速的总滑行时长）")
    func projectedTranslationCoastsHalfASecond() {
        #expect(abs(ViewerGeometry.projectedTranslation(40, velocity: 1000) - 539) < 0.001)
        #expect(ViewerGeometry.projectedTranslation(-20, velocity: 0) == -20)
    }

    @Test("一次拖动只认一个方向：先挪够 8 点，再看哪个方向的位移大")
    func lockedAxisNeedsEnoughMovement() {
        #expect(ViewerGeometry.lockedAxis(for: CGSize(width: 3, height: 4)) == nil)
        #expect(ViewerGeometry.lockedAxis(for: CGSize(width: 12, height: 3)) == .horizontal)
        #expect(ViewerGeometry.lockedAxis(for: CGSize(width: -4, height: 11)) == .vertical)
        #expect(ViewerGeometry.lockedAxis(for: CGSize(width: -9, height: 9)) == .vertical)
    }

    // MARK: 竖向松手

    @Test("往下拖过 130 点，或甩得够快，松手就关闭；慢慢拖不到 130 点会弹回")
    func verticalOutcomeCloses() {
        #expect(ViewerGeometry.verticalOutcome(translation: 131, velocity: 0) == .close)
        #expect(ViewerGeometry.verticalOutcome(translation: 40, velocity: 1000) == .close)
        #expect(ViewerGeometry.verticalOutcome(translation: 100, velocity: 0) == .snapBack)
        #expect(ViewerGeometry.verticalOutcome(translation: 0, velocity: 0) == .snapBack)
    }

    @Test("往上拖过 60 点，或往上甩得够快，松手弹出信息")
    func verticalOutcomeShowsInfo() {
        #expect(ViewerGeometry.verticalOutcome(translation: -61, velocity: 0) == .showInfo)
        #expect(ViewerGeometry.verticalOutcome(translation: -20, velocity: -600) == .showInfo)
        #expect(ViewerGeometry.verticalOutcome(translation: -40, velocity: 0) == .snapBack)
    }

    @Test("停在起点下方时往上甩不算弹信息，停在起点上方时往下甩也不算关闭")
    func verticalOutcomeNeedsTheRightSideOfTheOrigin() {
        #expect(ViewerGeometry.verticalOutcome(translation: 20, velocity: -2000) == .snapBack)
        #expect(ViewerGeometry.verticalOutcome(translation: -20, velocity: 2000) == .snapBack)
    }

    @Test("播放器只看往下拖关闭：往上拖或往上甩都不算关闭")
    func dismissesOnlyCountsDownwardDrags() {
        #expect(ViewerGeometry.dismisses(translation: 131, velocity: 0))
        #expect(ViewerGeometry.dismisses(translation: 40, velocity: 1000))
        #expect(!ViewerGeometry.dismisses(translation: 100, velocity: 0))
        #expect(!ViewerGeometry.dismisses(translation: -131, velocity: 0))
        #expect(!ViewerGeometry.dismisses(translation: 20, velocity: -2000))
        #expect(!ViewerGeometry.dismisses(translation: -20, velocity: 2000))
    }

    // MARK: 横向松手

    @Test("横向：拖过四分之一页宽、或预测落点过半页宽才翻页")
    func horizontalOutcomeTurnsThePage() {
        func outcome(_ translation: CGFloat, _ velocity: CGFloat = 0) -> ViewerGeometry.HorizontalOutcome {
            ViewerGeometry.horizontalOutcome(
                translation: translation, velocity: velocity, width: 393, hasPrevious: true, hasNext: true)
        }
        #expect(outcome(-100) == .next)
        #expect(outcome(100) == .previous)
        #expect(outcome(-90) == .stay)
        #expect(outcome(-30, -900) == .next)
        #expect(outcome(30, 900) == .previous)
        #expect(outcome(0) == .stay)
    }

    @Test("第一张不能再往前翻，最后一张不能再往后翻")
    func horizontalOutcomeStopsAtTheEnds() {
        #expect(
            ViewerGeometry.horizontalOutcome(
                translation: -300, velocity: -2000, width: 393, hasPrevious: true, hasNext: false) == .stay)
        #expect(
            ViewerGeometry.horizontalOutcome(
                translation: 300, velocity: 2000, width: 393, hasPrevious: false, hasNext: true) == .stay)
    }

    @Test("第一张再往右、最后一张再往左拖有 0.35 的阻尼，中间不打折")
    func pagerShiftRubberBands() {
        #expect(abs(ViewerGeometry.pagerShift(for: 100, atFirst: true, atLast: false) - 35) < 0.0001)
        #expect(abs(ViewerGeometry.pagerShift(for: -100, atFirst: false, atLast: true) + 35) < 0.0001)
        #expect(ViewerGeometry.pagerShift(for: -100, atFirst: true, atLast: false) == -100)
        #expect(ViewerGeometry.pagerShift(for: 100, atFirst: false, atLast: true) == 100)
        #expect(ViewerGeometry.pagerShift(for: 100, atFirst: false, atLast: false) == 100)
    }

    // MARK: 节奏

    @Test("节奏按系统「照片」的录屏对过，改动前要重新对")
    func timingIsPinned() {
        #expect(ViewerTiming.open == ViewerTiming.Spring(duration: 0.26, bounce: 0))
        #expect(ViewerTiming.close == ViewerTiming.Spring(duration: 0.24, bounce: 0))
        #expect(ViewerTiming.snapBack == ViewerTiming.Spring(duration: 0.28, bounce: 0))
        #expect(ViewerTiming.paging == ViewerTiming.Spring(duration: 0.38, bounce: 0.1))
        #expect(ViewerTiming.lift == ViewerTiming.Spring(duration: 0.34, bounce: 0.1))
        #expect(ViewerTiming.jump == ViewerTiming.Spring(duration: 0.3, bounce: 0))
        #expect(ViewerTiming.fadeDuration == 0.18)
    }
}
