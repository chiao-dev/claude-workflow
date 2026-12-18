---
name: workflow-orchestrator
description: 從一句需求到開好的 PR —— 規格撰寫(挑洞 + 隔離讀者偵測歧義 + 說明頁批准)、TDD 測試(審過才凍結)、實作、腳本關卡、smoke、付費審查(三類分流)、自動推 + PR 留言、CI。人類批准說明頁、按 merge;中間只在 PR 上有「需要你決定」時才出現,而且沒有一次需要讀程式碼。Triggers on "/workflow:run", "跑 pipeline", "全流程", "從頭開始", "自動化流程".
---

# workflow

端到端 pipeline。**你固定出現兩次:批准說明頁、按 merge。中間只在 PR 上有「需要你決定」時才叫你。
沒有一次需要讀程式碼。**

**路徑:** 本 skill、`references/` 與各指令裡的 `scripts/…` 都是 `${CLAUDE_PLUGIN_ROOT}/scripts/…`,`<pipeline>` 就是 `${CLAUDE_PLUGIN_ROOT}`。在產品 repo 裡用這個絕對路徑跑;派遣訊息裡也寫這個絕對路徑。

## 六條核心規則

**1. 證據規則。** 每一句「這是對的」都必須跑得出來。AI 提出的問題必須附**可執行的重現**
(會紅的測試 / 會命中的指令);跑不出來就自動作廢,不需要任何人裁決。
測試有沒有真的守住,由腳本拿審查者開的改壞清單逐條實跑(`scripts/gates/mutation`),不靠誰說。

**2. 凍結規則。** 規格在人類批准後凍結,規格測試在 RED 後凍結。要改是**明確事件** ——
退回重跑、重新擷取證據、留紀錄。不是偷偷改測試讓它變綠。
改動要不要**重新批准**,由 `scripts/gates/spec-diff` 機械判定,不准實作者自己認定「這只是事實修正」:

| 改了什麼 | 判定 |
|---|---|
| `examples` 的 `in` / `out`、`then`、`mode`、Scenario 被移除、覆蓋改成 N/A | **行為改變 → 退回 S5 重新批准** |
| 新增 Scenario、新增 example、N/A 補成有覆蓋 | 收緊,不擋(列出來讓人知道) |
| `why` / `design` / `impact` / `tasks` | 事實修正,不需重新批准,但**列在證據表上** |

**3. 成本規則。** 腳本關卡全綠、**smoke 過**,才啟動付費關卡。smoke 沒過就連審都不審。

**4. 隔離規則。** 獨立讀者(spec-reader、spec-oracle)看不到程式碼 —— 給它看實作等於廢掉這道防線。
`tools: []` 的 agent 在 agent 清單上會顯示成 `Tools: All tools`,那是顯示錯誤;要確認隔離就實際派一次、叫它讀檔。

**5. 缺席規則。** 「必須附重現」會低估**缺席類**問題(沒接進導航、沒有呼叫點),
東西不存在時寫不出失敗測試。所以可達性(G7)是獨立的機械關卡。

**6. 夠了規則。** 做到哪算夠 = **你批准的那些 examples,一個字不多。**
例子外的公開介面 / 抽象層會被擋(`overbuilt`);內部寫法、命名不算 finding。
審查者發現例子沒涵蓋的 bug 或 edge case,不准自己修,變成 PR 上一則「要不要防?」(`ask_user`)。
你說要 → 加一組 example(收緊,不用重新批准);你說不用 → 記成已接受風險。

## Skip rule

純樣式微調(顏色/間距,無行為變更)可以直接走 `style:` / `chore:` commit,不跑這條線。不確定就跑。

## Project bindings

**`<repo>/specs/pipeline.yaml`** —— 機器可讀,給關卡腳本用。**第一次在一個專案跑,先走 S0 問卷把它填齊:**

```yaml
runner: swift-testing            # red-capture 的輸出解析器
tests:
  globs: ["Packages/*/Tests/**/*.swift", "AppTests/**/*.swift"]
  scenario_pattern: '@Test\(\s*"(SC-\d+[a-z]?)'
reachability:
  globs: ["App/**/*.swift"]      # G7 在哪裡找建構點
lint: "swiftlint lint --quiet"   # 會接變更檔的路徑
test: "./scripts/verify.sh"      # 沒設 = G4 失敗
# test_only: "npx vitest run"    # 選填:只跑指定的測試檔(路徑接在後面)。變異清單逐條用它;沒設就每條跑整套 test
# mutation_max: 20               # 選填:變異清單每卡最多幾條
smoke: "./scripts/smoke.sh"      # 用真的入口跑一次;沒設 = S 失敗
integration_branch: main
auto_push: true                  # 全綠零待決 → 自動推功能分支 + 開 PR
ci: github                       # none | github | gitlab;none 就沒有 S12
rules_files: [AGENTS.md]         # 資安基準與架構鐵則;派給 green-writer / code-adversary
risk_paths:                      # 必填,六類都要寫,沒有就寫 [];沒設 = 每張卡都走 full
  permissions: ["App/Info.plist", "App/*.entitlements"]
  privacy: []
  payments: []
  irreversible_data: []
  critical_security: []
  core_entrypoint: []
# spec_lint: {allow_vague: [works]}  # 選填:領域名詞撞上空話黑名單(欄目 WORKS、路徑 /works)才列;只收黑名單裡有的字
```

`scripts/gates/config-check` 會列出還沒填的鍵。沒填的鍵讓對應關卡**失敗**,不是跳過。

**`<repo>/AGENTS.md`** —— 給 AI 讀的散文:`{TEST_COMMAND}`、`{BUILD_COMMAND}`、
`{LAYERING_CONVENTION}`、`{INTEGRATION_BRANCH}`、`{TICKET_PREFIX}`、Security Baseline、專案鐵則。

**專案自備的 skill 有兩個**,`red-writer` / `green-writer` 派遣時讀它們拿 stack 的慣例:
`test-writer`(S7:這個 stack 怎麼寫測試、stub 怎麼放)、`rd-implementer`(S8:這個 stack 怎麼分層實作)。

## Process

```
S0 第一次:問卷 → pipeline.yaml
S1 識別 → S2 worktree → S3 起草 → S4 歧義偵測 → ⏸ S5 你批准說明頁(要改 → S3)
S6 定稿凍結 → S7 測試 RED → S7½ 審測試(有問題 → S7)→ S8 實作 GREEN
S9a 腳本關卡 G0–G7 → S9b smoke → S9c 付費審查 G9/G10
    G0–G7 或 smoke 沒過 → S8(不派審查);must_fix / overbuilt → S8 修(loop 數)
    乾淨或只剩 ask_user → S9d pre-commit 證據表
S10 commit → S10½ delivery 證據表 → S10¾ 同步 main
    衝突解決動到本卡 → S9c 增量審查;併完關卡紅 → S8
S11 推 + 開 PR → S12 CI(紅或落後 main → S10¾;同步過還紅 → S8)
⏸ PR 上有「需要你決定」才叫你 → ⏸ S13 你按 merge
```

## Stages

### S0 第一次用這個專案:問卷

`specs/pipeline.yaml` 不存在(或 `config-check` 說有缺)→ **先問,再開始。** 用 `AskUserQuestion`,
一次一組,不知道怎麼答的給預設值和例子;答案寫進 `specs/pipeline.yaml`,之後不再問。
問卷五組(技術棧、指令含 smoke、版本、邊界、風險路徑)問什麼、寫到哪個鍵,見 `commands/workflow/init.md`。
沒有 smoke 的專案要在這裡**一起寫出來**(通常是一支 `scripts/smoke.sh`)—— 沒有 smoke 跑不到付費審查。
`ci: none` 是合法答案,那就沒有 S12。跑完 `scripts/gates/config-check` 必須 PASS。

### S1 識別

1. 問 ticket id(可跳過)、一句功能描述
1b. **要修的是已經 merge 進整合分支的行為** → 先照 `/workflow:escape` 登記漏網(它自己一個小 PR),再往下開這張卡。
    拿不準算不算就問人。沒登記,「哪些蟲根本沒被抓過」就量不到
2. 記錄 `{name}`(kebab-case)與分支名 `feat/[{TICKET}-]{name}`
2b. **推定六個風險旗標 —— 不問人**。依功能描述各判 true/false,寫進 `meta.risk_flags`:
    - **permissions** 系統 / 平台權限(相機、麥克風、通知、定位;Info.plist 權限字串、entitlements)
    - **privacy** 個資、錄音、位置、通訊內容(通話、聊天、錄音、逐字稿被讀、存、傳或給別人看)
    - **payments** 金流
    - **irreversible_data** 刪除、遷移、不可逆的資料操作
    - **critical_security** 認證、token、加密、授權判斷
    - **core_entrypoint** 登入、session、App 啟動路徑(含通話這類系統層進出點:來電、接聽、掛斷、背景喚醒)

    純畫面、文案、排版、列表、導頁 → false。**拿不準就 true**(推成 full 只是多跑幾關;推成 lite 會少審)。
    每個 true 記一句理由,S5 說明頁要列。S3 還會拿 `impact.files` 對路徑規則複核,見「兩條車道」。
3. **跑 `scripts/gates/scan-siblings`** —— 列出所有 worktree 在飛的能力,同名能力會預警。
   在飛只算**每個 worktree 自己改過、還沒落地**的規格;判定前先 `git fetch` 整合分支。
4. `specs/{name}/` 已存在 → 問要從哪一階段續跑。
   **例外:args 是 `--resume {name} {站} {worktree}`**(`handoff` 開的背景 session)→ 不問、不跑 S1–S2,
   `cd` 進那個 worktree,從 `status.json` 與 `evidence/` 接那一站,前一段的對話不在這裡

### S2 Worktree

新規格一律開新的 linked worktree,除非人明說跳過。

```bash
base="{INTEGRATION_BRANCH}"   # specs/pipeline.yaml 的 integration_branch;沒設就停下來問,絕不猜
git show-ref --verify --quiet "refs/heads/${base}" || base="origin/${base}"
git worktree add .worktrees/{name} -b "feat/${branch_name}" "$base" && cd .worktrees/{name} || exit 1
```

續跑時**用精確 ref 比對**解析 worktree,絕不用 unanchored grep(有 `-v2` 之類的兄弟分支時會誤中,接著 `cd ""` 靜默留在主目錄):

```bash
wt="$(git worktree list --porcelain \
      | awk -v b="refs/heads/feat/${branch_name}" \
            '/^worktree /{w=substr($0,10)} $0==("branch " b){print w; exit}')"
[ -n "$wt" ] && { cd "$wt" || exit 1; }
```

### S3 起草

1. **Scope audit(必做)** —— 任何「N 個檔案 / N 個呼叫點」的宣稱都必須來自**全 codebase grep**,
   不是 Explore subagent 的抽樣;而且 grep **呼叫點本身**,不是 import(wildcard import 與完全限定呼叫會被漏掉)
2. 草擬 `specs/{name}/spec.yaml`(見 `references/spec-template.yaml`)
3. **派遣 `spec-grill`**(先 `dispatch specs/{name}/spec.yaml S3`,照它印的派)—— 完備性挑戰 + 洞 + **它自己的解讀表**(兼任 S4 的第一個讀者)
4. **跑 `scan-siblings specs/{name}/spec.yaml`** —— 比對 `impact.files`,列出會跟其他在飛分支撞的檔案
5. **跑 `spec-lint specs/{name}/spec.yaml`,記下它印的車道** —— 旗標推定與 `impact.files` 命中
   `risk_paths` 的檔。兩者不一致時取較嚴的(`lane()` 自己做),S5 說明頁照抄這段

### S4 歧義偵測

**lite 車道跳過這一階段**(grill 的解讀表就是唯一一份)。full 車道上限兩輪。

派遣 **2 個 `spec-reader`**(`tools: []`,規格直接貼在 prompt 裡),**字面讀者**與**敵意讀者**。
加上 grill 的表共三張,機械比對:

| 比對結果 | 意義 |
|---|---|
| 同 SC-id、同 input、**不同 output** | **分歧** → 變成人類的選擇題 |
| 一邊有這個 input,另一邊沒有 | 覆蓋落差 → 列出來,較弱的訊號 |
| 完全一致 | 兩個獨立讀者理解相同 → 直接寫進規格的 `examples` |

**每一輪比對完記 `dispatch specs/{name}/spec.yaml S4 --result pass`(沒有分歧)或 `fail`(有分歧)。**
G9 要不要派看這筆:任一輪有分歧就派;沒記等於有分歧。覆蓋落差不算分歧。

**`examples` 就是契約** —— 它同時是可測性的定義、也是測試本身。
敵意讀者要額外質疑**範例資料本身**:那組資料分得出正確與錯誤的實作嗎?

### S5 ⏸ 你批准說明頁

用 `eli5` skill 產一頁 HTML。內容:

- 白話說明這個功能做什麼
- **分歧選擇題**(來自 S4)
- **「我主張不需要處理」的清單**(六類遺漏裡寫 N/A 的,附理由)
- 受影響的檔案 + 跨分支碰撞警告
- **風險推定**:六個旗標的推定值與理由、`spec-lint` 印的路徑命中、結果是哪條車道。
  你確認或推翻**旗標**(改 `meta.risk_flags`)。**路徑命中不能逐卡推翻** —— 誤中就改 `specs/pipeline.yaml`
  的 `risk_paths`,跟豁免一樣是修規則
- 具體例子用**真實數值**寫 —— 那是人最容易一眼看出「這不是我要的」的形式

你做的事:回答分歧、挑戰 N/A、確認意圖。**不讀規格,不讀程式碼。**
其中「這個情境要不要防」的回答,照「常設決策」一節提議寫進 `specs/policy.yaml`。

說明頁送出就 `runs --set specs/{name}/spec.yaml S5 "等你批說明頁" --blocked-on human`,
批准後 `runs --set specs/{name}/spec.yaml S6 "定稿凍結"` —— 「等人多久」只從 status.json 的 history 算。

批准後**必須存下快照** `evidence/spec.approved.yaml`,沒有快照就無從判斷後續改動要不要重新批准。
機器只能驗證快照是否已被 commit 錨定;只有 staged 的快照是 `pending_commit`,**不是「已批准」的證據**。

### S6 定稿凍結

1. 把批准內容寫回 `examples`
2. **反向回譯檢查** —— 從規格生成一份說明頁,跟你批准的那份比對(防「你批准的和機器建的不是同一件事」)
3. `scripts/gates/spec-lint` 必須 PASS
4. hash 凍結 → `specs/{name}/evidence/spec.hash`
5. **斷點** → `scripts/gates/handoff specs/{name}/spec.yaml S7`,見「context 紀律」。
   `/workflow:spec`(args 帶 `--only-spec`)停在這裡,不接手

### S7 測試 RED

**lite 車道:** red-writer 照樣先寫測試,但**不跑 `red-capture`**(G5 豁免)。直接進 S7½。

**派遣 `red-writer`**。派遣訊息給它:凍結的規格路徑、專案 `test-writer` skill 的路徑、測試指令。
它寫完會回報 `red-capture` 的輸出原文;**只回「完成」的報告不接受**。

強制 **stub-first**,`compile-fail-as-RED` 不接受。stub 回傳 / 拋出**沒有任何 Scenario 預期的東西**:
清單回哨兵列、void 拋哨兵錯誤(回 `[]` 或靜默成功會讓測試實作前就綠)。測試斷言**具體錯誤訊息**,不只型別。

順序:寫測試 → 跑格式化 → 跑測試 → `red-capture` → 凍結測試檔(先格式化,否則之後修 lint 會讓凍結指紋失效)。
`scripts/gates/red-capture` 需要 `evidence/red-inputs.json` 列出各層的輸出檔與測試檔。它把每條測試分類:
`assertion` / `stub_sentinel` 算 RED;`error` / `compile` / `hang` / `passed` 擋
(實作前就綠的 `passed` 只有規格寫了 `red_exempt_reason` 才放)。

`mode` 同時決定證據階段:

| mode | S7 / S7½ | 後續 |
|---|---|---|
| `6a` 單元測試 | 必須有 true RED、逐 example 審查並凍結 | G4 必須 GREEN |
| `6b` 靜態 assertion | 必須有 RED 與逐 example 追溯,不可跟 6c 一起略過 | G4 的專案 test 指令必須轉綠 |
| `6c` build artifact／可驅動 smoke | 明確列為 deferred,不准寫假的 `@Test` 充數 | S9b 必須逐 Scenario/example 交實跑檔案證據 |
| `6d` 只能人工 | 不進自動測試證據;`manual_reason` 必填 | S10 記進發版清單,不擋這張卡;發版前集中驗(見「發版前人工驗」)。整張卡都是 6d → 照舊逐卡驗 |

任何未知或缺少的 mode 都 fail closed。

### S7½ 審測試,再凍結

**lite 車道:** 只跑 `test-review --mechanical-only`,不派 `test-reviewer`,然後凍結。

**凍結錯的測試比沒凍結更糟** —— 實作者只能一直「衝突就停」。所以上鎖前:

1. `scripts/gates/test-review specs/{name}/spec.yaml --mechanical-only` —— 對 6a/6b 檢查零斷言、
   沒引用 example 具體值、example 沒人測,三種都擋
2. **派遣 `test-reviewer`**(只有 Read/Grep/Glob)—— 看機械抓不到的:斷在對不對的地方、
   一條測試一件事、case 名稱讀得出 given/when/then。它回傳的 JSON 由你原樣存成 `evidence/test-review.agent.json`
3. 再跑一次 `test-review`(不帶 `--mechanical-only`)→ PASS 才 hash 凍結測試檔
4. 有問題 → 退回 S7 改測試,**重新擷取 RED**(改過的測試沒有 RED 證據)
5. 凍結了 → **斷點**:`scripts/gates/handoff specs/{name}/spec.yaml S8`

`test-review.json` 記下每個測試檔的指紋;dashboard 的 G2b 確認「審過的」和「凍結的」是同一批檔。

### S8 實作 GREEN

**派遣 `green-writer`** —— 外派實作一律用它,「衝突就停」與「做到哪算夠」寫在它的定義裡,別的 agent 會自己解決然後回報「完成」。
派遣訊息給它:凍結測試的路徑、專案 `rd-implementer` skill 的路徑、測試指令。

**交回前它自己跑 `scripts/gates/dashboard specs/{name}/spec.yaml --self-check`**:
先 `git add` 自己改的檔,G3 lint、G4 測試、G7 可達性都過才交回;回報要附這支的輸出。
`--self-check` 什麼都不寫,不算一次證據表;交回後你照樣跑 G0–G7 + smoke。
交回、自檢輸出附上了 → **斷點**:`scripts/gates/handoff specs/{name}/spec.yaml S9`。

**能動**:產品程式碼、`impl/` 命名空間的測試。**不能動**:`spec/` 命名空間的測試、`spec.yaml`(G1/G2 用 hash 擋)。
它回報的「例子外的觀察」**不要叫它做** —— 留到 S9c 變成 `ask_user`。
它回報「規格說 X,實測是 Y」(SDK 行為、既有慣例與規格牴觸)→ 走改動流程:`spec-diff` 判定,行為改變就退回 S5。
**不准它或你自己改規格、放寬測試讓它變綠。**

### S9 關卡:腳本 → smoke → 付費

**S9a 腳本關卡 G0–G7**(見「關卡」)。沒過 → 退回 S8。

**S9b smoke**:`scripts/gates/smoke specs/{name}/spec.yaml`。用真的入口跑一次、拿到真的結果 ——
UI 專案開 app 導航到目標畫面截圖(放進 `$SMOKE_SCREENSHOTS`)、API 打一次端點、CLI 跑一次指令。
**沒過就停在這裡,G9/G10 不派**,退回 S8。
**判定只讀 `smoke.json` / `$SMOKE_RESULTS`,不要 `Read` 截圖**(見「context 紀律」)。截圖給人看:
本機證據表直接顯示,PR 留言只列檔名。截圖、smoke 產物、測試原始輸出不進 git(`init-project.sh` 寫進 `.gitignore`),
判定用的 JSON 照常 commit。

規格含 6c 時,smoke 指令 exit 0 不夠:必須把逐 Scenario 結果寫到 `$SMOKE_RESULTS`,每條列 `id`、`ok:true`、
涵蓋的 1-based `examples`,以及本輪放在 `$SMOKE_SCREENSHOTS`／`$SMOKE_ARTIFACTS` 的非空檔案證據
(build log、request capture、runner log、錄影、截圖或產物)。缺 Scenario、缺 example、`ok:false`、舊檔、
不存在／空檔、或只有 checklist 都讓 smoke FAIL。

**S9c 付費審查 G9/G10**:派 `spec-oracle` 與 `code-adversary`。

- **G9 只在有理由時派**:金流、權限、不可逆資料任一旗標為 true 或路徑命中,或 S4 讀出過分歧(沒記算有)。
  `dispatch … G9` 會判斷,條件不符就拒絕,證據表標「G9 未派(條件不符)」,不算失敗
- **派完立刻 `scripts/gates/findings dispatched --gate G9 --model <實際用的模型>`**(G10 同;退過級加 `--degraded`)——
  零 finding 也要記,否則「沒派」和「派了沒事」分不出來。它同時把被審的樹留成本機 ref `refs/pipeline/dispatch/<卡>/<關>/<時間>`
- 每條 finding 用 `findings add` 收進來:沒重現的 `must_fix` / `ask_user` / `overbuilt` **收不進去**;同一個重現換 id 重 add 也收不進去
- `ask_user` 照審查者給的 `files:` 加 `--files`(bug 所在的產品檔);沒給就用重現失敗時堆疊裡的產品檔,
  還是確定不了就不寫 —— **沒寫 = 當成命中 risk_paths**,一律要人決定
- 實跑重現:紅 → `set confirmed`;不紅 → `set void`。**停在 proposed 的 finding 算沒處理完**,擋 G9/10

**變異清單(測試假綠)**:`code-adversary` 只把「改壞哪裡」登記成清單(`mutation … add`,存在 `evidence/mutations.json`,
每卡上限 `mutation_max` 條)。收完 finding 之後跑:

```bash
scripts/gates/mutation specs/{name}/spec.yaml run     # 逐條:套用 → 只跑本卡的測試 → 還原
```

- 被殺 = 有守住。**存活 = 腳本直接收成 confirmed 的 `must_fix`**(id 就是 `M-n`,不用 `findings add`),照下表分流
- 每條只跑本卡新增或改過的測試檔(`test_only` 指令);沒設 `test_only`、或本卡沒有測試檔就跑整套 `test`
- 修法是**補一條殺得掉它的測試**(放 regression/),不是改產品程式。修完重跑 `mutation … run M-n`:被殺才算修好 ——
  沒重跑、或重跑仍存活就記 `fixed` / `void`,證據表不認
- 存活好幾條時**一次修完**:一次 `dispatch … S9c` 全部交給 green-writer,修完逐條重跑,再派一次增量審查把這幾條全列進去
  (`loop fix M-n` 照樣每條各記一次)
- exit 2 = 判不了(沒套變異測試就紅 → 先讓測試指令是綠的;要改的那段不見了 → 記成「失效」,交給增量審查看那段 diff)
- 清單有還沒跑的,G9/10 不算過。跑到一半被中斷,原檔留在 `evidence/.mutation-backup`,下次跑任何 `mutation` 動作會先還原
- 存活的那條其實沒有測試殺得掉(改了行為不變)→ 照一般規則:修 2 次未果 parked,由人決定

然後分流:

| class | 然後 |
|---|---|
| `must_fix` | `loop fix F-n` → 修(`dispatch … S9c` 派 green-writer,交回後記 `--result`)→ 重跑 G0–G7 + smoke + 那條重現 → 派增量審查 G10-fix(見「迴圈與收斂」)→ 不紅了且增量審查說已解 `loop resolved` + `findings set fixed` |
| `overbuilt` | 同上,修 = 拿掉 |
| `ask_user` | **不修。** 先比對 `specs/policy.yaml`(見「常設決策」):對到 → `findings set F-n <決定> --policy P-n`。沒對到 → **預設接受風險、不擋推**,PR 留言頂端列為「合併即代表同意」,人可 `findings set F-n added_example` 推翻。**例外:bug 的檔命中 risk_paths(或沒記 files)** → 留給 S11 的 PR 留言問人,分支停著等。兩條車道一樣 |

`loop` 會在第 3 次 `fix` 拒絕(parked)、解過又出現時拒絕(flipflop)—— 那時停下來,不是換個方式再修。
`findings check` 乾淨(或只剩 `ask_user`)後,將這次 commit 的內容(含 `evidence/spec.approved.yaml`)stage,再跑:

```bash
scripts/gates/dashboard specs/{name}/spec.yaml --pre-commit --trigger <原因>
```

`--pre-commit` 只回答「候選樹能否 commit」;快照 staged 時只標記 `pending_commit`,絕不表示 owner 批准,
也絕不允許 auto-push。這關全綠才進 S10。

`--trigger` 記「這次為什麼又跑證據表」:`first`(這張卡第一輪)、`fix`(修完 finding)、`merge-main`(併了 main)、
`ci-red`(CI 紅修完)。同一輪的 pre-commit 與 delivery 傳同一個;不知道就不傳(記 `unknown`),**不要猜**。

### S10 Commit

本卡有 6d 的話,commit 前先記進發版清單,清單跟著這個 commit 進 PR:

```bash
scripts/gates/release-checklist specs/{name}/spec.yaml   # 沒有 6d 就什麼都不做;重跑會照目前規格重寫本卡那段、移到檔尾
```

沒記、記的跟規格對不上、或那段不在「待驗」段底下 → dashboard 標「要人工驗」擋推;重跑這支就好。
這個檔不算進指紋。整張卡都是 6d 的例外:這支不記,dashboard 照舊標「要人工驗」(見「發版前人工驗」)。

```
{type}({scope}): {description} [{TICKET} if any]

{body:設計決定、驗證摘要、已知取捨}

Spec: specs/{name}/spec.yaml
Scenarios: SC-001, SC-002, ...
AI-assisted: claude
```

commit 後必須立即重跑預設(delivery)dashboard:

```bash
scripts/gates/dashboard specs/{name}/spec.yaml --trigger <同一輪的原因>
```

只有 owner 批准快照存在 `HEAD` 且工作樹對該檔乾淨時,才是 `approval_anchor: committed`。
新快照未 commit、或已 commit 快照之後又被修改,delivery 關卡都必須 fail closed。

### S10¾ 同步 main

推之前先併最新的整合分支;PR 落後 main、CI 紅時也回到這一站。**只用 merge,不 rebase**(推過的分支 rebase 之後要 force push)。

```bash
git fetch origin
git merge origin/{INTEGRATION_BRANCH}                   # 有衝突就在這裡解,解完 commit
scripts/gates/findings specs/{name}/spec.yaml synced     # 審查還算不算數
scripts/gates/smoke specs/{name}/spec.yaml               # 併了新東西就一律重跑(smoke 綁整棵樹)
scripts/gates/dashboard specs/{name}/spec.yaml --trigger merge-main   # G0–G7 也在這裡重跑;這就是新的 delivery 裁決
```

審查的新鮮度看**本卡自己的改動**(整合分支的 merge-base → 工作樹,只比 +/- 行),所以併 main 不必重派審查。`synced` 的三種結果:

- **審查照算**:本卡的改動沒變,衝突也沒碰到 `impact.files` → 往 S11
- **點名某次併 main**:那次的衝突解決動到 `impact.files` 的檔,或改到本卡自己的行 → 派增量審查看那次的衝突解決:
  `findings fix-diff --merge <sha>` 給 `fix-reviewer`,派完記 `findings dispatched --gate G10-fix --merge <sha>`
  (派法見 `references/dispatch-prompts.md`)。不算 G10 重派
- **本卡的改動變了、卻沒有衝突解決可以審**(例如審查後還有沒審的修正)→ 整張重審

`synced` 也會把「上次審過的樹」移到併完的樹;沒跑 `synced` 就 `fix-diff`,它會拒絕。
派遣紀錄裡沒有本卡改動指紋的審查(舊紀錄),併 main 後只能整張重審。

`specs/_release_checklist.md` 衝突:兩張卡各在檔尾加了一段,**兩段都留,都在「待驗」底下**。
不要設 `merge=union`(發版搬「已驗」時它會默默把別張卡併進已驗段)。這個檔不影響 `synced` 的判定。

### S11 自動推 + 開 PR + 證據表貼成留言

```bash
scripts/gates/dashboard specs/{name}/spec.yaml --trigger <同一輪的原因>   # commit 後的嚴格 delivery 裁決
git push -u origin "feat/${branch_name}"           # 只推功能分支;整合分支永遠不直推
gh pr create --base {INTEGRATION_BRANCH} --body-file <(scripts/gates/pr-comment specs/{name}/spec.yaml)
# 或 glab mr create --description "$(scripts/gates/pr-comment …)"
```

- `自動推:可以`(全綠、smoke 過、零待決事項、`auto_push: true`)→ 直接推、直接開 PR,**不叫人**
- `不行(有待決事項)`→ 一樣推、一樣開 PR,但留言頂端是「⏸ 需要你決定」+ 條列。人只看這一則
- `不行(有關卡沒過)`→ 不推,退回 S8
- `auto_push: false` → 停在這裡,把 `pr-comment` 的內容印給人,人說推才推

留言裡的每一項「需要你決定」都是**選擇題**,不是 code review:parked 的 finding(照樣出貨 / 停在這 / 改規格)、
`ask_user`(要防 → 加 example;不用 → 已接受風險)、規格改了要重新批准。

**整合分支受保護,永遠不直推。** 這條不因為「全綠」而例外。

### S12 CI 獨立重跑(`ci: none` 就跳過)

CI 是唯一**不在 AI 手裡**的執行環境。`templates/ci/` 有 GitHub / GitLab 的範本,只跑腳本關卡 + `pr-comment`;
要不要裝進專案是人的決定(改 CI 要人確認)。

**CI 紅了,orchestrator 自己去抓原因,不丟給人。** PR 落後 main 就先回 S10¾ 同步、重推;同步過還紅才看 log:

```bash
gh run list --branch "feat/${branch_name}" --limit 1     # 或 glab ci list
gh run view <id> --log-failed                            # 拉失敗的 log
```

**環境差異**(CI 上缺工具、路徑不同、權限)→ 修 CI 設定或 pipeline.yaml,重推;
**本機綠 CI 紅的關卡** → 本機證據不可信,退回 S8 當 `must_fix` 處理,走 `loop`(修的那次派遣是 `dispatch … S12`)。
兩輪還紅 → parked,PR 留言加一行「需要你決定」。

### S13 ⏸ 你按 merge

PR 留言頂端是「✅ 全乾淨」→ 直接按。是「⏸ 需要你決定」→ 回答那幾題(在 PR 留言回,或直接跟 orchestrator 講),
orchestrator 處理完重新留言。**orchestrator 一律不代按 merge。**

PR 可合併、輪到你按時 `runs --set specs/{name}/spec.yaml S13 "等你按 merge" --blocked-on human`。

**merge 之後清掉這張卡的 worktree**(chiao 說 merge 了,或 `gh pr view` / `glab mr view` 顯示已合併):
回主 checkout 跑 `scripts/gates/cleanup .worktrees/{name}/specs/{name}/spec.yaml`。
- 它先 fetch,確認這張卡的 HEAD 已經在 `origin/{INTEGRATION_BRANCH}` 裡、沒有沒存的改動,才刪 worktree 與本機分支
- 拒絕(還沒落地、有沒存的改動)就照它列的原因問 chiao。**不加 `--force`、不自己 `git worktree remove`**
- 遠端分支不刪 —— 那是 chiao 的決定
- 以前留下來的:`cleanup --landed` 只列不刪;清單給 chiao 看過、他同意了才加 `--yes`

### 發版前人工驗(版本層級)

只能人工驗(6d)的 Scenario 不擋單張卡:S10 記進 `specs/_release_checklist.md`,PR 留言列在「發版前要人工驗」,
合併就進了清單的「待驗」段。這是 pipeline 保留給人的第三個點,粒度是版本,不是卡。

chiao 說要送 TestFlight 或正式部署:

1. 印出整合分支上的「待驗」段給 chiao(`git show origin/{INTEGRATION_BRANCH}:specs/_release_checklist.md`)
2. chiao 照每條的 given / when / then / examples 驗,過的打勾 —— 在檔案上勾,或告訴 orchestrator 哪幾條過了
3. chiao 說「vX 驗完了」→ 開一個小 PR(功能分支,不直推):打勾的條目連同卡名標題,搬到「待驗」上面新的
   `## 已驗 vX(YYYY-MM-DD)` 段,去掉 `<!-- card -->` 標記;沒勾的留在待驗。整段搬走的卡,待驗裡不留空標題
4. 沒過的留在待驗,另開一張卡修(`/workflow`)。還沒上線,不是漏網,不記 `escape`

合併時沒記進清單的卡,它的 6d 已逐卡處理過,不補進清單。
**例外:整張卡都是 6d**(沒有任何 6a/6b/6c)→ 照舊逐卡驗,不記進清單:dashboard 標「要人工驗」,
PR 頂端「需要你決定」;chiao 照規格驗過才 merge。

## 兩條車道

**lite** 要兩件事都成立,否則 **full**(兩者不一致取較嚴的):
- `meta.risk_flags` 六個全 false —— S1 推定,S5 你確認或推翻。任一 true、沒填、型別不對都是 full
- `impact.files` 沒有一個檔命中 `specs/pipeline.yaml` 的 `risk_paths`。`risk_paths` 沒設或格式不對 → full
  (`config-check` 也會 FAIL)

樣式用 fnmatch,`*` 會跨過 `/`。判定在 `_common.lane()`,spec-lint 與 dashboard 共用,
每次都從當下的規格重算 —— `impact.files` 事後修正加了命中的檔,車道就變 full。

| | **lite**(一般畫面、列表、分享、設定) | **full**(權限、個資、金流、不可逆資料、資安、核心入口) |
|---|---|---|
| S3 挑洞 | 一輪 | 一輪 |
| S4 隔離讀者 | **跳過**(grill 的解讀表就是唯一一份) | 兩個,上限兩輪 |
| S7 RED | red-writer 照樣先寫測試並凍結;**不跑 red-capture**(G5 豁免) | 現行全套 |
| S7½ 審測試 | `test-review --mechanical-only`;**不派 test-reviewer** | 機械 + test-reviewer |
| G7 可達性 | 豁免 | 要 |
| S smoke | 要 | 要 |
| G9 spec-oracle | **不派** | 金流 / 權限 / 不可逆資料(旗標或路徑),或 S4 有分歧才派 |
| G10 code-adversary | **要** | 要 |
| `ask_user` 的處置 | 同 full | 常設決策 → 預設 accepted_risk、不擋推(PR 頂端列出,可推翻);bug 的檔命中 risk_paths 才停下來等人 |

豁免的關**留在證據表上**,note 寫「lite 車道不要求」,`dashboard.json` 與 `_yield.jsonl` 都記 `lane` ——
「沒檢查」和「檢查過」在證據上必須分得出來。

## 關卡:順序就是花錢的順序

```
腳本判定 · 幾乎不花錢 · 全綠才往下
  G0  spec-lint        schema + 完備性六類 + 可測性 + 車道旗標;印出車道與 risk_paths 命中(S5 照抄)
  G1  freeze-check     規格指紋 + 可解析性。指紋不符時跑 spec-diff:行為改變 → 退回 S5;事實修正 → 記錄後重新凍結
  G2  freeze-check     規格測試指紋
  G2b test-review      測試在凍結前審過,而且審的和凍結的是同一批檔
  G3  lint             只看變更的檔案;既有債的基準線推給 lint 工具自己(例如 swiftlint 的 --baseline)
  G4  測試             跑 pipeline.yaml 的 test 指令。沒設定 = 失敗,不是跳過。
                       同一棵樹(工作樹指紋)綠過就沿用,note 標「沿用」;只快取綠,快取在 git 目錄,不要碰它
  G5  red-capture      6a/6b:分類 + 三方對帳;6c 明列 deferred,不是豁免。lite 車道不要求
  G6  traceability     6a/6b Scenario ↔ RED 測試雙向;6c 明列交 S9b
  G7  可達性           新增的型別有沒有人建構它。lite 車道不要求
────────────────────────────────────────────
  S   smoke            用真的入口跑一次;6c 逐 Scenario/example 對到本輪實際檔案。證據要新鮮(工作樹指紋對得上)。
                       設了 smoke_max_s 就順便當效能底線,整支超過就 FAIL。沒過,下面全部不跑
────────────────────────────────────────────
付費判定
  G9   spec-oracle     隔離,只憑規格寫驗收測試。lite 不派;full 只在金流 / 權限 / 不可逆資料或 S4 有分歧時派
  G10  code-adversary  每條主張附可執行的重現,分三類;效能四項(主執行緒 / N+1 / 無上限列表 / 沒取消)也在它清單上
       mutation         審查者開的改壞清單由腳本逐條跑(只跑本卡的測試):存活 = must_fix
```

「每個 example 都有測試覆蓋」沒有獨立的關卡,由 spec-lint + traceability + test-review 三邊夾住。

### G9 失敗了算誰的

規格的 `examples` 當裁判:

| oracle 的斷言 | 處置 |
|---|---|
| 與某條 example **矛盾** | oracle 錯,自動作廢 |
| 與某條 example **一致**但實作沒過 | 實作有 bug → **擋** |
| 落在所有 example **之外**且紅了 | **`ask_user`** → 附問句上 PR 留言問人,**不擋、不修** |

第三列是明確接受殘留風險:擋的話 oracle 可以無中生有任意需求,迴圈永遠不收斂;
所以它必須以問題的形式在 PR 上具名出現,答案會被記下來。

### G10 的三類與重現形式

| class | 主張 | 重現 | 判定 |
|---|---|---|---|
| `must_fix` | 違反某組 example | 一條會紅的測試 | 跑得紅 → 修;跑得綠 → 作廢 |
| `must_fix` | 資安 / 架構違規(rules_files 的鐵則) | 一條會命中的指令 | 實際跑 |
| `must_fix` | 測試假綠 | 審查者只開改壞清單;腳本跑出存活的那條(`M-n`) | `mutation … run M-n`:存活 → 修(補測試);被殺 → 已解 |
| `ask_user` | example 沒涵蓋的 bug、極端 edge case | 一條會紅的測試 + 問句 | 紅 → 問人;綠 → 作廢 |
| `overbuilt` | 例子外的公開介面 / 抽象層 | 指名哪個介面沒有任何 example 用到 | 擋,拿掉 |

成立的 `must_fix`,**那條重現測試直接進 `regression/` 命名空間**。
`ask_user` 人說要防的,那條測試變成新 example 的規格測試(走 S7 重新擷取 RED)。

## 迴圈與收斂:由 `loop` 腳本數,不靠自律

```
loop <spec> fix F-n          第 3 次會被拒(parked);F-n 必須存在於 findings.json
loop <spec> resolved F-n     重現不紅了;parked / flipflop 之後**不能**用它自己解除
loop <spec> reappear F-n     解過又出現 → flipflop,立即停
loop <spec> redispatch G10   第 2 次會被拒
loop <spec> decided F-n ship|hold|respec   人在 PR 上決定了 —— 唯一能解除 parked / flipflop 的動詞
loop <spec> check            有沒有任何一條停住(dashboard 也讀)
loop <spec> waive G9/10 <類別> --note "<為什麼>" --quote "<chiao 的原話>"   chiao 明確指示的豁免
```

人回答之後:`decided ship` → `findings set F-n accepted_risk`,重跑 dashboard,PR 留言變乾淨;
`decided respec` → 退回 S5 走規格改動;`decided hold` → 分支停在這,`runs --set` 標 blocked。
停下來不是叫人看程式碼,是 PR 留言上多一行選擇題(「F-3 修 2 次未果 —— 照樣出貨 / 分支停在這 / 回頭改規格?」)。

**修完之後:**
- **重跑 G0–G7**(腳本,幾乎免費)+ 那條重現測試 + **smoke(一律重跑)**:dashboard 要求 smoke 指紋與工作樹一致,
  對不上就判 S 過期、G9/10 變「未跑」
- **不重派整張 G9/G10,改派增量審查 `fix-reviewer`(G10-fix)**:只給它 `findings fix-diff`(上次審過的樹 → 現在)
  和要修的 finding,問修好了沒、有沒有帶進新問題(派法見 `references/dispatch-prompts.md`)。
  派完記 `findings dispatched --gate G10-fix --finding F-n`。它**不算** G10 重派(G10 整張最多重派 **1 次** 不變);
  它提出的新 must_fix 照常進 loop
- dashboard 從派遣時開始,用增量審查一段一段往後接:每一段的起點是上一段審完的狀態,點名的 finding 在上一段審完之後有 `loop fix`。
  **沒有 `loop fix` 紀錄的審查後變更(臨時加功能)接不上 → 整張重審。** 小改也要增量審查,沒有免審門檻
- 接的是**本卡自己改動的指紋**,所以併 main 不會打斷這條鏈(見 S10¾)

### 常設決策(`specs/policy.yaml`)

chiao 對「要不要防這個情境」的回答,下一張卡不該再問一次。

```yaml
policies:
  - id: P-001
    situation: 一句話講情境(不是這張卡的細節,是會再遇到的那一類)
    decision: accepted_risk     # 或 added_example(補 example 並修)
    source: <來源卡>
    date: 2026-11-16
```

- **比對**:`ask_user` 證實後讀 policy.yaml,有一條講的就是這個情境 → `findings set F-n <那條的決定> --policy P-n`
  (腳本驗 P-n 存在、決定一致);拿不準就當沒對到
- `accepted_risk` → 不擋推;`added_example` → 走 S7 補 example 並修。規格改了照樣「要重新批准」
- 依常設決策處理的,PR 留言頂端逐條列出依哪條;套錯了人用 `findings set` 推翻(不帶 `--policy`)
- policy.yaml 那條被刪或改了決定 → dashboard 回到「需要你決定」
- **每次 chiao 回答 ask_user(PR 上,或 S5 的「要不要防」)**,提議一條新項目(選擇題:記成常設決策 / 只這次),
  chiao 確認才寫進本卡 worktree 的 `specs/policy.yaml`,跟著這張卡的 PR 進整合分支。不在指紋裡
- 寫壞(YAML 錯、缺欄、id 重複)→ 一條都不套,`findings set --policy` 拒絕並講出哪裡壞

### 豁免(`loop waive`)

**只有 chiao 的明確指示能下,orchestrator 不得自行豁免。** 用在 G9/10 卡住、沒有合規路徑的時候
(審查過期但 G10 已經重派過、額度用完派不出去):

- 先停下來問 chiao(PR 留言的「需要你決定」或直接在 session 問),給選擇題:重審 / 照現狀(豁免)/ 停在這
- chiao 回答了才跑 `loop waive`;`--quote` 逐字貼他的原話。類別是固定選項:
  `false-block` 誤擋 · `tool-failure` 工具故障 · `accepted-risk` 接受風險 · `out-of-scope` 原因在本卡之外
- 只收 G9/10,只蓋「審查沒對到現在的樹」(過期、沒派、派遣紀錄無效)。沒處理完的 finding 走
  `loop decided` / `findings set`;腳本關與 smoke 不收豁免 —— 誤擋就修關卡規則
- 豁免綁在下的當下那棵樹上,之後改了程式就失效,要再問一次
- 證據表的 G9/10 寫「chiao 豁免 W-n」並列在「已豁免」(含原話),不擋自動推
- commit 訊息帶 `loop waive` 印出的 `Waived: specs/<name>/evidence/loop.json#W-n`。**不寫「代批」**

## 模型與額度

**每次派遣前先跑 `dispatch`,照它印的那行派 —— `model` 一定要傳,不自己挑**:

```bash
scripts/gates/dispatch specs/{name}/spec.yaml S8                # 印出 Agent(subagent_type=…, description=…, model="sonnet", prompt=...)
scripts/gates/dispatch specs/{name}/spec.yaml S8 --result fail  # 寫程式的站:交回後該站的關卡沒過(過了寫 pass)
```

- 模型查 `specs/pipeline.yaml` 的 `models`(站 × 車道),沒寫的格子用 `_config.DEFAULTS`;`config-check` 印出生效的整張表。
  一格可以寫模型名,或 `{model: opus, effort: xhigh}`
- `description` 照印的用(`<站> <agent> <卡名>`)—— 成本歸屬靠它
- 派遣一律用 `agents/` 底下的精簡定義,不要用 `general-purpose`(tool schema 佔它開機費的九成)
- **連續失敗就升級**:寫程式的站交回後記 `--result` —— S7 看 `red-capture`(lite 看 `test-review --mechanical-only`);
  S8 看 G0–G7 + smoke;S9c 看那條重現不再紅、G0–G7 + smoke 綠;S12 看 CI。同一站最近 2 次同模型都 `fail` →
  下次 `dispatch` 自動升一級(最高到 opus),只影響這張卡這一站。不多給修的次數。
  審查類的站(S3、S7½、G9、G10、G10-fix)不記 `--result`;S4 例外,記有沒有分歧(給 G9 看)
- **撞到 Fable 額度上限**(派遣回來是 `You've reached your Fable limit`):`dispatch … <站> --degraded`,照它印的重派一次;
  G10 另外記 `findings dispatched --gate G10 --model opus --degraded`。證據表會出「降級審查」標籤,不擋推。
  **不准為了省額度先用便宜的派** —— 用哪個模型只看 `dispatch` 印的
- 主 session(orchestrator)的模型是人開 session 時選的,這張表管不到

## context 紀律:錢花在重讀,不是思考

1. **不 `Read` 圖片。** 截圖的判定已經在 `smoke-results.json`(每條 SC 的 `ok`);圖片進 context 之後每一回合都重讀。
   給人看 → 證據表 / PR 留言掛檔名。真的非看不可(smoke 判定和規格對不上、要決定 ask_user)→ 只讀那一張,
   讀完立刻寫下結論,不要再讀第二次。
2. **斷點換 session —— 跑 `handoff`,不是自律。** `evidence/` 就是交接格式:
   S6 定稿 → S7、S7½ 凍結 → S8、S8 交回 → S9,各跑一次 `scripts/gates/handoff specs/{name}/spec.yaml <下一站>`。
   它從主 checkout 開一個背景 session(`claude --bg`,auto 權限)帶 `--resume` 接下一站,印一行 id 就結束。
   **印出那一行之後這個 session 不再做任何事** —— 同一張卡兩個 session 一起動,誰的證據都不可信。
   開不起來(退出 1)→ 它已經把手動指令印出來、狀態寫成等人,照原話轉告 chiao 就停。
   S9 裡的修正迴圈不拆。背景 session 做完不會自己結束:`handoff` 每次停掉更早的,`cleanup` 收尾全停;
   進度用 `claude attach <id>` 看。

## 量測(人看的,跑卡用不到)

`runs --yield`(哪道關擋過東西、豁免點名、升級率)、`runs --cost`(每卡 token、派遣次數、等人多久)、
`scripts/bench/recall`(召回考題)、`/workflow:escape`(漏網)的用法與判讀在 README「量測與調整」。
跑卡時要做的只有:dashboard 傳 `--trigger`、派完記 `findings dispatched`、狀態變動跑 `runs --set`
(等人加 `--blocked-on human`)、修已 merge 的行為先登記漏網(S1)。
召回考題一次 G10 審查就吃數百萬 token,整輪要先跟人確認,不要順手跑。

## Related

- `references/spec-template.yaml`(規格格式,通得過自己的 spec-lint)、`references/dispatch-prompts.md`(各 agent 的派遣 prompt 骨架)
- `scripts/gates/*` 關卡的實作;`agents/*` 各站的定義(frontmatter 只是沒經過 `dispatch` 時的缺省)
- `templates/ci/*` S12 的 CI 範本(裝進專案是人的決定);`commands/workflow/init.md` S0 問卷
- `eli5` skill —— S5 的說明頁;`test-writer` / `rd-implementer` —— 專案自備的兩個 skill
- `PIPELINE.md` —— 對外的簡介(不是鏡像,只是入口)
