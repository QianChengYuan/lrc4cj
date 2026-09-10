// 二分查找定位器：在升序时间戳数组中定位当前播放行。
// 设计方案第 5 节：lines 保证按 start 升序，locator 用二分查找，
// 这是播放器每秒调用数十次的热路径，不能用线性扫描。
package lrc4cj.sync

// 在升序时间戳数组 `starts` 中，返回最后一个满足 `starts[i] <= timeMs` 的索引。
//
// 返回值：
// - `Some(i)`：i 为所求索引（0 <= i < starts.size）
// - `None`：数组为空，或 `timeMs` 早于首个时间戳（尚未到第一行）
//
// 时间复杂度 O(log n)。要求 `starts` 已按升序排列（由调用方保证）。
public func locateIndex(starts: Array<Int64>, timeMs: Int64): ?Int64 {
    let n = starts.size
    if (n == 0) {
        return None
    }
    if (timeMs < starts[0]) {
        return None
    }
    // 二分上界：在 [0, n-1] 中找最后一个 <= timeMs 的位置
    var low = Int64(0)
    var high = n - 1
    while (low < high) {
        // 取右中点，避免 low == high - 1 时死循环
        let mid = low + (high - low + 1) / 2
        if (starts[mid] <= timeMs) {
            low = mid
        } else {
            high = mid - 1
        }
    }
    return Some(low)
}
