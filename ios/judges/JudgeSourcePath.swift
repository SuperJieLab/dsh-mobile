import Darwin
import Foundation

/// 判据源文件定位：把 `/tmp/...` 这类经符号链接传入的路径规范成真实路径，
/// 与 `FileManager` 枚举到的路径同形；仓库内普通路径保持不变。
func judgeSourceURL(_ filePath: String) -> URL {
    if let resolved = realpath(filePath, nil) {
        defer { free(resolved) }
        return URL(fileURLWithPath: String(cString: resolved))
    }
    return URL(fileURLWithPath: filePath)
}
