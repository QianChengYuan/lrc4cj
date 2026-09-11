// 时间解析单元测试。
// 设计方案第 8 节：厘秒/毫秒归一化是 LRC 解析最经典的 bug，必须锁死。
package lrc4cj.test

import lrc4cj.core.*

@Test
class TimestampTests {
    // [00:12.46] → 12460（两位小数 = 厘秒，×10）
    @TestCase
    func parseTwoDigitFrac() {
        match (parseTimestamp("00:12.46")) {
            case Some(v) => @Expect(v, 12460)
            case None => @Assert(false)
        }
    }

    // [00:12.460] → 12460（三位小数 = 毫秒，×1，与两位等价）
    @TestCase
    func parseThreeDigitFrac() {
        match (parseTimestamp("00:12.460")) {
            case Some(v) => @Expect(v, 12460)
            case None => @Assert(false)
        }
    }

    // [00:12:46] → 12460（冒号分隔变体）
    @TestCase
    func parseColonSeparator() {
        match (parseTimestamp("00:12:46")) {
            case Some(v) => @Expect(v, 12460)
            case None => @Assert(false)
        }
    }

    // [01:00.00] → 60000
    @TestCase
    func parseOneMinute() {
        match (parseTimestamp("01:00.00")) {
            case Some(v) => @Expect(v, 60000)
            case None => @Assert(false)
        }
    }

    // [99:59.99] → 5999990（不溢出）
    @TestCase
    func parseLargeMinute() {
        match (parseTimestamp("99:59.99")) {
            case Some(v) => @Expect(v, 5999990)
            case None => @Assert(false)
        }
    }

    // 非法输入 → None
    @TestCase
    func parseInvalid() {
        match (parseTimestamp("xx:yy.zz")) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 毫秒 → LRC 时间字符串往返
    @TestCase
    func formatLrcTimeBasic() {
        @Expect(formatLrcTime(12460), "00:12.46")
        @Expect(formatLrcTime(60000), "01:00.00")
    }

    // 毫秒 → SRT 时间字符串
    @TestCase
    func formatSrtTimeBasic() {
        @Expect(formatSrtTime(12460), "00:00:12,460")
        @Expect(formatSrtTime(3600000), "01:00:00,000")
    }

    // 负值截断为 0
    @TestCase
    func formatNegative() {
        @Expect(formatLrcTime(-100), "00:00.00")
        @Expect(formatSrtTime(-100), "00:00:00,000")
    }

    // SRT 时间解析
    @TestCase
    func parseSrtTimeBasic() {
        match (parseSrtTime("00:00:12,460")) {
            case Some(v) => @Expect(v, 12460)
            case None => @Assert(false)
        }
        match (parseSrtTime("01:02:03,500")) {
            case Some(v) => @Expect(v, 3723500)
            case None => @Assert(false)
        }
    }

    // 容错：无小数部分的时间标签 [00:12] → 12000
    @TestCase
    func parseNoFraction() {
        match (parseTimestamp("00:12")) {
            case Some(v) => @Expect(v, 12000)
            case None => @Assert(false)
        }
    }

    // 容错：无小数部分，分钟不为 0
    @TestCase
    func parseNoFractionWithMinutes() {
        match (parseTimestamp("01:30")) {
            case Some(v) => @Expect(v, 90000)
            case None => @Assert(false)
        }
    }

    // 容错：负时间截断为 0
    @TestCase
    func parseNegativeTimestampClamped() {
        match (parseTimestamp("-00:01.00")) {
            case Some(v) => @Expect(v, 0)
            case None => @Assert(false)
        }
    }
}
