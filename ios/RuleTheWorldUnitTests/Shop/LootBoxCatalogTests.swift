import Foundation
import Testing
@testable import RuleTheWorld

struct LootBoxCatalogTests {
    private let data = Data(#"""
        [
          {"id":1,"name":"Common Reward Box","cost":10,"rarity":"common",
            "rewardCount":1,"odds":{"common":0.95,"rare":0.05}},
          {"id":2,"name":"Rare Reward Box","cost":25,"rarity":"rare",
            "rewardCount":2,"odds":{"common":0.5,"rare":0.5}}
        ]
        """#.utf8)

    @Test func decodesDefinitionsAndLooksUpById() {
        let catalog = LootBoxCatalog(data: data)
        #expect(catalog.all.count == 2)
        #expect(catalog.definition(for: 1)?.name == "Common Reward Box")
        #expect(catalog.definition(for: 1)?.cost == 10)
        #expect(catalog.definition(for: 1)?.rewardCount == 1)
        #expect(catalog.definition(for: 1)?.odds[.common] == 0.95)
        #expect(catalog.definition(for: 2)?.rarity == .rare)
        #expect(catalog.definition(for: 2)?.rewardCount == 2)
        #expect(catalog.definition(for: 99) == nil)
    }

    @Test func emptyOrInvalidDataYieldsEmptyCatalog() {
        #expect(LootBoxCatalog(data: nil).all.isEmpty)
        #expect(LootBoxCatalog(data: Data("invalid".utf8)).all.isEmpty)
        #expect(LootBoxCatalog(data: Data(#"[{"id":1,"name":"Box","cost":10,"rarity":"mythical"}]"#.utf8)).all.isEmpty)
        #expect(LootBoxCatalog(data: Data(#"[{"id":1,"name":"Box","cost":10,"rarity":"common"}]"#.utf8)).all.isEmpty)
    }

    @Test func bundledCatalogContainsShopBoxes() {
        let catalog = LootBoxCatalog()
        #expect(catalog.definition(for: 1)?.name == "Common Reward Box")
        #expect(catalog.definition(for: 2)?.name == "Rare Reward Box")
        #expect(catalog.definition(for: 3)?.name == "Epic Reward Box")
        #expect(catalog.definition(for: 3)?.rewardCount == 3)
        #expect(catalog.definition(for: 3)?.odds[.epic] == 0.3)
    }
}
