import Foundation

struct RelaxStep: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var detail: String
    var seconds: Int
}

struct RelaxCourse: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var area: String
    var emoji: String
    var fileName: String
    var steps: [RelaxStep]

    var totalSeconds: Int {
        steps.reduce(0) { $0 + $1.seconds }
    }
}

/// 内置的放松拉伸跟练课程。
/// 视频素材来自 Mixkit（Free License），已打包在 StepMark/Resources 下，可离线播放。
enum RelaxLibrary {
    static let courses: [RelaxCourse] = [
        RelaxCourse(
            id: "neck",
            title: "颈肩放松",
            subtitle: "久坐、看手机后的 1 分钟放松",
            area: "肩颈",
            emoji: "🧘",
            fileName: "relax_neck",
            steps: [
                RelaxStep(
                    title: "颈部左右侧屈",
                    detail: "头慢慢倒向一侧，肩膀下沉，保持呼吸，不要用手扳头",
                    seconds: 20
                ),
                RelaxStep(
                    title: "耸肩绕肩",
                    detail: "双肩向上耸起再向后绕圈，动作慢一点",
                    seconds: 20
                ),
                RelaxStep(
                    title: "深呼吸收尾",
                    detail: "吸气抬手，呼气放松肩膀",
                    seconds: 10
                )
            ]
        ),
        RelaxCourse(
            id: "fullbody",
            title: "全身拉伸",
            subtitle: "跑后全身舒展，唤醒身体",
            area: "全身",
            emoji: "🤸",
            fileName: "relax_fullbody",
            steps: [
                RelaxStep(
                    title: "手臂上举",
                    detail: "双手向上伸展，身体拉长，保持均匀呼吸",
                    seconds: 20
                ),
                RelaxStep(
                    title: "侧腰拉伸",
                    detail: "一手叉腰，另一手向侧上方延伸，左右交换",
                    seconds: 20
                ),
                RelaxStep(
                    title: "腿部后侧拉伸",
                    detail: "腿伸直，身体缓慢前倾，感受大腿后侧",
                    seconds: 20
                )
            ]
        ),
        RelaxCourse(
            id: "floor",
            title: "跑后放松",
            subtitle: "地面拉伸，重点放松腿部和髋部",
            area: "腿部 · 髋部",
            emoji: "🧎",
            fileName: "relax_floor",
            steps: [
                RelaxStep(
                    title: "坐姿腿部拉伸",
                    detail: "坐直，一腿向前伸直，身体缓慢前倾",
                    seconds: 25
                ),
                RelaxStep(
                    title: "髋部放松",
                    detail: "换边，屈膝放松髋部，保持呼吸",
                    seconds: 25
                ),
                RelaxStep(
                    title: "背部延展",
                    detail: "双手前伸，背部放平，放松下背",
                    seconds: 20
                )
            ]
        ),
        RelaxCourse(
            id: "calm",
            title: "呼吸收尾",
            subtitle: "运动后的 45 秒静心收尾",
            area: "呼吸",
            emoji: "🌿",
            fileName: "relax_calm",
            steps: [
                RelaxStep(
                    title: "缓慢吸气",
                    detail: "用鼻子慢慢吸气，感受腹部鼓起",
                    seconds: 15
                ),
                RelaxStep(
                    title: "缓慢呼气",
                    detail: "用嘴慢慢呼气，肩膀放松",
                    seconds: 15
                ),
                RelaxStep(
                    title: "静坐收心",
                    detail: "闭眼或垂目，感受呼吸恢复平稳",
                    seconds: 15
                )
            ]
        )
    ]

    static func course(id: String) -> RelaxCourse? {
        courses.first { $0.id == id }
    }
}
