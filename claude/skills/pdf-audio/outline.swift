// PDF のしおり（アウトライン）を「ページ<TAB>段<TAB>題」の行で出す。ページは1から、段は1から数える。
// しおりがなければ何も出さない。PDFKit を使うので追加のインストールは要らない。
// 使い方: swift outline.swift <PDF>
import Foundation
import PDFKit

let args = CommandLine.arguments
guard args.count == 2, let document = PDFDocument(url: URL(fileURLWithPath: args[1])) else {
    FileHandle.standardError.write("使い方: swift outline.swift <PDF>\n".data(using: .utf8)!)
    exit(1)
}

func walk(_ node: PDFOutline, _ level: Int) {
    for i in 0..<node.numberOfChildren {
        guard let child = node.child(at: i) else { continue }
        if let page = child.destination?.page {
            let number = document.index(for: page) + 1
            let title = (child.label ?? "")
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            print("\(number)\t\(level)\t\(title)")
        }
        walk(child, level + 1)
    }
}

if let root = document.outlineRoot {
    walk(root, 1)
}
