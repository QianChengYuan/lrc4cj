// 异步解析 API（v0.9.0 新增）。
//
// 仓颉 std.io 的文件读取是同步的，但 M:N 线程模型下 `spawn` 可把阻塞 IO 与 CPU 密集的
// 解析/探测放到独立仓颉线程，调用方通过 `Future<T>` 取结果，避免阻塞主流程。
// 本模块不引入新的 IO 抽象，只是把已有同步解析器包装成异步入口。
//
// 注意：
// - 主线程退出会杀死尚未完成的仓颉线程，调用方应 `get()` / `waitAll()` 等待结果；
// - 子线程中抛出的异常会在 `Future.get()` / `tryGet()` 处重新抛出；
// - 批量并行会同时启动 N 个仓颉线程，超大文件集合应自行分批。
package lrc4cj.async

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.plugin.ParserRegistry

// 异步解析文件：在独立线程中完成格式探测与解析。
// 使用 ParserRegistry 的默认注册项，因此支持全部内置格式与扩展名兜底。
public func parseAsync(path: String): Future<Lyrics> {
    return parseAsyncWith(ParserRegistry(), path)
}

// 异步解析文件（使用调用方提供的注册表）：可用于注入自定义解析器/扩展名。
// 注意：注册表在多个任务间共享，注册行为应事先完成；parse 本身只读。
public func parseAsyncWith(registry: ParserRegistry, path: String): Future<Lyrics> {
    return spawn { =>
        registry.parse(path)
    }
}

// 异步解析文本。format 指定要使用的解析器；Unknown 抛 UnsupportedFormat。
public func parseTextAsync(text: String, format: LyricFormat): Future<Lyrics> {
    return spawn { =>
        match (format) {
            case LyricFormat.Lrc => LrcParser().parseText(text)
            case LyricFormat.Srt => SrtParser().parseText(text)
            case LyricFormat.WebVtt => WebVttParser().parseText(text)
            case LyricFormat.Ass => AssParser().parseText(text)
            case LyricFormat.Smi => SmiParser().parseText(text)
            case LyricFormat.Ttml => TtmlParser().parseText(text)
            case LyricFormat.Unknown => throw LrcException(
                ParseError.UnsupportedFormat("文本解析需要明确格式，不能传 Unknown", NoPosition))
        }
    }
}

// 并行解析多个文件：立即启动全部任务，返回与输入顺序一致的 Future 数组。
public func parseBatchAsync(paths: Array<String>): Array<Future<Lyrics>> {
    let futures = ArrayList<Future<Lyrics>>()
    for (path in paths) {
        futures.add(parseAsync(path))
    }
    return futures.toArray()
}

// 并行解析多个文件（共享调用方提供的注册表）。
public func parseBatchAsyncWith(registry: ParserRegistry, paths: Array<String>): Array<Future<Lyrics>> {
    let futures = ArrayList<Future<Lyrics>>()
    for (path in paths) {
        futures.add(parseAsyncWith(registry, path))
    }
    return futures.toArray()
}

// 等待全部异步任务完成，结果与输入顺序一致。
// 任一任务抛出异常会在此处重新抛出，剩余任务仍继续运行。
public func waitAll(futures: Array<Future<Lyrics>>): Array<Lyrics> {
    let results = ArrayList<Lyrics>()
    for (future in futures) {
        results.add(future.get())
    }
    return results.toArray()
}
