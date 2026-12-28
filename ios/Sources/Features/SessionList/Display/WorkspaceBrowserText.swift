import Foundation

/// 新建工作空间目录浏览器的用户可见状态：创建结果优先于浏览失败、截断和当前路径提示。
/// 只把现有 state 值折成文案 / 是否收口，不读网络、不改流程。
enum WorkspaceBrowserText {
    struct Status: Equatable {
        let text: String
        /// true 时用 danger 色；文字已经说明了原因，颜色不单独承担语义。
        let isFailure: Bool
    }

    static func hasOutcome(_ creation: WorkspaceCreation?) -> Bool {
        switch creation {
        case .some(.created), .some(.alreadyExists): return true
        default: return false
        }
    }

    static func status(creation: WorkspaceCreation?,
                       browseFailure: String?,
                       truncated: Bool,
                       path: String) -> Status {
        if let creation {
            switch creation {
            case .created:
                return Status(text: "建好了。关掉这里就能在列表里看到它。", isFailure: false)
            case .alreadyExists:
                return Status(text: "这个工作空间已经有了，不用再建一次。", isFailure: false)
            case .failed(let reason):
                return Status(text: reason, isFailure: true)
            }
        }
        if let browseFailure {
            return Status(text: browseFailure, isFailure: true)
        }
        if truncated {
            return Status(text: "这一层的子目录太多，只列出了前面一部分。", isFailure: false)
        }
        return Status(text: "在这个目录下新建工作空间：\(path)", isFailure: false)
    }
}
