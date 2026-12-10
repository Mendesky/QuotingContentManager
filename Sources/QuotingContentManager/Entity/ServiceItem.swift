//
//  ServiceItem.swift
//  QuotingContentManager
//
//  Created by Grady Zhuo on 2026/3/2.
//

import Foundation

public struct ServiceItem: Codable, Sendable {
    public let type: String
    public let name: String
    public let taxAccountName: String?
    public let alias: String
    public let primary: Bool
    public let term: String?
    /// 稅務帳專用的 `term`；nil 代表兩個帳別共用 `term`。
    ///
    /// 這一對刻意允許「一邊有、一邊沒有」：記帳卡在 1150828 母版裡，稅務帳有前言
    /// （「由 貴公司委託本事務所代辦相關作業，包括以下內容：」）、一套帳整句被劃掉。
    /// 寫成 `term: nil` ＋ `taxAccountTerm: "…"` 即可表達。
    public let taxAccountTerm: String?
    public var tags: [String]
    public let workItems: [WorkItem]
    public let scopeTerms: [ScopeTerm]
    /// 附加服務名稱顯示策略。`.flatName`（純名稱，如自用住宅或非附加服務）/ `.embedsPrice(format)`
    /// （名稱內嵌金額，如 CTP）。取代舊的 optional `additionalServiceNameFormat`——把「format 缺」的雙義
    /// 拆成顯式宣告，價格型一定帶 format（型別強制）。詳見 `AdditionalServiceNameStrategy`。
    public let additionalServiceNameStrategy: AdditionalServiceNameStrategy
    public let paymentItemNameFormat: PaymentItemNameFormat?

    public init(
        type: String,
        name: String,
        taxAccountName: String? = nil,
        alias: String,
        primary: Bool,
        term: String? = nil,
        taxAccountTerm: String? = nil,
        tags: [String] = [],
        workItems: [WorkItem] = [],
        scopeTerms: [ScopeTerm] = [],
        additionalServiceNameStrategy: AdditionalServiceNameStrategy = .flatName,
        paymentItemNameFormat: PaymentItemNameFormat? = nil
    ) {
        self.type = type
        self.name = name
        self.taxAccountName = taxAccountName
        self.alias = alias
        self.primary = primary
        self.term = term
        self.taxAccountTerm = taxAccountTerm
        self.tags = tags
        self.workItems = workItems
        self.scopeTerms = scopeTerms
        self.additionalServiceNameStrategy = additionalServiceNameStrategy
        self.paymentItemNameFormat = paymentItemNameFormat
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.name = try container.decode(String.self, forKey: .name)
        self.taxAccountName = try container.decodeIfPresent(String.self, forKey: .taxAccountName)
        self.alias = try container.decode(String.self, forKey: .alias)
        self.primary = try container.decode(Bool.self, forKey: .primary)
        self.term = try container.decodeIfPresent(String.self, forKey: .term)
        self.taxAccountTerm = try container.decodeIfPresent(String.self, forKey: .taxAccountTerm)
        self.tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.workItems = try container.decodeIfPresent([WorkItem].self, forKey: .workItems) ?? []
        self.scopeTerms = try container.decodeIfPresent([ScopeTerm].self, forKey: .scopeTerms) ?? []
        self.additionalServiceNameStrategy = try container.decodeIfPresent(AdditionalServiceNameStrategy.self, forKey: .additionalServiceNameStrategy) ?? .flatName
        self.paymentItemNameFormat = try container.decodeIfPresent(PaymentItemNameFormat.self, forKey: .paymentItemNameFormat)
    }

    /// 服務範圍要印的段落。`scopeTerms` 優先；沒有時把 legacy `term` 包成單段，
    /// 標題與內文都取該帳別的版本。兩者皆無 → 空陣列（渲染端只印標題那一行）。
    ///
    /// 記帳卡在一套帳是刻意回空的——1150828 母版把一套帳的前言整句劃掉了。
    public func effectiveScopeTerms(for accountingCategory: AccountingCategory?) -> [ScopeTerm] {
        if !scopeTerms.isEmpty { return scopeTerms }
        // 不走 `pick`：`term` 本身可以是 nil（一套帳刻意沒有前言），兩邊都可能缺。
        let effectiveTerm = accountingCategory.usesTaxAccountCopy ? (taxAccountTerm ?? term) : term
        if let effectiveTerm {
            return [.init(name: displayName(for: accountingCategory), content: effectiveTerm)]
        }
        return []
    }

    public func workItem(type: String) -> WorkItem? {
        workItems.first { $0.type == type }
    }

    public func accepts(workItemType: String) -> Bool {
        workItems.contains { $0.type == workItemType }
    }

    public func displayName(for accountingCategory: AccountingCategory?) -> String {
        accountingCategory.pick(standard: name, taxAccount: taxAccountName)
    }

    /// 結合 `displayName(for:)` 與 `paymentItemNameFormat.template` 算出 paymentItem 顯示名稱。
    /// `{name}` 由本 method 替換為 displayName；`%xxx%` placeholder 保留交由 frontend 展開。
    /// 若 serviceItem 沒有設定 `paymentItemNameFormat`，回 nil（caller 端 fallback 為 displayName 即可）。
    public func paymentItemName(for accountingCategory: AccountingCategory?) -> String? {
        paymentItemNameFormat?.resolve(name: displayName(for: accountingCategory), for: accountingCategory)
    }


    // MARK: 主要服務項目
    public static var accounting: Self {
        get {
            .init(
                type: "Accounting",
                name: "帳務整理作業",
                taxAccountName: "稅務申報服務作業",
                alias: "記帳",
                primary: true,
                // 一套帳沒有前言（1150828 母版整句劃掉），稅務帳才有——所以是 `term: nil` ＋ `taxAccountTerm`，
                // 不是兩邊各一句。
                taxAccountTerm: "由 貴公司委託本事務所代辦相關作業，包括以下內容：",
                tags: [
                    "ServiceItem/Accounting"
                ],
                workItems: [
                    // 稅務帳不印這一項（母版整條劃掉）；一套帳只留「憑證整理歸檔」，
                    // 原本的標題「平時會計帳務作業，包括:」與後半段「傳票登打、相關帳簿與代編報表」都被劃掉，
                    // 所以 description 也一併拿掉。
                    .init(
                        type: "accounting",
                        content: "憑證整理",
                        serviceScopeVisibility: .standardOnly
                    ),
                    .init(type: "fundingProcess", content: "資金流程作業"),
                    // 母版把成本表排在資金流程之後、營業稅之前，不再是陣列最後一項。
                    // 這個陣列的宣告序只影響服務範圍的條列順序（GetServiceScopeApplicationService 依宣告序排），
                    // 不影響報價 UI 的工作項目 marker——那邊是 workItemType ↔ marker 的寫死對照
                    // （mendesky-web `p2-service-item-mapping.ts`：costAnalysis ↔ 'F-CA' / 'H-CA'），與位置無關。
                    .init(type: "costAnalysis", content: "成本表稅務申報作業"),
                    .init(type: "standardReporting", content: "標準報表編製", serviceScopeVisibility: .hidden),
                    .init(type: "customizedReporting", content: "客製化報表編製", serviceScopeVisibility: .hidden),
                    .init(type: "businessTaxFiling", content: "營業稅申報作業"),
                    .init(type: "provisionalIncomeTaxReturnFiling", content: "年度中暫繳申報"),
                    // 兩個帳別都不印（母版皆劃掉）。定義保留：存量案件勾過這一項，
                    // 從陣列刪掉會讓 GetServiceScope 查無 workItemType 而 throw，整份 PDF 500。
                    .init(type: "financialSettlement", content: "年底結算作業", serviceScopeVisibility: .hidden),
                    .init(type: "withholdingStatementFiling", content: "各類給付扣繳(股利)憑單申報作業"),
                    .init(type: "profitseekingEnterpriseIncomeTaxFiling", content: "營利事業所得稅結算申報作業"),
                    .init(type: "undistributedEarningsFiling", content: "未分配盈餘結算申報作業"),
                ],
                // 1150828 母版的酬金列只有「{名稱}(114年3月開始)」，沒有營所稅申報方式那一段
                // （PBI 3b81b546 加的）。`%ProfitseekingEnterpriseIncomeTaxFiling%` 變數本身留在系統裡
                // 不刪，只是這個 format 不再引用它。
                // 稅務帳的酬金列寫「稅務申報服務(…開始)」，不帶「作業」——和稅務帳的服務名稱
                // （taxAccountName「稅務申報服務作業」）不同字，所以另給一份稅務帳 template。
                // 2026-12-09：開始時間後接「(含 n 家分支機構)」（`BranchCount` 的 paren 變體）。
                // 管理帳也走 `template`，值由 OC 供空字串（分支機構費不適用）；0 家同樣是空字串，整段不顯示。
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "{name}\(TemplateVariableConcept.accountingStart.placeholder())\(TemplateVariableConcept.branchCount.placeholder(variant: "paren"))",
                    taxAccountTemplate: "稅務申報服務\(TemplateVariableConcept.accountingStart.placeholder())\(TemplateVariableConcept.branchCount.placeholder(variant: "paren"))"
                ))
        }
    }

    public static var accountingReform: Self {
        get{
            .init(
                type: "AccountingReform",
                name: "帳務整理作業",
                taxAccountName: "稅務整理作業",
                alias: "整帳",
                primary: false,
                tags: [
                    "ServiceItem/AccountingReform"
                ],
                workItems: [
                    .init(type: "accountingReform", content: "帳務整理作業"),
                ],
                // 1150917 母版兩個帳別的酬金列都寫「整理費(期間)」，不是服務項目名稱，
                // 所以這裡不帶 `{name}`。`name` / `taxAccountName` 仍供其它呈現用（整帳不進服務範圍）。
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "整理費\(TemplateVariableConcept.reformPeriod.placeholder())"
                ))
        }
    }

    /// 一次性專案專用的獨立整帳卡（上游 `QuotingAggregate.ServiceItemType.projectAccountingReform`）。
    ///
    /// 與 `accountingReform` 是兩張不同的卡，差別在上游：那張恆掛在記帳卡之下、不進服務範圍；
    /// 這張不掛母卡、進服務範圍但**只印名稱**。
    ///
    /// **刻意不給 `term` / `scopeTerms`**：上游把它分類為 `.introOnly`，沒有 scopeTerm 時
    /// 渲染端只印標題那一行 —— 這正是產品要的「單純印名稱」。給了 term 反而會多印一段。
    ///
    /// **`workItems` 不可省略**：上游 `GetServiceScope` 會逐一 `serviceItem.workItem(type:)`，
    /// 查無即 throw，而那一步發生在讀 presentation 之前。「服務範圍不印條列」是呈現層的事，
    /// 不代表這裡可以不宣告 workItem。
    public static var projectAccountingReform: Self {
        get {
            .init(
                type: "ProjectAccountingReform",
                name: "帳務整理作業(專案)",
                alias: "專案整帳",
                primary: false,
                tags: [
                    "ServiceItem/ProjectAccountingReform"
                ],
                // type 是專屬的 `projectAccountingReform`，**不與 AccountingReform 共用**：
                // 共用會讓上游 checkDuplicateWorkItemTypesWithinBundle 擋掉「同 bundle 兩張整帳」，
                // 而那條限制業務上沒人要求過，純粹是 workItem 撞名的副作用。
                workItems: [
                    .init(type: "projectAccountingReform", content: "專案帳務整理作業"),
                ],
                // 酬金列寫「整理費(專案)(期間)」，比照整帳的「整理費(期間)」，不帶服務名稱（2026-10-05 業務裁定）。
                // variant "project" 不可省略：上游算兩個 key —— `ReformPeriod`（給 accountingReform）
                // 與 `ReformPeriod|project`（給本卡）。寫成不帶 variant 的 `%ReformPeriod%`，
                // 跨 bundle 同時存在兩張整帳時，本卡的酬金名稱會靜默取到另一張的期間。
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "整理費(專案)\(TemplateVariableConcept.reformPeriod.placeholder(variant: "project"))"
                ))
        }
    }

    public static var financialComplianceAudit: Self {
        get {
            .init(
                type: "FinancialComplianceAudit",
                name: "財務報表查核簽證",
                alias: "財簽",
                primary: true,
                term: "主要係依照「審計準則」查核財務報表是否依照「企業會計準則」編製並出具財務簽證查核報告，內容包括會計師查核報告書、財務報表、財務報表附註及相關財務資訊等項目。",
                tags: [
                    "ServiceItem/FinancialComplianceAudit",
                ],
                workItems: [
                    .init(type: "financialComplianceAudit", content: "財務報表查核簽證"),
                ],
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "\(TemplateVariableConcept.financialComplianceAuditStartYear.placeholder()){name}"
                ))
        }
    }

    public static var taxComplianceAudit: Self {
        get {
            .init(
                type: "TaxComplianceAudit",
                name: "營利事業所得稅查核簽證",
                alias: "稅簽",
                primary: true,
                tags: [
                    "ServiceItem/TaxComplianceAudit",
                ],
                workItems: [
                    .init(type: "taxComplianceAudit", content: "營利事業所得稅查核簽證"),
                ],
                scopeTerms: [
                    .init(
                        name: "營利事業所得稅查核簽證",
                        content: "主要係包括執行營利事業所得稅結算申報程序及依照「所得稅法」規定進行會計師查核簽證作業及國稅局查核事項協助。"
                    ),
                ],
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "\(TemplateVariableConcept.taxComplianceAuditStartYear.placeholder()){name}"
                ))
        }
    }

    /// 「營利事業所得稅查核簽證 + 未分配盈餘查核簽證」變體。
    /// 與既有 `taxComplianceAudit` 在 caller 端視為兩個獨立 ServiceItemType：
    /// - 純 `taxComplianceAudit`：行號（獨資合夥）等無法人盈餘可分配的情境
    /// - 本變體：一般公司型態
    ///
    /// 設計細節：
    /// - **`tags` 沿用 `ServiceItem/TaxComplianceAudit`**：下游 contractNoteManager / paymentItemManager 既有
    ///   tag-based matching（uniqueCode 5 / 6 / 12 / 13 / 2 等 entry 都以 `ServiceItem/TaxComplianceAudit` 觸發）
    ///   不需動，本變體會 inherit 相同 ContractNote / PaymentItem 補充說明（業務拍板：兩 type 補充說明永遠一致）。
    /// - **`workItems` 拆兩個**：`taxComplianceAudit` + `undistributedEarningsAudit`，與既有「純」變體的單一
    ///   workItem 結構不同（這是兩 type 在語意上的真正差異點）。
    /// - **`paymentItemNameFormat.template` 共用** `\(TemplateVariableConcept.taxComplianceAuditStartYear.placeholder()){name}`：年份 placeholder 對兩
    ///   變體都適用；{name} 自然 resolve 為本 ServiceItem 的 `name`（即「...與未分配盈餘查核簽證」全名）。
    public static var taxComplianceAuditAndUndistributedEarningsAudit: Self {
        get {
            .init(
                type: "TaxComplianceAuditAndUndistributedEarningsAudit",
                name: "營利事業所得稅查核簽證與未分配盈餘查核簽證",
                alias: "稅簽",
                primary: true,
                tags: [
                    "ServiceItem/TaxComplianceAudit",
                ],
                workItems: [
                    .init(type: "taxComplianceAudit", content: "營利事業所得稅查核簽證"),
                    .init(type: "undistributedEarningsAudit", content: "未分配盈餘查核簽證"),
                ],
                scopeTerms: [
                    .init(
                        name: "營利事業所得稅查核簽證",
                        content: "主要係包括執行營利事業所得稅結算申報程序及依照「所得稅法」規定進行會計師查核簽證作業及國稅局查核事項協助。"
                    ),
                    .init(
                        name: "未分配盈餘查核簽證",
                        content: "主要係未分配盈餘結算申報與查核。"
                    ),
                ],
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "\(TemplateVariableConcept.taxComplianceAuditStartYear.placeholder()){name}"
                ))
        }
    }

    /// 暫繳簽證：對「年度中暫繳申報」做簽證。workItem 完全複用記帳的
    /// `provisionalIncomeTaxReturnFiling`（type 與文案皆同），業務上與「記帳含暫繳申報 workItem」
    /// 同 bundle 互斥（invariant 在 OpportunityContext AuditQuoting）。
    /// 無 term / scopeTerms：服務範圍呈現「名稱＋條列 workItem」（同 CTP 的 workItems-only 模式）。
    public static var provisionalIncomeTaxAudit: Self {
        get {
            .init(
                type: "ProvisionalIncomeTaxAudit",
                name: "暫繳簽證",
                alias: "暫繳簽證",
                primary: true,
                tags: [
                    "ServiceItem/ProvisionalIncomeTaxAudit",
                ],
                workItems: [
                    .init(type: "provisionalIncomeTaxReturnFiling", content: "年度中暫繳申報"),
                ],
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "\(TemplateVariableConcept.provisionalIncomeTaxAuditStartYear.placeholder())之{name}"
                ))
        }
    }

    /// 產業創新條例第 23 條之 3 申報：客戶做實質投資（多為購置機器設備）時，把投資金額自未分配盈餘
    /// 減除的申報作業（上游 `QuotingAggregate.ServiceItemType.industrialInnovationUndistributedEarningsFiling`）。
    ///
    /// 文案依 Notion PBI「新增 產業創新條例 23-3 服務項目」中已與台中所客服確認的截圖：
    /// - `name` 會進服務範圍前言的 `%ServiceItemNames%`（「…辦理有關產業創新條例第23條之3規定相關申報作業之專業服務」），
    ///   所以用全名；卡片標題用 `alias`。
    /// - 服務範圍是「粗體標題＋一段說明」，即 `scopeTerms` 逐節印（上游分類為 `.termPerSection`，與稅簽同形）。
    /// - 酬金列：「產業創新條例第23條之3規定相關申報作業-115年未分配盈餘申報」，年度由範本變數帶入。
    public static var industrialInnovationUndistributedEarningsFiling: Self {
        get {
            .init(
                type: "IndustrialInnovationUndistributedEarningsFiling",
                name: "產業創新條例第23條之3規定相關申報作業",
                alias: "產業創新條例23-3申報",
                primary: true,
                tags: [
                    "ServiceItem/IndustrialInnovationUndistributedEarningsFiling",
                ],
                workItems: [
                    .init(type: "industrialInnovationUndistributedEarningsFiling", content: "產業創新條例23-3申報"),
                ],
                scopeTerms: [
                    .init(
                        name: "產業創新條例第23條之3規定相關申報作業",
                        content: "公司或有限合夥事業適用產業創新條例第23條之3規定，填具「未分配盈餘實質投資明細表」及「產業創新條例申報減免稅額通報表」申報作業。"
                    ),
                ],
                paymentItemNameFormat: PaymentItemNameFormat(
                    template: "{name}-\(TemplateVariableConcept.industrialInnovationUndistributedEarningsYear.placeholder())未分配盈餘申報"
                ))
        }
    }

    public static var cashierOperation: Self {
        get {
            .init(
                type: "CashierOperation",
                name: "出納事務整理作業",
                alias: "出納",
                primary: true,
                term: "由 貴公司委託出納事務相關整理作業，包括以下內容：",
                tags: [
                    "ServiceItem/CashierOperation"
                ],
                workItems: [
                    .init(type: "accountsReceivablePayablePostingAndOffsetting", content: "應收、應付款項立帳、沖銷及科目餘額編製"),
                    .init(type: "onlineBankingPaymentAggregator", content: "整理、彙總及輸入網銀付款資料"),
                ])
        }
    }

    public static var payrollSupportOperation: Self {
        get {
            .init(
                type: "PayrollSupportOperation",
                name: "薪資人力支援作業 - 10人以內",
                alias: "薪資",
                primary: true,
                term: "由 貴公司委託薪資人力相關支援作業，包括以下內容：",
                tags: [
                    "ServiceItem/PayrollSupportOperation"
                ],
                workItems: [
                    .init(
                        type: "monthlyPayrollReviewOperation",
                        content: "每月薪資複核作業",
                        subItems: [
                            "員工出、缺勤之薪資複核",
                            "薪資表、薪資條製作",
                            "薪資扣繳稅款及二代健保繳費計算作業",
                        ]
                    ),
                    .init(
                        type: "laborInsuranceOperation",
                        content: "每月勞、健保及勞工退休金作業",
                        subItems: [
                            "勞、健保及勞工退休金之核算",
                            "員工加、退保及調整作業",
                        ]
                    ),
                    // 1150917 母版：「二代健保申報作業。(註五)」—— 註五是補充保費那條備註（uniqueCode 7）。
                    // 號碼由讀取端依最終清單現算；沒加購補充保費時那條備註不在清單上，引用整段消失。
                    .init(
                        type: "secondGenerationNationalHealthInsuranceFiling",
                        content: "二代健保申報作業{noteRef}",
                        noteReference: .init(contractNoteUniqueCode: "7", template: "(註{noteNo})")
                    ),
                    .init(type: "annualInsurancePaymentCertificate", content: "提供年度保險費繳納證明單"),
                    .init(type: "severancePayCalculation", content: "資遣費計算"),
                ],
                // 酬金列不帶人數級距（2026-10-05 業務裁定）：服務範圍標題是「薪資人力支援作業 - 10人以內」，
                // 酬金只寫「薪資人力支援作業」，所以酬金另給 template、不用 `{name}`。
                paymentItemNameFormat: PaymentItemNameFormat(template: "薪資人力支援作業"))
        }
    }

    // TODO: 等下游 enum 新增對應 case 再恢復
//    public static var settlementReview: Self {
//        get {
//            .init(
//                type: "SettlementReview",
//                name: "結算覆核",
//                alias: "覆核",
//                primary: false,
//                tags: [
//                    "ServiceItem/SettlementReview"
//                ])
//        }
//    }

    public static var customized: Self {
        get {
            .init(
                type: "Customized",
                name: "自訂",
                alias: "自訂",
                primary: true,
                tags: [
                    "ServiceItem/Customized"
                ],
                workItems: [
                    .init(type: "customized", content: "自訂"),
                ])
        }
    }

    /// 工商登記服務項目(目錄/預設版)。
    ///
    /// 酬金名稱模板固定為 `{name}`（工商登記處理作業），不因組織型態變化。
    public static var companyRegistration: Self {
        get {
            companyRegistration(for: .companyLimitedByShares)
        }
    }

    /// 依組織型態回傳工商登記服務項目。酬金名稱不再依組織型態/資本額/地區/股東人數變化
    /// （這些案件細節改由報價單備註一承載，見 QCM ContractNoteManager uniqueCode "15"）；
    /// 保留 `organizationType` 參數是為了不動呼叫端簽名（OC `WhenCompanyRegistrationAdded` 沿用既有呼叫）。
    public static func companyRegistration(for organizationType: OrganizationType) -> Self {
        companyRegistration(paymentItemNameFormat: PaymentItemNameFormat(template: "{name}"))
    }

    /// 工商登記服務項目骨架(共用):帶入算好的 `paymentItemNameFormat`。
    private static func companyRegistration(paymentItemNameFormat: PaymentItemNameFormat) -> Self {
        .init(
            type: "CompanyRegistration",
            name: "工商登記處理作業",
            alias: "工商登記",
            primary: true,
            term: "由 貴公司委託本事務所代理承辦相關工商登記，包括以下內容：",
            tags: [
                "ServiceItem/CompanyRegistration"
            ],
            workItems: [
                // 行號（獨資合夥）依商業登記法向地方政府辦商業登記，不是向經濟部辦公司登記 → A/B 改印行號用字
                // （消費端以 `WorkItem.displayContent(for:organizationType:)` 分流）。
                .init(type: "companyNameAndBusinessScopeReservation", content: "公司名稱預查", soleProprietorshipOrPartnershipContent: "商業登記名稱預查"),
                .init(type: "economicMinistryRegistration", content: "公司設立登記", soleProprietorshipOrPartnershipContent: "商業設立登記"),
                .init(type: "regulationsGoverningAuditingAndAttestationCertification", content: "設立資本額查核簽證"),
                .init(type: "antiMoneyLaunderingCertification", content: "防洗錢查核簽證"),
                .init(type: "exporterImporterRegistration", content: "國貿局進出口登記"),
                .init(type: "companyRegistration", content: "國稅局營業登記"),
                .init(type: "uniformInvoicePurchasing", content: "國稅局購票證申報"),
                .init(type: "ctpOfCompanyRegistration", content: "經濟部CTP申報事宜"),
                // 只有行號可選（OC 端 organizationType 限制＋前端只對行號顯示）；與 uniformInvoicePurchasing 互斥。
                .init(type: "smallScaleUniformInvoiceExemption", content: "申請小規模免用統一發票"),
            ],
            paymentItemNameFormat: paymentItemNameFormat)
    }

    // MARK: 附加服務項目
    public static var ctp: Self {
        get {
            .init(
                type: "Ctp",
                name: "年度CTP申報",
                alias: "CTP",
                primary: true,
                tags: [
                    "ServiceItem/Ctp"
                ],
                workItems: [
                    .init(type: "ctp", content: "年度CTP申報"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代辦年度CTP申報(每年3月；加收{price}元/家){noteRef}",
                    requiresCount: false,
                    noteReference: .init(contractNoteUniqueCode: "1", template: "(註{noteNo})")
                )))
        }
    }

    public static var assistanceAnnualSupplementaryPremiumDeductionDetailsReporting: Self {
        get {
            .init(
                type: "AssistanceAnnualSupplementaryPremiumDeductionDetailsReporting",
                name: "年度補充保費扣費明細彙報",
                alias: "補充保費",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceAnnualSupplementaryPremiumDeductionDetailsReporting"
                ],
                workItems: [
                    .init(type: "assistanceAnnualSupplementaryPremiumDeductionDetailsReporting", content: "年度補充保費扣費明細彙報"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代辦年度補充保費扣費明細彙報(每年1月；加收{price}元/家{noteRef})",
                    requiresCount: false,
                    noteReference: .init(contractNoteUniqueCode: "7", template: "；註{noteNo}")
                )))
        }
    }

    // TODO: 等下游 enum 新增對應 case 再恢復
//    public static var assistanceRegistrationByJWServiceItem: Self {
//        get {
//            .init(
//                type: "AssistanceRegistrationByJWServiceItem",
//                name: "經濟部設立登記",
//                alias: "經濟部設立",
//                primary: true,
//                tags: [
//                    "ServiceItem/AssistanceRegistrationByJWServiceItem"
//                ])
//        }
//    }

    public static var assistanceWithCompanyCertificationApplication: Self {
        get {
            .init(
                type: "AssistanceWithCompanyCertificationApplication",
                name: "代辦工商憑證申請",
                alias: "工商憑證",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithCompanyCertificationApplication"
                ],
                workItems: [
                    .init(type: "assistanceWithCompanyCertificationApplication", content: "代辦工商憑證申請"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代辦工商憑證申請(加收{price}元)",
                    requiresCount: false
                )))
        }
    }

    public static var assistanceWithCompanySeal: Self {
        get {
            .init(
                type: "AssistanceWithCompanySeal",
                name: "代刻公司章(大章)",
                alias: "公司章(大章)",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithCompanySeal"
                ],
                workItems: [
                    .init(type: "assistanceWithCompanySeal", content: "代刻公司章(大章)"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代刻公司章(大章) {count} 枚(加收{price}元)",
                    requiresCount: true
                )))
        }
    }

    public static var assistanceWithChairmanSeal: Self {
        get {
            .init(
                type: "AssistanceWithChairmanSeal",
                name: "代刻負責人章(小章)",
                alias: "負責人章(小章)",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithChairmanSeal"
                ],
                workItems: [
                    .init(type: "assistanceWithChairmanSeal", content: "代刻負責人章(小章)"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代刻負責人章(小章) {count} 枚(加收{price}元)",
                    requiresCount: true
                )))
        }
    }

    public static var assistanceWithCompanyConvenienceSeal: Self {
        get {
            .init(
                type: "AssistanceWithCompanyConvenienceSeal",
                name: "代刻公司便章(大)",
                alias: "便章(大)",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithCompanyConvenienceSeal"
                ],
                workItems: [
                    .init(type: "assistanceWithCompanyConvenienceSeal", content: "代刻公司便章(大)"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代刻公司便章(大)各 {count} 枚(加收{price}元)",
                    requiresCount: true
                )))
        }
    }

    public static var assistanceWithChairmanConvenienceSeal: Self {
        get {
            .init(
                type: "AssistanceWithChairmanConvenienceSeal",
                name: "代刻公司便章(小)",
                alias: "便章(小)",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithChairmanConvenienceSeal"
                ],
                workItems: [
                    .init(type: "assistanceWithChairmanConvenienceSeal", content: "代刻公司便章(小)"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代刻公司便章(小)各 {count} 枚(加收{price}元)",
                    requiresCount: true
                )))
        }
    }

    public static var assistanceWithInvoiceSeal: Self {
        get {
            .init(
                type: "AssistanceWithInvoiceSeal",
                name: "代刻發票章",
                alias: "發票章",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithInvoiceSeal"
                ],
                workItems: [
                    .init(type: "assistanceWithInvoiceSeal", content: "代刻發票章"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代刻發票章 {count} 枚(加收{price}元)",
                    requiresCount: true
                )))
        }
    }

    public static var assistanceWithLaborAndHealthInsuranceInsuredUnitSetting: Self {
        get {
            .init(
                type: "AssistanceWithLaborAndHealthInsuranceInsuredUnitSetting",
                name: "代辦勞健保投保單位設立",
                alias: "勞健保設立",
                primary: true,
                tags: [
                    "ServiceItem/AssistanceWithLaborAndHealthInsuranceInsuredUnitSetting"
                ],
                workItems: [
                    .init(type: "assistanceWithLaborAndHealthInsuranceInsuredUnitSetting", content: "代辦勞健保投保單位設立"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "代辦勞健保投保單位設立(加收{price}元)",
                    requiresCount: false
                )))
        }
    }

    public static var ownerOccupiedResidencePartForBusinessApplication: Self {
        get {
            .init(
                type: "OwnerOccupiedResidencePartForBusinessApplication",
                name: "自用住宅申請部分供營業用",
                alias: "自住供營業",
                primary: true,
                tags: [
                    "ServiceItem/OwnerOccupiedResidencePartForBusinessApplication"
                ],
                workItems: [
                    .init(type: "ownerOccupiedResidencePartForBusinessApplication", content: "自用住宅申請部分供營業用"),
                ],
                additionalServiceNameStrategy: .embedsPrice(AdditionalServiceNameFormat(
                    template: "自用住宅申請部分供營業用(加收{price}元)",
                    requiresCount: false
                )))
        }
    }
}


