import Foundation
import Testing
@testable import CarrierCore

@Test(arguments: [
    ("src/app.ts", FileCategory.code), ("a/b/View.swift", .code), ("index.html", .code),
    ("package.json", .data), ("ci/build.yml", .data), ("Dockerfile", .data), (".env", .data),
    ("docs/readme.md", .text), ("notes.txt", .text),
    ("logo.png", .image), ("icon.svg", .image),
    ("app.css", .style), ("theme.scss", .style),
    ("scripts/run.sh", .shell), ("Makefile", .shell), (".zshrc", .shell),
    ("Cargo.lock", .lock), ("pnpm-lock.yaml", .lock), ("package-lock.json", .lock),
    ("src/token.test.ts", .test), ("src/token.spec.js", .test), ("tests/helpers.ts", .test), ("foo_test.go", .test), ("test_foo.py", .test),
    ("archive.xyz", .other), ("LICENSE", .other), (".gitignore", .other), ("", .other),
])
func eachPathGetsItsCategory(path: String, category: FileCategory) {
    #expect(fileCategory(path) == category, "\(path)")
}

@Test func everyCategoryHasItsOwnIcon() {
    #expect(Set(FileCategory.allCases.map(\.symbol)).count == FileCategory.allCases.count)
}
