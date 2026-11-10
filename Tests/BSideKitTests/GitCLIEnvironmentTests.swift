import Testing

@testable import BSideKit

@Suite struct GitCLIEnvironmentTests {
    @Test("prepends tool directories to a bare PATH without duplicates")
    func prependsWithoutDuplicates() {
        let environment = GitCLI.environment(base: ["PATH": "/usr/bin:/usr/local/bin:/bin", "FOO": "1"], home: "/Users/me")
        #expect(
            environment["PATH"]
                == "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/Users/me/.local/bin:/usr/bin:/bin")
        #expect(environment["FOO"] == "1")
    }
}
