import Foundation

/// A small shop/checkout project whose task changes span file types, folders and change kinds.
enum ShopFixture {
    static let checkoutPath = "Sources/App/Features/Checkout/CheckoutService.swift"
    static let oldFormatterPath = "Sources/App/Features/Checkout/PriceFormatter.swift"
    static let newFormatterPath = "Sources/App/Features/Checkout/MoneyFormatter.swift"
    static let legacyCouponsPath = "Sources/App/Features/Checkout/LegacyCoupons.swift"
    static let logoPath = "assets/logo.png"

    static let bluePNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGPQiDqBFTEMLQkAFKhSgZfuVK8AAAAASUVORK5CYII=")!
    static let orangePNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGN4ViGHFTEMLQkAUPNfAQAQs5IAAAAASUVORK5CYII=")!

    static func edit(_ text: String, _ replacements: [(String, String)]) -> String {
        var result = text
        for (old, new) in replacements {
            precondition(result.contains(old), "missing fixture snippet: \(old)")
            result = result.replacingOccurrences(of: old, with: new)
        }
        return result
    }

    static let baseFiles: [String: String] = [
        "README.md": """
        # Corner Shop

        A tiny checkout service with a Swift core and a React cart widget.

        ## Layout

        - `Sources/App` – models and checkout logic
        - `web/src` – cart components
        - `config` – runtime settings

        """,
        ".gitignore": ".build/\nnode_modules/\n*.log\n.DS_Store\n",
        "Package.swift": """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "CornerShop",
            platforms: [.macOS(.v14)],
            products: [.library(name: "App", targets: ["App"])],
            targets: [
                .target(name: "App"),
                .testTarget(name: "AppTests", dependencies: ["App"]),
            ]
        )

        """,
        "Dockerfile": """
        FROM swift:6.0-jammy AS build
        WORKDIR /src
        COPY . .
        RUN swift build -c release

        FROM ubuntu:22.04
        COPY --from=build /src/.build/release/App /usr/local/bin/app
        EXPOSE 8080
        CMD ["app", "--port", "8080"]

        """,
        "Sources/App/Models/Product.swift": """
        import Foundation

        public struct Product: Identifiable, Hashable, Sendable {
            public let id: String
            public let name: String
            public let priceCents: Int
            public let category: Category

            public enum Category: String, Sendable {
                case grocery, household, electronics
            }

            public init(id: String, name: String, priceCents: Int, category: Category) {
                self.id = id
                self.name = name
                self.priceCents = priceCents
                self.category = category
            }
        }

        """,
        "Sources/App/Models/Order.swift": """
        import Foundation

        public struct OrderLine: Sendable {
            public let product: Product
            public var quantity: Int

            public var subtotalCents: Int { product.priceCents * quantity }
        }

        public struct Order: Sendable {
            public var lines: [OrderLine]
            public var couponCode: String?

            public init(lines: [OrderLine], couponCode: String? = nil) {
                self.lines = lines
                self.couponCode = couponCode
            }
        }

        """,
        checkoutPath: checkoutBase,
        oldFormatterPath: """
        import Foundation

        enum PriceFormatter {
            static func string(cents: Int) -> String {
                let value = Double(cents) / 100
                return String(format: "$%.2f", value)
            }
        }

        """,
        legacyCouponsPath: """
        import Foundation

        enum LegacyCoupons {
            static let table: [String: Int] = [
                "WELCOME": 5,
                "SPRING": 10,
            ]

            static func percentOff(for code: String) -> Int {
                table[code.uppercased()] ?? 0
            }
        }

        """,
        "Tests/AppTests/CheckoutServiceTests.swift": """
        import Testing
        @testable import App

        @Test func totalsIncludeTax() throws {
            let milk = Product(id: "milk", name: "Milk", priceCents: 129, category: .grocery)
            let order = Order(lines: [OrderLine(product: milk, quantity: 2)])
            let total = try CheckoutService().total(for: order)
            #expect(total.cents == 258 + 65)
        }

        """,
        "docs/api.md": """
        # Checkout API

        ## POST /orders

        Creates an order and returns the computed total.

        | Field | Type | Notes |
        | --- | --- | --- |
        | `lines` | array | Product id and quantity |
        | `coupon` | string | Optional coupon code |

        ```json
        { "lines": [{ "id": "milk", "qty": 2 }], "coupon": "WELCOME" }
        ```

        """,
        ".github/workflows/ci.yml": """
        name: CI
        on:
          push:
            branches: [main]
          pull_request:

        jobs:
          test:
            runs-on: macos-14
            steps:
              - uses: actions/checkout@v4
              - name: Build
                run: swift build
              - name: Test
                run: swift test
        """ + "\n",
        "config/settings.json": """
        {
          "currency": "USD",
          "taxRate": 0.07,
          "freeShippingThreshold": 5000,
          "features": {
            "coupons": true,
            "giftWrap": false
          }
        }

        """,
        "scripts/deploy.sh": """
        #!/bin/bash
        set -euo pipefail

        IMAGE="registry.example.com/corner-shop"
        TAG="${1:-latest}"

        docker build -t "$IMAGE:$TAG" .
        docker push "$IMAGE:$TAG"
        echo "deployed $TAG"

        """,
        "web/src/components/CartSummary.tsx": """
        import React from "react";

        interface CartSummaryProps {
          items: { id: string; name: string; qty: number; priceCents: number }[];
          onCheckout: () => void;
        }

        export function CartSummary({ items, onCheckout }: CartSummaryProps) {
          const total = items.reduce((sum, item) => sum + item.priceCents * item.qty, 0);

          return (
            <section className="cart-summary">
              <h2>Your cart</h2>
              <ul>
                {items.map((item) => (
                  <li key={item.id}>
                    {item.name} × {item.qty}
                  </li>
                ))}
              </ul>
              <p className="total">Total: ${(total / 100).toFixed(2)}</p>
              <button onClick={onCheckout}>Check out</button>
            </section>
          );
        }

        """,
        "web/src/styles/cart.css": """
        .cart-summary {
          border: 1px solid #ddd;
          border-radius: 8px;
          padding: 1rem;
        }

        .cart-summary .total {
          font-weight: 600;
        }

        .cart-summary button {
          background: #2a5ac8;
          color: white;
          padding: 0.5rem 1rem;
        }

        """,
        "tools/report.py": """
        import json
        import sys
        from pathlib import Path


        def load_orders(path: Path) -> list[dict]:
            with path.open() as handle:
                return json.load(handle)


        def revenue(orders: list[dict]) -> int:
            return sum(order["total_cents"] for order in orders)


        if __name__ == "__main__":
            orders = load_orders(Path(sys.argv[1]))
            print(f"orders: {len(orders)}")
            print(f"revenue: {revenue(orders) / 100:.2f}")

        """,
        "assets/icon.svg": """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
          <rect width="32" height="32" rx="6" fill="#2a5ac8"/>
          <path d="M8 12h16l-2 10H10z" fill="#fff"/>
        </svg>

        """,
    ]

    static let checkoutBase = """
    import Foundation

    public struct Money: Equatable, Sendable {
        public let cents: Int
    }

    public enum CheckoutError: Error {
        case emptyOrder
        case invalidQuantity(productID: String)
        case unknownCoupon(String)
    }

    public struct CheckoutService: Sendable {
        public let taxRate: Double
        public let freeShippingThreshold: Int

        public init(taxRate: Double = 0.05, freeShippingThreshold: Int = 5000) {
            self.taxRate = taxRate
            self.freeShippingThreshold = freeShippingThreshold
        }

        public func total(for order: Order) throws -> Money {
            try validate(order)
            let subtotal = subtotalCents(of: order)
            let discount = try discountCents(for: order, subtotal: subtotal)
            let taxable = subtotal - discount
            let tax = Int((Double(taxable) * taxRate).rounded())
            let shipping = shippingCents(for: taxable)
            return Money(cents: taxable + tax + shipping)
        }

        func validate(_ order: Order) throws {
            guard !order.lines.isEmpty else { throw CheckoutError.emptyOrder }
            for line in order.lines where line.quantity < 1 {
                throw CheckoutError.invalidQuantity(productID: line.product.id)
            }
        }

        func subtotalCents(of order: Order) -> Int {
            order.lines.reduce(0) { $0 + $1.subtotalCents }
        }

        func discountCents(for order: Order, subtotal: Int) throws -> Int {
            guard let code = order.couponCode else { return 0 }
            let percent = LegacyCoupons.percentOff(for: code)
            if percent == 0 {
                throw CheckoutError.unknownCoupon(code)
            }
            return subtotal * percent / 100
        }

        func shippingCents(for taxable: Int) -> Int {
            taxable >= freeShippingThreshold ? 0 : 499
        }

        public func summary(for order: Order) throws -> String {
            let total = try total(for: order)
            var lines: [String] = []
            for line in order.lines {
                let price = PriceFormatter.string(cents: line.subtotalCents)
                lines.append("\\(line.quantity) x \\(line.product.name) = \\(price)")
            }
            lines.append("Total: \\(PriceFormatter.string(cents: total.cents))")
            return lines.joined(separator: "\\n")
        }

        public func receiptLines(for order: Order) -> [String] {
            order.lines.map { line in
                let name = line.product.name.padding(toLength: 20, withPad: " ", startingAt: 0)
                return "\\(name) \\(PriceFormatter.string(cents: line.subtotalCents))"
            }
        }

        public func estimatedDeliveryDays(for order: Order) -> Int {
            let hasElectronics = order.lines.contains { $0.product.category == .electronics }
            return hasElectronics ? 5 : 2
        }

        public func itemCount(in order: Order) -> Int {
            order.lines.reduce(0) { $0 + $1.quantity }
        }

        public func isEligibleForFreeShipping(_ order: Order) -> Bool {
            subtotalCents(of: order) >= freeShippingThreshold
        }

        public func largestLine(in order: Order) -> OrderLine? {
            order.lines.max { $0.subtotalCents < $1.subtotalCents }
        }

        public func lines(in category: Product.Category, of order: Order) -> [OrderLine] {
            order.lines.filter { $0.product.category == category }
        }

        public func averagePriceCents(of order: Order) -> Int {
            let count = itemCount(in: order)
            guard count > 0 else { return 0 }
            return subtotalCents(of: order) / count
        }

        public func describe(_ error: CheckoutError) -> String {
            switch error {
            case .emptyOrder:
                return "Your cart is empty."
            case .invalidQuantity(let id):
                return "Quantity for \\(id) must be at least 1."
            case .unknownCoupon(let code):
                return "Coupon \\(code) is not valid."
            }
        }

        public func merged(_ first: Order, _ second: Order) -> Order {
            Order(lines: first.lines + second.lines, couponCode: first.couponCode ?? second.couponCode)
        }

        public func removing(productID: String, from order: Order) -> Order {
            var copy = order
            copy.lines.removeAll { $0.product.id == productID }
            return copy
        }

        public func receiptFooter() -> String {
            "Thank you for shopping at Corner Shop!"
        }
    }

    """

    /// Edits that become a commit on the task branch.
    static func committedFiles() -> [String: String] {
        [
            checkoutPath: edit(checkoutBase, [
                ("public let freeShippingThreshold: Int\n", "public let freeShippingThreshold: Int\n    public let policy: DiscountPolicy\n"),
                ("public init(taxRate: Double = 0.05, freeShippingThreshold: Int = 5000) {",
                 "public init(taxRate: Double = 0.07, freeShippingThreshold: Int = 5000, policy: DiscountPolicy = .standard) {"),
                ("self.freeShippingThreshold = freeShippingThreshold\n", "self.freeShippingThreshold = freeShippingThreshold\n        self.policy = policy\n"),
                ("        let percent = LegacyCoupons.percentOff(for: code)\n        if percent == 0 {\n            throw CheckoutError.unknownCoupon(code)\n        }",
                 "        guard let percent = policy.percentOff(for: code, subtotal: subtotal) else {\n            throw CheckoutError.unknownCoupon(code)\n        }"),
                ("taxable >= freeShippingThreshold ? 0 : 499", "taxable >= freeShippingThreshold ? 0 : 595"),
                ("PriceFormatter", "MoneyFormatter"),
                ("return hasElectronics ? 5 : 2", "return hasElectronics ? 7 : 3"),
                ("Thank you for shopping at Corner Shop!", "Thanks for shopping at Corner Shop!"),
            ]),
            "Sources/App/Features/Checkout/DiscountPolicy.swift": """
            import Foundation

            public struct DiscountPolicy: Sendable {
                public let codes: [String: Int]
                public let minimumSubtotalCents: Int

                public static let standard = DiscountPolicy(
                    codes: ["WELCOME": 5, "SPRING": 10, "VIP": 15],
                    minimumSubtotalCents: 1000
                )

                public func percentOff(for code: String, subtotal: Int) -> Int? {
                    guard subtotal >= minimumSubtotalCents else { return nil }
                    return codes[code.uppercased()]
                }
            }

            """,
            "config/settings.json": edit(baseFiles["config/settings.json"]!, [
                ("\"taxRate\": 0.07", "\"taxRate\": 0.0725"),
                ("\"giftWrap\": false", "\"giftWrap\": true"),
            ]),
        ]
    }

    static func secondCommitFiles() -> [String: String] {
        [
            "web/src/components/CartSummary.tsx": edit(baseFiles["web/src/components/CartSummary.tsx"]!, [
                ("onCheckout: () => void;", "onCheckout: () => void;\n  couponCode?: string;"),
                ("export function CartSummary({ items, onCheckout }: CartSummaryProps)", "export function CartSummary({ items, onCheckout, couponCode }: CartSummaryProps)"),
                ("<h2>Your cart</h2>", "<h2>Your basket</h2>\n          {couponCode && <p className=\"coupon\">Coupon: {couponCode}</p>}"),
                ("<button onClick={onCheckout}>Check out</button>", "<button onClick={onCheckout} disabled={items.length === 0}>\n            Check out\n          </button>"),
            ]),
            ".github/workflows/ci.yml": edit(baseFiles[".github/workflows/ci.yml"]!, [
                ("runs-on: macos-14", "runs-on: macos-15"),
                ("      - name: Test\n        run: swift test", "      - name: Test\n        run: swift test --parallel\n      - name: Lint web\n        run: npm --prefix web run lint"),
            ]),
            "docs/api.md": edit(baseFiles["docs/api.md"]!, [
                ("| `coupon` | string | Optional coupon code |", "| `coupon` | string | Optional coupon code (needs a subtotal of at least $10) |"),
                ("```json", "Unknown coupons are rejected with `422`.\n\n```json"),
            ]),
        ]
    }

    static func stagedFiles() -> [String: String] {
        [
            "Tests/AppTests/CheckoutServiceTests.swift": edit(baseFiles["Tests/AppTests/CheckoutServiceTests.swift"]!, [
                ("258 + 65", "258 + 69 + 595"),
            ]) + """

            @Test func unknownCouponIsRejected() {
                let milk = Product(id: "milk", name: "Milk", priceCents: 1299, category: .grocery)
                let order = Order(lines: [OrderLine(product: milk, quantity: 1)], couponCode: "NOPE")
                #expect(throws: CheckoutError.self) { try CheckoutService().total(for: order) }
            }

            """,
            "web/src/components/DiscountBadge.tsx": """
            import React from "react";

            export function DiscountBadge({ percent }: { percent: number }) {
              if (percent <= 0) return null;
              return <span className="badge">-{percent}%</span>;
            }

            """,
        ]
    }

    static func unstagedFiles(after committed: [String: String]) -> [String: String] {
        [
            checkoutPath: edit(committed[checkoutPath]!, [
                ("    public func receiptFooter() -> String {", "    public func isEmpty(_ order: Order) -> Bool {\n        order.lines.isEmpty\n    }\n\n    public func receiptFooter() -> String {"),
                ("let tax = Int((Double(taxable) * taxRate).rounded())", "let tax = Int((Double(taxable) * taxRate).rounded(.up))"),
                ("return \"Your cart is empty.\"", "return \"Your cart is empty. Add something first.\""),
            ]),
            "web/src/styles/cart.css": edit(baseFiles["web/src/styles/cart.css"]!, [
                ("background: #2a5ac8;", "background: #1f4bb0;"),
                ("padding: 0.5rem 1rem;\n}", "padding: 0.5rem 1rem;\n}\n\n.cart-summary .coupon {\n  color: #2e7d32;\n}\n\n.badge {\n  background: #2e7d32;\n  border-radius: 4px;\n  color: white;\n  padding: 0 0.25rem;\n}"),
            ]),
            "scripts/deploy.sh": edit(baseFiles["scripts/deploy.sh"]!, [
                ("docker build -t", "docker build --platform linux/amd64 -t"),
                ("echo \"deployed $TAG\"", "curl -fsS \"https://shop.example.com/health\" > /dev/null\necho \"deployed $TAG and verified health\""),
            ]),
            "tools/report.py": edit(baseFiles["tools/report.py"]!, [
                ("def revenue(orders: list[dict]) -> int:\n    return sum(order[\"total_cents\"] for order in orders)",
                 "def revenue(orders: list[dict]) -> int:\n    return sum(order[\"total_cents\"] for order in orders if not order.get(\"refunded\"))"),
                ("print(f\"orders: {len(orders)}\")", "print(f\"orders: {len(orders)} ({sum(1 for o in orders if o.get('refunded'))} refunded)\")"),
            ]),
            "Dockerfile": edit(baseFiles["Dockerfile"]!, [
                ("FROM ubuntu:22.04", "FROM ubuntu:24.04"),
                ("EXPOSE 8080", "EXPOSE 8080\nHEALTHCHECK CMD curl -f http://localhost:8080/health || exit 1"),
            ]),
        ]
    }

    static let untrackedFiles: [String: String] = [
        "assets/promo.svg": """
        <svg xmlns="http://www.w3.org/2000/svg" width="120" height="40" viewBox="0 0 120 40">
          <rect width="120" height="40" rx="8" fill="#e67e22"/>
          <text x="60" y="26" font-size="16" text-anchor="middle" fill="#fff">SPRING -10%</text>
        </svg>

        """,
        "docs/changelog-draft.md": "# Changelog (draft)\n\n- Coupons now go through `DiscountPolicy`.\n- Tax rate raised to 7.25%.\n",
    ]
}
