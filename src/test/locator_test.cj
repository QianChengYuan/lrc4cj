// 二分定位器单元测试。
// 设计方案第 8 节：边界（0、首行前、末行后、正好命中）+ 单调性。
package lrc4cj.test

import lrc4cj.sync.*

@Test
class LocatorTests {
    // 空数组 → None
    @TestCase
    func emptyArray() {
        match (locateIndex(Array<Int64>(), 100)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 首行前 → None
    @TestCase
    func beforeFirst() {
        let starts = [Int64(1000), 2000, 3000, 5000]
        match (locateIndex(starts, 500)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 正好命中首行
    @TestCase
    func exactFirst() {
        let starts = [Int64(1000), 2000, 3000, 5000]
        match (locateIndex(starts, 1000)) {
            case Some(i) => @Expect(i, 0)
            case None => @Assert(false)
        }
    }

    // 命中中间（落在两行之间，返回前一行索引）
    @TestCase
    func betweenLines() {
        let starts = [Int64(1000), 2000, 3000, 5000]
        match (locateIndex(starts, 2500)) {
            case Some(i) => @Expect(i, 1)
            case None => @Assert(false)
        }
    }

    // 末行之后
    @TestCase
    func afterLast() {
        let starts = [Int64(1000), 2000, 3000, 5000]
        match (locateIndex(starts, 9999)) {
            case Some(i) => @Expect(i, 3)
            case None => @Assert(false)
        }
    }

    // 单调性：时间递增，索引不回退
    @TestCase
    func monotonic() {
        let starts = [Int64(1000), 2000, 3000]
        var prev = Int64(-1)
        for (t in 0..4000) {
            match (locateIndex(starts, t)) {
                case Some(i) =>
                    if (i < prev) {
                        @Assert(false)
                    }
                    prev = i
                case None => @Assert(true)
            }
        }
        @Assert(true)
    }
}
