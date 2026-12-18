import Foundation

struct RelaxStep: Identifiable, Hashable {
    var id = UUID()
    var title: String
    /// 文字讲解：怎么做、注意什么
    var detail: String
    var seconds: Int
}

struct RelaxCourse: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var area: String
    var emoji: String
    /// 整段放松的要点提示
    var tips: [String]
    var steps: [RelaxStep]

    var totalSeconds: Int {
        steps.reduce(0) { $0 + $1.seconds }
    }
}

/// 内置的放松拉伸图文讲解课程（不用视频，跟着文字讲解 + 倒计时做）。
enum RelaxLibrary {
    static let courses: [RelaxCourse] = [
        RelaxCourse(
            id: "neck",
            title: "颈肩放松",
            subtitle: "久坐、看手机后的 1 分钟放松",
            area: "肩颈",
            emoji: "🧘",
            tips: [
                "动作放慢，幅度以不痛为准",
                "全程保持呼吸，不要憋气",
                "出现刺痛、麻木或头晕立即停止"
            ],
            steps: [
                RelaxStep(
                    title: "颈部左右侧屈",
                    detail: "坐直或站直，肩膀自然下沉。头慢慢倒向一侧，直到颈侧有轻微拉伸感，保持 15 秒左右再换边。全程用鼻子缓慢呼吸，不要用手扳头，也不要耸肩。",
                    seconds: 20
                ),
                RelaxStep(
                    title: "耸肩绕肩",
                    detail: "双肩同时向上耸起，靠近耳朵，停 2 秒后向后画圈落下。重复 8～10 次，动作要慢；肩膀放松下沉后再开始下一次。",
                    seconds: 20
                ),
                RelaxStep(
                    title: "深呼吸收尾",
                    detail: "吸气时双臂轻轻上举，呼气时肩膀自然落下。做 3～4 次深呼吸，感受颈肩逐渐松开。",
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
            tips: [
                "避免弹震式拉伸，动作缓慢可控",
                "左右两侧时间尽量一致",
                "有旧伤的部位请先咨询医生"
            ],
            steps: [
                RelaxStep(
                    title: "手臂上举",
                    detail: "双脚与肩同宽，双手十指交扣向上举过头顶，掌心朝上，身体向上拉长。保持均匀呼吸，别憋气；肩膀尽量远离耳朵。",
                    seconds: 20
                ),
                RelaxStep(
                    title: "侧腰拉伸",
                    detail: "一手叉腰，另一只手向侧上方延伸，身体向对侧慢慢弯，感受侧腰被拉长。左右各保持约 10 秒，幅度以不痛为准，不要前后晃动。",
                    seconds: 20
                ),
                RelaxStep(
                    title: "腿部后侧拉伸",
                    detail: "一脚向前伸直、脚跟落地，身体缓慢向前倾，背部保持平直，感受大腿后侧拉伸。两边各做约 10 秒，不要弹震，膝盖不要锁死。",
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
            tips: [
                "坐在垫子或瑜伽垫上更舒适",
                "拉伸感明显即可，不要追求疼痛",
                "起身时动作放慢，避免头晕"
            ],
            steps: [
                RelaxStep(
                    title: "坐姿腿部拉伸",
                    detail: "坐在地面或垫子上，一腿向前伸直，另一腿自然弯曲。背部挺直，从髋部向前倾，直到大腿后侧有拉伸感，保持呼吸，不要弓背硬压。",
                    seconds: 25
                ),
                RelaxStep(
                    title: "髋部放松",
                    detail: "换另一侧重复；也可以屈膝把脚掌相对，双膝自然向两侧打开，双手轻放在膝盖或大腿上，让髋部慢慢放松，保持深呼吸。",
                    seconds: 25
                ),
                RelaxStep(
                    title: "背部延展",
                    detail: "双手向前伸，额头轻靠手臂或地面，背部放平，让下背和腰部放松。感受呼吸带动背部起伏，肩膀不要耸起。",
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
            tips: [
                "鼻吸嘴呼，节奏匀慢",
                "不憋气，不过度用力",
                "结束后先坐一会儿再站起来"
            ],
            steps: [
                RelaxStep(
                    title: "缓慢吸气",
                    detail: "用鼻子慢慢吸气约 4 秒，感受腹部鼓起、肋骨向两侧扩张，肩膀不要耸起。",
                    seconds: 15
                ),
                RelaxStep(
                    title: "缓慢呼气",
                    detail: "用嘴慢慢呼气约 6 秒，把气吐尽，肩膀自然下沉。可以心里数拍，保持节奏平稳。",
                    seconds: 15
                ),
                RelaxStep(
                    title: "静坐收心",
                    detail: "闭眼或垂目，恢复自然呼吸，感受心跳和呼吸慢慢平稳。先静坐一小会儿再起身，避免突然站起头晕。",
                    seconds: 15
                )
            ]
        )
    ]

    static func course(id: String) -> RelaxCourse? {
        courses.first { $0.id == id }
    }
}
