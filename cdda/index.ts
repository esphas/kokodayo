
type Tool = {
    important?: boolean
    volumn: number
    weight: number
    length: number
    usage: string[]
    functionality: {
        [key: string]: number
    }
}

const allTools: Record<string, Tool> = {
    灰度匕首: {
        important: true,
        volumn: 80, weight: 170, length: 29,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 16, 切割: 2, 精工切割: 1, },
    },
    锤子: {
        volumn: 320, weight: 570, length: 25,
        usage: ['撬开'],
        functionality: { 锤打: 3, 精工锤打: 1, 撬棍: 1, 撬钉: 1, },
    },
    短柄斧: {
        volumn: 1000, weight: 910, length: 38,
        usage: ['树干劈成原木', '砍倒树木', '加工原木', '铭刻物品', '切割物品'],
        functionality: { 伐木: 2, 屠宰: 16, 切割: 1, 锤打: 2, 精工锤打: 1, },
    },
    野外餐具: {
        volumn: 2100, weight: 520, length: 15,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1, 食物烹调: 3, },
    },
    猎刀: {
        volumn: 100, weight: 120, length: 20,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 30, 切割: 2, 精工切割: 1, },
    },
    小折刀: {
        volumn: 10, weight: 20, length: 2,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 11, 切割: 2, 精工切割: 1, },
    },
    铁锅: {
        volumn: 3700, weight: 1000, length: 19,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1, 食物烹调: 3 },
    },
    铸铁煎锅: {
        volumn: 2940, weight: 2430, length: 41,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1, 食物烹调: 3, 锤打: 1, },
    },
    铜制煎锅: {
        volumn: 3000, weight: 630, length: 35,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1, 食物烹调: 3, },
    },
    水浴锅: {
        volumn: 25400, weight: 4080, length: 45,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1, 食物烹调: 3, },
    },
    螺丝刀: {
        volumn: 40, weight: 170, length: 12,
        usage: ['拆卸模组'],
        functionality: { 拧动螺丝: 1, },
    },
    螺丝刀组: {
        volumn: 50, weight: 340, length: 28,
        usage: ['拆卸模组'],
        functionality: { 拧动螺丝: 1, 精工拧动螺丝: 1, },
    },
    小型可调扳手: {
        volumn: 20, weight: 110, length: 15,
        usage: [],
        functionality: { 扳动螺栓: 1, 精工扳动螺栓: 1, },
    },
    可调扳手: {
        volumn: 70, weight: 420, length: 25,
        usage: [],
        functionality: { 扳动螺栓: 2, 精工扳动螺栓: 1, },
    },
    大型可调扳手: {
        volumn: 250, weight: 1900, length: 46,
        usage: [],
        functionality: { 扳动螺栓: 2, 轮胎紧固: 1, },
    },
    无线冲击扳手: {
        volumn: 1280, weight: 3250, length: 22,
        usage: [],
        functionality: { 扳动螺栓: 2, 轮胎紧固: 1, },
    },
    简易砍刀: {
        volumn: 2000, weight: 580, length: 50,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: -27, 切割: 2, 割草: 1, },
    },
    医用剪刀: {
        volumn: 100, weight: 50, length: 14,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 2, 切割: 2, 面料切割: 1, },
    },
    办公室剪刀: {
        volumn: 90, weight: 50, length: 18,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 3, 切割: 2, 面料切割: 1, },
    },
    厨刀: {
        volumn: 200, weight: 140, length: 30,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 22, 切割: 2, 精工切割: 1, },
    },
    面包刀: {
        volumn: 200, weight: 140, length: 30,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 22, 切割: 2, 精工切割: 1, },
    },
    牛排刀: {
        volumn: 100, weight: 110, length: 25,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 15, 切割: 2, 精工切割: 1, },
    },
    削皮刀: {
        volumn: 100, weight: 110, length: 25,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 15, 切割: 2, 精工切割: 1, },
    },
    美工刀: {
        volumn: 20, weight: 20, length: 10,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 7, 切割: 2, 精工切割: 2, 面料切割: 1, },
    },
    手钳: {
        volumn: 110, weight: 230, length: 17,
        usage: [],
        functionality: { 扳动螺栓: 1 },
    },
    棉布片: {
        volumn: 10, weight: 10, length: 0,
        usage: ['清洗硬物', '疗伤'],
        functionality: { 筛选: 1, 筛滤: 1, },
    },
    滤网: {
        volumn: 500, weight: 320, length: 0,
        usage: [],
        functionality: { 筛选: 2, 筛滤: 1, 扬谷: 1, },
    },
    多功能工具: {
        volumn: 70, weight: 250, length: 12,
        usage: ['拆卸模组', '铭刻物品', '切割物品'],
        functionality: { 屠宰: 7, 切割: 2, 金属锯切: 1, 木材锯切: 1, 拧动螺丝: 1, 扳动螺栓: 1, },
    },
    瑞士军刀: {
        volumn: 60, weight: 120, length: 9,
        usage: ['拆卸模组', '铭刻物品', '切割物品'],
        functionality: { 屠宰: 8, 切割: 2, 锥钻: 1, 金属锯切: 1, 木材锯切: 1, 拧动螺丝: 1, },
    },
    套筒螺丝刀组: {
        volumn: 500, weight: 340, length: 28,
        usage: ['拆卸模组'],
        functionality: { 拧动螺丝: 1, 扳动螺栓: 1, 精工扳动螺栓: 1, },
    },
    缝纫套件: {
        volumn: 390, weight: 190, length: 6,
        usage: ['铭刻物品', '修理', '切割物品'],
        functionality: { 切割: 2, 面料切割: 1, 缝纫: 3, },
    },
    园艺铲: {
        volumn: 500, weight: 280, length: 25,
        usage: ['挖坑', '挖排水坑', '填坑/夯实地面', '翻耕土壤', '铭刻物品', '切割物品'],
        functionality: { 屠宰: -4, 切割: 2, 挖掘: 1, },
    },
    工兵铲: {
        volumn: 1000, weight: 450, length: 23,
        usage: ['清理瓦砾', '挖坑', '挖排水坑', '填坑/夯实地面', '翻耕土壤', '铭刻物品', '切割物品'],
        functionality: { 屠宰: -8, 食物烹调: 1, 切割: 1, 挖掘: 3, },
    },
    铁锹: {
        volumn: 3500, weight: 2030, length: 140,
        usage: ['清理瓦砾', '挖坑', '挖排水坑', '填坑/夯实地面', '翻耕土壤'],
        functionality: { 屠宰: -70, 食物烹调: 1, 挖掘: 3, },
    },
    乙炔焊炬: {
        volumn: 4000, weight: 5240, length: 39,
        usage: ['切割金属'],
        functionality: { 焊接: 2, },
    },
    电动钻机: {
        volumn: 750, weight: 2720, length: 22,
        usage: ['拆卸模组', '插入/拔出'],
        functionality: { 拧动螺丝: 1, 钻孔: 3, },
    },
    无线电钻: {
        volumn: 1130, weight: 3070, length: 22,
        usage: [],
        functionality: { 拧动螺丝: 1, 钻孔: 3, },
    },
    钢锯: {
        volumn: 1000, weight: 950, length: 30,
        usage: ['切割金属', '锯短枪管'],
        functionality: { 屠宰: -90, 金属锯切: 2, 精工金属锯切: 1, 木材锯切: 1 },
    },
    弓锯: {
        volumn: 3500, weight: 750, length: 88,
        usage: ['树干劈成原木', '砍倒树木', '加工原木', '锯短枪托'],
        functionality: { 屠宰: -90, 伐木: 2, 木材锯切: 2 },
    },
    角磨机: {
        volumn: 2130, weight: 3130, length: 12,
        usage: ['切割金属', '接入/管理电网', '锯短枪管'],
        functionality: { 金属锯切: 10, 研磨: 2 },
    },
    金属锉刀组: {
        volumn: 250, weight: 80, length: 13,
        usage: [],
        functionality: { 锉工: 2, 研磨: 2 },
    },
    金属水泥刮刀: {
        volumn: 400, weight: 360, length: 15,
        usage: [],
        functionality: { 平整: 2 },
    },
    开箱刀: {
        volumn: 20, weight: 20, length: 12,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 8, 切割: 2, 面料切割: 1 },
    },
    砂纸: {
        volumn: 50, weight: 10, length: 0,
        usage: [],
        functionality: { 锉工: 1 },
    },
    烧水壶: {
        volumn: 3210, weight: 510, length: 19,
        usage: ['加热固体/液体'],
        functionality: { 煮沸: 2, 化工制造: 1, 敞口容器: 1 },
    },
    锁定钳: {
        volumn: 220, weight: 320, length: 18,
        usage: [],
        functionality: { 夹具: 1, 扳动螺栓: 1 },
    },
    套筒扳手组: {
        volumn: 1200, weight: 1300, length: 25,
        usage: [],
        functionality: { 扳动螺栓: 2, 精工扳动螺栓: 1 },
    },
    往复锯: {
        volumn: 3380, weight: 2350, length: 14,
        usage: ['切割金属', '加工原木', '接入/管理电网', '锯短枪管', '锯短枪托'],
        functionality: { 金属锯切: 3, 木材锯切: 2 },
    },
    屠宰套件: {
        volumn: 800, weight: 1170, length: 40,
        usage: ['铭刻物品', '切割物品'],
        functionality: { 屠宰: 37, 切割: 2, 精工切割: 1, },
    },
    研钵和杵: {
        volumn: 1000, weight: 1630, length: 12,
        usage: ['加热液体'],
        functionality: { 煮沸: 2, 敞口容器: 1, 精工研磨: 1, 锤打: 1 },
    },
    针铰刀: {
        volumn: 20, weight: 80, length: 13,
        usage: [],
        functionality: { 铰孔: 2 },
    },
    橡胶软管: {
        volumn: 500, weight: 540, length: 24,
        usage: ['抽取'],
        functionality: { 抽取: 1 },
    },
    撬棍: {
        volumn: 520, weight: 1460, length: 46,
        usage: ['撬开'],
        functionality: { 锤打: 1, 撬棍: 3, 撬钉: 1, },
    },
    消防斧: {
        volumn: 2000, weight: 3450, length: 90,
        usage: ['树干劈成原木', '砍倒树木', '撬开', '加工原木'],
        functionality: { 屠宰: -30, 伐木: 3, 撬棍: 3, },
    },
    榫槽钳: {
        volumn: 280, weight: 800, length: 30,
        usage: [],
        functionality: { 扳动螺栓: 2, },
    },
    杂项修理包: {
        volumn: 1500, weight: 390, length: 46,
        usage: ['树干劈成原木', '砍倒树木', '加工原木', '铭刻物品', '修理', '切割物品', '锯短枪托'],
        functionality: { 伐木: 1, 屠宰: 7, 切割: 2, 精工切割: 2, 面料切割: 1, 木材锯切: 2, },
    },
    基础枪械修理包: {
        volumn: 1500, weight: 2420, length: 32,
        usage: ['撬开', '修理枪械', '切割金属', '拆卸模组', '接入/管理电网', '修理', '锯短枪管'],
        functionality: { 雕凿: 3, 木凿: 3, 锤打: 3, 精工锤打: 1, 撬棍: 1, 撬钉: 1, 金属锯切: 2, 精工金属锯切: 1, 木材锯切: 1, 拧动螺丝: 1, 精工拧动螺丝: 1, 扳动螺栓: 2, 精工扳动螺栓: 1, },
    },
    多功能露营工具: {
        volumn: 70, weight: 210, length: 12,
        usage: ['拆卸模组', '快速生火', '铭刻物品', '制造噪音', '切割物品'],
        functionality: { 屠宰: 7, 切割: 2, 锤打: 1, 锥钻: 2, 金属锯切: 1, 木材锯切: 1, 拧动螺丝: 1, 扳动螺栓: 1, },
    },
    金工凿: {
        volumn: 250, weight: 660, length: 6,
        usage: [],
        functionality: { 雕凿: 3, 木凿: 3, },
    },
} as const
const bestOfKind: Partial<Record<string, string[]>> = {}
for (const [name, tool] of Object.entries(allTools)) {
    for (const functionality of Object.keys(tool.functionality)) {
        if (bestOfKind[functionality] === undefined || tool.functionality[functionality] > allTools[bestOfKind[functionality][0]].functionality[functionality]) {
            bestOfKind[functionality] = [name]
        } else if (tool.functionality[functionality] === allTools[bestOfKind[functionality][0]].functionality[functionality]) {
            bestOfKind[functionality].push(name)
        }
    }
}
function isBetter(a: string, b: string) {
    const toolA = allTools[a]
    const toolB = allTools[b]
    for (const [functionality, level] of Object.entries(toolB.functionality)) {
        if (level > (toolA.functionality[functionality] ?? 0)) {
            return false
        }
    }
    return toolA.weight < toolB.weight ||
        (toolA.weight === toolB.weight && toolA.volumn < toolB.volumn) ||
        (toolA.weight === toolB.weight && toolA.volumn === toolB.volumn && toolA.length < toolB.length)
}
for (const [functionality, names] of Object.entries(bestOfKind)) {
    if (names!.some(name => allTools[name].important)) {
        bestOfKind[functionality] = names!.filter(name => allTools[name].important)
    }
}
for (const [functionality, names] of Object.entries(bestOfKind)) {
    bestOfKind[functionality] = names!.filter(name => names!.every(otherName => !isBetter(otherName, name)))
}
console.log(bestOfKind)
function calcTotalStats(picked: Set<string>): { volumn: number, weight: number, length: number } {
    const ret = { volumn: 0, weight: 0, length: 0 }
    for (const name of picked) {
        ret.volumn += allTools[name].volumn
        ret.weight += allTools[name].weight
        ret.length = Math.max(ret.length, allTools[name].length)
    }
    return ret
}

function bestPick(picked: Set<string>, bestOfKind: Partial<Record<string, string[]>>): Set<string> {
    const allFunctionalities = Object.keys(bestOfKind)
    if (allFunctionalities.length === 0) {
        return picked
    }
    const functionality = allFunctionalities[0]
    const tools = bestOfKind[functionality]!
    const remainingBestOfKind = { ...bestOfKind }
    delete remainingBestOfKind[functionality]

    let bestPicked: Set<string> = picked
    let bestStats = { volumn: Infinity, weight: Infinity, length: Infinity }
    for (const name of tools) {
        const newPicked = bestPick(new Set([...picked, name]), remainingBestOfKind)
        const newStats = calcTotalStats(newPicked)
        if (newStats.weight < bestStats.weight ||
            (newStats.weight === bestStats.weight && newStats.volumn < bestStats.volumn) ||
            (newStats.weight === bestStats.weight && newStats.volumn === bestStats.volumn && newStats.length < bestStats.length)
        ) {
            bestPicked = newPicked
            bestStats = newStats
        }
    }
    return bestPicked
}

const pickedTools = bestPick(new Set(), bestOfKind)
const { volumn: totalVolumn, weight: totalWeight, length: totalLength } = calcTotalStats(pickedTools)
const currentFunctionality: Partial<Record<string, number>> = {}
for (const name of pickedTools) {
    for (const functionality of Object.keys(allTools[name].functionality)) {
        currentFunctionality[functionality] = Math.max(currentFunctionality[functionality] ?? 0, allTools[name].functionality[functionality] ?? 0)
    }
}

console.log('功能等级：', currentFunctionality)
console.log('选择工具：', Array.from(pickedTools).sort((a, b) => a.localeCompare(b, 'zh-CN-u-co-pinyin')))
console.log(`${totalWeight / 1000} kg, ${totalVolumn / 1000} L, ${totalLength} cm`)
