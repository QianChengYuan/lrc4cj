// 测试共享工具：定位 testcase 样本目录、读取样本字节。
//
// 说明：本文件同时承担一个工程约束——cjpm 只会递归扫描"含有 .cj 文件的目录"，
// 因此 src/test 根目录必须有 .cj 文件，src/test/core、src/test/sync 才会被
// 当作源码目录编译。这里放测试公共工具正好一举两得。
package lrc4cj.test

import std.fs.*

// testcase 目录的候选相对路径。
// cjpm test 的工作目录通常是工程根目录，但为兼容从子目录/IDE 运行的场景，
// 逐级向上回退再探测一次。
private let CANDIDATE_DIRS = ["testcase", "../testcase", "../../testcase", "../../../testcase"]

// 定位 testcase 目录。找不到时回退到 "testcase"，由调用方给出明确报错。
public func resolveTestcaseDir(): String {
    for (d in CANDIDATE_DIRS) {
        if (pathExists(d)) {
            return d
        }
    }
    return "testcase"
}

// 拼接样本文件的完整路径
public func fixturePath(name: String): String {
    return Path(resolveTestcaseDir()).join(name).toString()
}

// 样本文件是否存在
public func fixtureExists(name: String): Bool {
    return pathExists(fixturePath(name))
}

// 读取样本文件全部字节
public func readFixtureBytes(name: String): Array<UInt8> {
    return File.readFrom(Path(fixturePath(name)))
}

// 路径存在性探测：任何异常（权限、非法路径）一律视为不存在
func pathExists(p: String): Bool {
    try {
        return exists(Path(p))
    } catch (_) {
        return false
    }
}
