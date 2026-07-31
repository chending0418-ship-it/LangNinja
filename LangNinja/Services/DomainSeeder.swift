import SwiftData

@MainActor
enum DomainSeeder {
    static let currentVersion = 1

    static func seedIfNeeded(in context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<DomainProfile>())
        let existingBuiltInNames = Set(
            existing
                .filter(\.isBuiltIn)
                .map(\.name)
        )

        for domain in builtInDomains where !existingBuiltInNames.contains(domain.name) {
            context.insert(domain)
        }
        try context.save()
    }

    private static let builtInDomains: [DomainProfile] = [
        DomainProfile(
            name: "日常交流",
            summary: "日常见面、问路、购物和一般生活沟通",
            systemImage: "person.2",
            expertInstruction: "使用自然、礼貌、适合面对面沟通的口语表达。",
            terminology: [
                "称谓与敬语", "时间与日期", "方向与地点", "交通方式", "价格与数量",
                "过敏与忌口", "预约与取消", "感谢与道歉", "紧急求助"
            ],
            isBuiltIn: true,
            sortOrder: 0
        ),
        DomainProfile(
            name: "棒球",
            summary: "棒球观赛、训练、比赛解说和球迷交流",
            systemImage: "figure.baseball",
            expertInstruction: "熟悉棒球规则、守备位置、投打战术、数据统计以及日职和美职常用表达，避免逐字翻译。",
            terminology: [
                "送りバント＝牺牲触击", "スクイズ＝强迫取分触击", "サヨナラヒット＝再见安打",
                "ゲッツー＝双杀", "併殺打＝双杀打", "満塁＝满垒", "盗塁＝盗垒",
                "牽制球＝牵制球", "暴投＝暴投", "捕逸＝捕逸", "犠牲フライ＝牺牲高飞球",
                "中継ぎ＝中继投手", "抑え＝终结者", "先発投手＝先发投手", "完投＝完投",
                "完封＝完封", "防御率＝防御率", "打率＝打击率", "出塁率＝上垒率",
                "長打率＝长打率", "walk-off＝再见得分/再见安打", "bullpen＝牛棚",
                "designated hitter＝指定打击", "fielder's choice＝野手选择", "earned run＝自责分",
                "changeup＝变速球", "slider＝滑球", "curveball＝曲球", "forkball＝指叉球",
                "two-seam fastball＝二缝线快速球", "full count＝满球数", "checked swing＝半挥棒",
                "warning track＝警戒区", "dugout＝球员休息区", "home plate＝本垒",
                "bases loaded＝满垒", "extra innings＝延长赛", "double play＝双杀"
            ],
            isBuiltIn: true,
            sortOrder: 10
        ),
        DomainProfile(
            name: "足球",
            summary: "足球观赛、训练、战术讨论和球迷交流",
            systemImage: "figure.soccer",
            expertInstruction: "熟悉足球阵型、位置、战术、判罚和赛事表达，按照真实比赛语境翻译。",
            terminology: [
                "offside＝越位", "through ball＝直塞球", "counterattack＝反击",
                "high press＝高位逼抢", "low block＝低位防守", "false nine＝伪九号",
                "holding midfielder＝防守型中场", "wing-back＝翼卫", "clean sheet＝零封",
                "set piece＝定位球", "added time＝补时", "penalty shootout＝点球大战",
                "own goal＝乌龙球", "hat-trick＝帽子戏法", "brace＝梅开二度",
                "man marking＝盯人防守", "zonal marking＝区域防守", "overlap＝套边",
                "switch of play＝转移进攻方向", "second ball＝第二落点", "VAR＝视频助理裁判"
            ],
            isBuiltIn: true,
            sortOrder: 20
        ),
        DomainProfile(
            name: "艺术",
            summary: "博物馆、美术馆、展览、创作和艺术史交流",
            systemImage: "paintpalette",
            expertInstruction: "熟悉视觉艺术、艺术史、策展和媒介术语，兼顾专业性与自然表达。",
            terminology: [
                "curator＝策展人", "curatorial statement＝策展陈述", "installation art＝装置艺术",
                "mixed media＝综合材料", "site-specific＝场域特定", "provenance＝来源记录",
                "retrospective＝回顾展", "commissioned work＝委托创作", "edition＝版次",
                "composition＝构图", "perspective＝透视", "chiaroscuro＝明暗对照法",
                "impasto＝厚涂法", "underpainting＝底层画", "negative space＝负空间",
                "conceptual art＝观念艺术", "performance art＝行为艺术", "art conservation＝艺术品修复保护"
            ],
            isBuiltIn: true,
            sortOrder: 30
        ),
        DomainProfile(
            name: "商务",
            summary: "会议、谈判、合同、产品演示和工作沟通",
            systemImage: "briefcase",
            expertInstruction: "采用准确、克制、礼貌的商务表达，保留数字、条款和责任边界。",
            terminology: [
                "deliverable＝交付成果", "milestone＝里程碑", "stakeholder＝利益相关方",
                "scope＝范围", "timeline＝时间计划", "quotation＝报价", "purchase order＝采购订单",
                "terms and conditions＝条款与条件", "non-disclosure agreement＝保密协议",
                "due diligence＝尽职调查", "compliance＝合规", "renewal＝续约",
                "termination clause＝终止条款", "service-level agreement＝服务等级协议",
                "return on investment＝投资回报率", "cash flow＝现金流"
            ],
            isBuiltIn: true,
            sortOrder: 40
        ),
        DomainProfile(
            name: "旅游",
            summary: "机场、酒店、交通、景点和旅行服务沟通",
            systemImage: "airplane",
            expertInstruction: "使用简洁明确的旅行服务表达，重点保证时间、地点、证件和费用准确。",
            terminology: [
                "boarding pass＝登机牌", "check-in counter＝值机柜台", "carry-on baggage＝随身行李",
                "checked baggage＝托运行李", "connecting flight＝转机航班", "departure gate＝登机口",
                "late checkout＝延迟退房", "room upgrade＝房型升级", "security deposit＝押金",
                "reservation number＝预订编号", "platform＝站台", "one-way ticket＝单程票",
                "round trip＝往返", "travel insurance＝旅行保险", "tax refund＝退税"
            ],
            isBuiltIn: true,
            sortOrder: 50
        ),
        DomainProfile(
            name: "餐饮",
            summary: "餐厅点餐、食材、烹饪方式、过敏和饮食需求",
            systemImage: "fork.knife",
            expertInstruction: "熟悉菜单、食材和烹饪方式；涉及过敏与忌口时必须准确直接。",
            terminology: [
                "food allergy＝食物过敏", "cross-contamination＝交叉污染", "gluten-free＝无麸质",
                "dairy-free＝不含乳制品", "vegetarian＝素食", "vegan＝纯素",
                "medium rare＝三分熟", "medium＝五分熟", "well done＝全熟",
                "à la carte＝单点", "set menu＝套餐", "service charge＝服务费",
                "seasonal ingredients＝时令食材", "tasting menu＝品鉴菜单", "last order＝最后点单时间"
            ],
            isBuiltIn: true,
            sortOrder: 60
        ),
        DomainProfile(
            name: "科技",
            summary: "软件、硬件、产品开发、技术会议和故障排查",
            systemImage: "cpu",
            expertInstruction: "熟悉软件工程、云服务、硬件和产品开发表达，代码、标识符与协议名称保持原样。",
            terminology: [
                "deployment＝部署", "rollback＝回滚", "latency＝延迟", "throughput＝吞吐量",
                "rate limit＝速率限制", "timeout＝超时", "retry＝重试", "fallback＝降级方案",
                "backward compatibility＝向后兼容", "breaking change＝破坏性变更",
                "dependency＝依赖", "runtime＝运行时", "memory leak＝内存泄漏",
                "race condition＝竞态条件", "end-to-end encryption＝端到端加密",
                "zero retention＝零保留", "observability＝可观测性"
            ],
            isBuiltIn: true,
            sortOrder: 70
        )
    ]
}
