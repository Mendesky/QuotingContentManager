import Testing
import Foundation
@testable import QuotingContentManager

/// `TemplateVariableConcept` 是報價文本 placeholder 的**單一真值**（名稱 + scope）。
/// 這些測試守住「模板只用已登記的 concept」，避免未來有人手打 raw `%NewThing%` 造成 drift。
@Suite("TemplateVariableConcept — 詞彙契約")
struct TemplateVariableConceptTests {

    private static let knownConcepts = Set(TemplateVariableConcept.allCases.map(\.rawValue))

    private func assertPlaceholders(in text: String, where location: String) {
        // 抓 `%key%`，capture concept（第一個 `|` 之前那段）。
        //
        // **key 的字元集必須與消費端一致**（前端 `TEMPLATE_VAR_KEY_BODY` = `[A-Za-z][A-Za-z0-9|:]*`）。
        // 原本這裡不含 `:`，於是 `%Reform:period%` 根本不被視為 placeholder、整條規則跳過它 ——
        // 而前端含 `:`，照樣把它當變數、解不到就印出 `[Reform:period]`。
        // 守衛比消費端窄，等於為「長得像變數但沒登記」的字串開了一個永遠測不到的洞。
        for match in text.matches(of: #/%([A-Za-z][A-Za-z0-9:]*)(?:\|[A-Za-z]+)?%/#) {
            let concept = String(match.output.1)
            #expect(
                Self.knownConcepts.contains(concept),
                "未登記的 template concept %\(concept)%（於 \(location)）— 請在 TemplateVariableConcept 加對應 case，勿手打 raw 字串"
            )
        }
    }

    /// QCM 目錄裡每一段文案（服務項目、備註、協助事項、酬金、條款…）的 placeholder concept 都必須已登記。
    /// 清單由 `QCMTextCatalog` 提供，與 `{…}` 的守衛（`ContentPlaceholderTests`）掃同一份。
    @Test("所有文案內的 placeholder 皆為已登記 concept")
    func catalogPlaceholdersAreKnownConcepts() {
        for entry in QCMTextCatalog.all() {
            assertPlaceholders(in: entry.text, where: entry.location)
        }
    }

    /// scope 為總函式（allCases 皆有分層）——由 exhaustive switch 編譯保證；此測試防呆並鎖語意。
    @Test("每個 concept 都有 scope（分層完整）")
    func everyConceptHasScope() {
        for concept in TemplateVariableConcept.allCases {
            _ = concept.scope // 不 crash 即通過；scope 為 exhaustive switch，無 default
        }
        #expect(TemplateVariableConcept.allCases.count == Set(TemplateVariableConcept.allCases.map(\.rawValue)).count)
    }

    /// 暫繳簽證年度 concept：bundle 級、值含「年度」語意單位（見 design spec 決策 2）。
    @Test("provisionalIncomeTaxAuditStartYear 已登記且為 bundle 級")
    func provisionalIncomeTaxAuditStartYearIsRegisteredBundleConcept() {
        #expect(TemplateVariableConcept.provisionalIncomeTaxAuditStartYear.rawValue == "ProvisionalIncomeTaxAuditStartYear")
        #expect(TemplateVariableConcept.provisionalIncomeTaxAuditStartYear.scope == .bundle)
        #expect(TemplateVariableConcept.provisionalIncomeTaxAuditStartYear.placeholder() == "%ProvisionalIncomeTaxAuditStartYear%")
    }

    /// 產創 23-3 未分配盈餘年度 concept：bundle 級，值由 OC 依卡上使用者選的年度供給。
    @Test("industrialInnovationUndistributedEarningsYear 已登記且為 bundle 級")
    func industrialInnovationUndistributedEarningsYearIsRegisteredBundleConcept() {
        #expect(TemplateVariableConcept.industrialInnovationUndistributedEarningsYear.rawValue == "IndustrialInnovationUndistributedEarningsYear")
        #expect(TemplateVariableConcept.industrialInnovationUndistributedEarningsYear.scope == .bundle)
        #expect(TemplateVariableConcept.industrialInnovationUndistributedEarningsYear.placeholder() == "%IndustrialInnovationUndistributedEarningsYear%")
    }

    /// 分支機構家數／單價 concept（2026-12-09）：bundle 級；帶括號版是 `BranchCount` 的 paren 變體。
    @Test("branchCount、branchUnitPrice 已登記且為 bundle 級")
    func branchFeeConceptsAreRegisteredBundleConcepts() {
        #expect(TemplateVariableConcept.branchCount.rawValue == "BranchCount")
        #expect(TemplateVariableConcept.branchCount.scope == .bundle)
        #expect(TemplateVariableConcept.branchCount.placeholder() == "%BranchCount%")
        #expect(TemplateVariableConcept.branchCount.placeholder(variant: "paren") == "%BranchCount|paren%")
        #expect(TemplateVariableConcept.branchUnitPrice.rawValue == "BranchUnitPrice")
        #expect(TemplateVariableConcept.branchUnitPrice.scope == .bundle)
        #expect(TemplateVariableConcept.branchUnitPrice.placeholder() == "%BranchUnitPrice%")
    }

    /// 記帳結束服務時間 concept：bundle 級，與 accountingStart 成對（值由 OpportunityContext 依記帳卡 endDate 算出）。
    @Test("accountingEnd 已登記且為 bundle 級")
    func accountingEndIsRegisteredBundleConcept() {
        #expect(TemplateVariableConcept.accountingEnd.rawValue == "AccountingEnd")
        #expect(TemplateVariableConcept.accountingEnd.scope == .bundle)
        #expect(TemplateVariableConcept.accountingEnd.placeholder() == "%AccountingEnd%")
    }

    /// 組織型態名稱 concept：case 級。
    @Test("organizationTypeName 是 case 級變數")
    func organizationTypeNameIsCaseLevel() {
        #expect(TemplateVariableConcept.organizationTypeName.scope == .caseLevel)
    }

    @Test("organizationTypeName 的 placeholder 為 %OrganizationTypeName%")
    func organizationTypeNamePlaceholderIsCorrect() {
        #expect(TemplateVariableConcept.organizationTypeName.placeholder() == "%OrganizationTypeName%")
    }

    /// 登記/實收資本額 concept：case 級（與 paidInCapital / registeredCapital 同層）。
    @Test("capital 是 case 級變數")
    func capitalIsCaseLevel() {
        #expect(TemplateVariableConcept.capital.scope == .caseLevel)
    }

    @Test("capital 的 placeholder 為 %Capital% / %Capital|exact%")
    func capitalPlaceholderIsCorrect() {
        #expect(TemplateVariableConcept.capital.placeholder() == "%Capital%")
        #expect(TemplateVariableConcept.capital.placeholder(variant: "exact") == "%Capital|exact%")
    }
}
