# claude-workflow

一條 spec-driven 的開發流水線,給 [Claude Code](https://claude.com/claude-code) 用。

**目標:你不再讀程式碼,但你知道它是對的 —— 因為每一句「這是對的」都得跑得出來。**

---

## 為什麼

程式和測試是**同一個模型、從同一份規格、用同一種理解**產生的。
所以「測試綠了」只證明它跟自己一致,不證明它是對的。

目前唯一站在這個圈外面的檢查,就是人去讀程式碼。

這條 pipeline 把每一個「AI 說 OK」換成「機器跑得出來」,讓人可以安全地從圈外走開。

### 四個洞與補法

| 洞 | 為什麼測試抓不到 | 補法 |
|---|---|---|
| **測試根本沒在測東西** | 斷言有回傳值就好、只把 mock 測了一遍 | 實作前先跑一次;**那時就綠的測試是假的** |
| **測試是照著程式改出來的** | 紅了改不過就把測試放寬 | 紅過就上鎖;要改是明確事件,退回重來 |
| **程式和測試一起誤讀規格** | 兩邊都以為是 A,規格講的是 B。全綠 | 第二個讀者,**只給規格不給程式碼** |
| **AI 說有 bug 但沒人能驗** | 只好丟給人判 | 要它把 bug **演出來**;演不出來自動作廢 |

---

## 人類固定出現兩次,第三次只在有事時

```
S1  識別              scan-siblings:誰在飛、會不會撞到
S2  worktree
S3  起草              全 codebase scope audit + spec-grill
S4  歧義偵測          spec-reader ×2(隔離,只看規格)
S5  ⏸ 你批准說明頁     白話 + 分歧選擇題 + N/A 主張 + 碰撞警告
S6  定稿凍結          spec-lint + 反向回譯 + 指紋
S7  測試 RED          stub-first → 格式化 → red-capture
S7½ 審測試            test-review + test-reviewer → 才凍結
S8  實作 GREEN        green-writer:只做 examples 涵蓋的事;交回前自跑 G3/G4/G7(dashboard --self-check)
S9a 腳本關卡 G0–G7
S9b smoke             真的入口跑一次;沒過不派審查
S9c 付費審查 G9/G10   三類分流,loop 腳本數次數;卡住時只有你能豁免(loop waive)
S9d pre-commit 證據表  候選快照已 stage 才能 commit;絕不自動推
S10 commit
S10½ delivery 證據表   批准快照已 commit 且乾淨才可推
S10¾ 同步 main        merge 不 rebase;本卡的改動沒變就不重審,smoke 一律重跑
S11 自動推 + 開 PR    證據表貼成留言;有「需要你決定」才叫你
S12 CI 獨立重跑       ci: none 就跳過
S13 ⏸ 你按 merge      merge 後 cleanup 清掉這張卡的 worktree(先確認已落地、沒有沒存的改動)
```

**沒有一次需要你讀程式碼。** 你判斷的是**意圖**(S5)和 PR 上的**選擇題**(有的話)。
第一次在一個專案用,先跑 `/workflow:init` 問卷(S0)。

---

## 關卡:順序就是花錢的順序

```
腳本判定 · 幾乎不花錢 · 全綠才往下
  G0  spec-lint        schema + 完備性六類 + 可測性
  G1  freeze-check     規格指紋 + 可解析性
  G2  freeze-check     規格測試指紋
  G2b test-review      測試在凍結前審過,審的和凍結的是同一批檔
  G3  lint             只看變更的檔案
  G4  測試             沒設指令 = 失敗,不是跳過
  G5  red-capture      六類 failure_class + 三方對帳
  G6  traceability     Scenario ↔ 測試雙向
  G7  可達性           新增的型別有沒有人建構它
────────────────────────────────────────────
  S   smoke            用真的入口跑一次;沒過下面全部不跑
────────────────────────────────────────────
付費判定
  G9   spec-oracle     隔離的第二讀者,只憑規格寫驗收測試;full 卡只在金流 / 權限 / 不可逆資料或 S4 有分歧時派
  G10  code-adversary  每條主張附可執行的重現;must_fix / ask_user / overbuilt
       mutation         審查者只開「改壞清單」,腳本逐條套用 → 只跑本卡的測試 → 還原;存活的直接是 must_fix
       fix-reviewer    審查後的修正只派增量審查:修好了沒、有沒有帶進新問題
```

**絕不花錢請 AI 去審一個腳本本來就會擋掉的東西。**

---

## 安裝

```bash
brew install --cask claude
brew install gh          # 或 glab

git clone https://github.com/<you>/claude-workflow.git ~/code/claude-workflow
~/code/claude-workflow/scripts/setup.sh
```

`setup.sh` 把這個 repo 裝成 Claude Code plugin `workflow@claude-workflow`(skill、slash commands、八個精簡 agent),
舊版留在 `~/.claude` 的 symlink 會先搬進備份。**裝完要重啟 Claude Code session 才會載入。**

裝的是 GitHub 上整合分支的那一版,複製進 `~/.claude/plugins/cache`,clone 下來的工作樹怎麼切分支都不影響線上:

- **發新版**:PR 裡把 `.claude-plugin/plugin.json` 的 `version` 調高 → merge → 打 tag →
  `claude plugin marketplace update claude-workflow && claude plugin update workflow@claude-workflow`。
  沒調 `version` 的 merge 不會換掉已裝的版本
- **試開發中的分支**:`claude --plugin-dir <worktree>` 開的 session 用那棵樹,蓋過已裝的版本,只影響那一個 session

### 每個專案

```bash
cp ~/code/claude-workflow/templates/project-AGENTS.md.template <repo>/AGENTS.md
~/code/claude-workflow/scripts/init-project.sh ios <repo>
```

會 scaffold 三件事:

- `<repo>/.claude/skills/` —— 兩個專案自備的 skill(`test-writer`、`rd-implementer`)
- `<repo>/specs/pipeline.yaml` —— **機器可讀**的技術棧綁定,給關卡腳本用
- `<repo>/.gitignore` 加三條 —— 截圖、smoke 產物、測試原始輸出只留本機;判定用的 JSON 照常進 git

兩層設定的分工:**AGENTS.md 是寫給 AI 讀的散文,`pipeline.yaml` 是給腳本讀的。**

---

## Slash commands

| 指令 | 做什麼 |
|---|---|
| `/workflow:run <描述>` | 完整流程 |
| `/workflow:spec` | 只寫規格,停在 S6 |
| `/workflow:test` | 寫測試並擷取 RED 證據 |
| `/workflow:implement` | 實作到全綠 |
| `/workflow:init` | 第一次用:問卷 → `specs/pipeline.yaml` |
| `/workflow:verify` | 跑 S9:腳本 → smoke → 付費審查 |
| `/workflow:dashboard` | 產出證據表 |
| `/workflow:runs` | 跨 worktree 看誰卡在哪、誰在等你 |
| `/workflow:escape <一句話>` | 上線後發現的 bug 登記成漏網紀錄,追查是哪張卡、本該哪一關擋到 |
| `scripts/gates/runs --yield` | 哪道關擋過東西、擋了幾次;跑過 ≥5 次從沒擋過的會被點名 |

---

## 同時進行多個需求

**pipeline,不是 parallel。** 機器階段 30–60 分鐘、人類階段約 6 分鐘,比例 7:1 ——
所以要讓「你審 A 的說明頁時 B 正在跑建置」,而不是 N 個功能各自來打擾你。
實務建議同時 2–3 個。

一個功能一個 session、一個 worktree。**共享狀態放檔案系統,不需要協調者:**

```bash
scripts/gates/scan-siblings <spec>   # 能力清單 + impact.files 碰撞警告
scripts/gates/runs                   # 誰卡在哪、誰在等你
```

碰撞偵測在**寫程式之前**就把「這兩個分支都會動 MeView 和 AppContainer」講出來,
比合併時才發現便宜得多。

---

## 量測與調整

跑卡用不到,是人決定「這道關還該不該留、模型要不要換」時看的。

### 命中率:`runs --yield`

`dashboard` 每跑一次追加一筆到 `specs/_yield.jsonl`(append-only,跨功能累積):
每道關過或擋、需要注意的標籤、審查提出/證實幾條。`runs --yield` 彙整成「每道關擋下 / 跑過」,
**跑過 ≥5 次從沒擋過東西的會被點名** —— 那是問「它還該不該留」的時候。

- 每筆另記 `review_state`(G9/10 為什麼沒過:`upstream_red` 腳本或 smoke 沒過所以沒派、`not_dispatched`、
  `invalid_dispatch`、`stale` 審查過期、`findings_pending`、`pass`)與 `trigger`。舊紀錄沒有這兩欄,不回填
- `waivers` 記這次證據表套用的豁免(id、關、類別、時間),被豁免的關在 `gates` 記**沒過**(它確實擋了)。
  依關、依類別統計,同一筆豁免只算一次;**同一關 30 天內被豁免 ≥3 次會點名** —— 該檢討這關的規則了
- 每個「站 × 車道 × 起始模型」第一次就過的比例與升級率;**升級率超過 30% 會點名**,提示把那格調高一級
- **lite 砍過頭的訊號**:lite 卡的 G10 must_fix 平均條數(基準約 3)與 G10 重派次數明顯上升 → 把對應的關加回 lite

### 成本與時間:`runs --cost`

不另外記帳 —— 直接讀 Claude Code 自己留的 session 紀錄(`~/.claude/projects/<專案>/`),
依「卡 × 站 × 模型」列 input / output / cache 讀 / cache 寫:

- 同一則回應在紀錄裡會拆成好幾行、帶一樣的 usage,依 `(message.id, requestId)` 去重
- subagent 靠派遣的 `description`(`<站> <agent> <卡名>`)歸屬;主 session 看 `cwd` 在不在 `.worktrees/<卡>`,
  在根目錄的才用 status.json history 的時間區段。對不上的歸「未歸屬」,不猜;未歸屬佔比太高代表歸屬方法不可靠
- 紀錄格式不是公開介面:必要欄位缺了、或冒出新的 `*_tokens` 欄位,就報錯不算 0
- 訂閱制只記 token 數,不換算金額;不同模型吃額度的速度不同,跨模型比較要另外加權
- 紀錄會被 `cleanupPeriodDays`(預設 30 天)清掉,要留基準就把它調高
- 時間:每張卡 history 首筆到末筆的總長,與 `blocked_on: human` 區段的佔比

### 召回考題:`scripts/bench/recall`

換審查的模型、effort 或 prompt 之前與之後各跑一次,看還抓不抓得到當初那些 must_fix ——
「換便宜的模型審得一樣好」只能這樣驗。

```bash
scripts/bench/recall inventory --repo <專案> > q.json      # 盤點題目(不花 token)
scripts/bench/recall validate q.json [--setup "npm ci"]    # 原本的回歸測試:修正前要紅、修正後要綠(不花 token)
scripts/bench/recall run q.json --model fable --effort xhigh --setup "npm ci" --out r.json [--only <卡@樹>] [--limit N]
```

- `--setup` 在每棵新建的樹先跑一次。要裝依賴的專案一定要給:沒給的話 repro 只會因為缺依賴非零,整輪判定是假的。
  setup 失敗就直接停;結果的 config 會記下用了什麼
- 題目 = 歷史上 fixed 的 G10 must_fix,輸入是「修正前的樹 + 規格」(來自派遣時留的 `refs/pipeline/dispatch/…`);
  負樣本 = 派過 G10、零 must_fix 的乾淨卡
- 判定全機械:審查者每條 must_fix 交一條 repro,在修正前的樹上非零、修正後為零 → 命中;負樣本上非零 → 誤擋。
  測試假綠類不交 repro:改壞清單每一條由 `mutation … try` 在兩棵樹上各跑一次,修正前存活、修正後被殺 → 命中;任一邊判不了 → 判不準
- validate 判不成立(踢出分母)只有兩種:回歸測試真的跑了、修正前卻綠;修正後的樹本身不綠。
  驗不了的 —— 測試假綠類、回歸測試放在 `specs/` 底下、修正後的樹找不到那個檔 —— 標 null,照計入
- 一份輸入有多條已知 finding 時只數命中條數(上限 = 已知條數),不逐條對到是哪一條
- 審查者用 headless `claude -p` 跑 `agents/code-adversary.md`,隔離使用者層級的 hook 與 plugin;
  結果記 model、effort、prompt 版本(agent 定義 + bench prompt 的雜湊)與實際用到的模型
- 一次 G10 審查的 cache 讀取中位數約 4.8M token、全吃 Fable 額度 —— 整輪要先確認再跑

### 漏網:`/workflow:escape`

上線後才發現的 bug,講一句話,orchestrator 追查所屬卡、本該哪一關擋到、為何沒擋到,確認後用
`scripts/gates/escape add` 寫進 `specs/_escapes.jsonl`,自己一個小 PR。召回考題量「抓不抓得到已知的蟲」,
這裡量「哪些蟲根本沒被抓過」—— 兩個都要看。

- 嚴重度、本該擋到的關、為何沒擋到都是固定選項,才統計得出哪一類最常漏(`scripts/gates/escape list`)
- 追查不出來就填 `unknown`,不要猜;不是 pipeline 的卡造成的填 `--card none --why outside`

### 模型表

`config-check` 印出生效的「站 × 車道」模型表(預設在 `_config.DEFAULTS`,專案用 `pipeline.yaml` 的 `models` 覆寫)。
目前的預設是一次換掉 7 格的,每一站自己的過關率與升級率分得開,但整張卡的指標 —— 每張卡成本、證據表次數、
G10 must_fix 條數、漏網 —— 變差時分不出是哪一站。那時從最可疑的一格開始,在專案的 `pipeline.yaml` 寫回舊值,
每退一格跑幾張卡再看,不要一次全退。舊值:S3 lite fable、S4 第二個讀者 opus、S7 lite opus、S8 / S9c / S12 兩條車道都 opus。

升級最高到 opus:Fable 額度只留給表上本來就用它的站(S3 full、G10)。派遣一律走 `agents/` 底下的精簡定義 ——
實測開機費 `general-purpose` 31,554 token,`spec-reader`(零工具)3,137,差距九成是 tool schema。

---

## 目錄

```
claude-workflow/
├── .claude-plugin/                 plugin.json(版本、指令名稱)、marketplace.json
├── skills/workflow-orchestrator/
│   ├── SKILL.md                    ← 唯一的規範來源
│   ├── PIPELINE.md                 ← 入口(不是鏡像)
│   └── references/
│       ├── spec-template.yaml      通得過自己的 spec-lint
│       └── dispatch-prompts.md
├── agents/                          精簡定義(節錄;模型看 scripts/gates/dispatch)
│   ├── spec-grill.md               挑洞,兼第一個讀者
│   ├── spec-reader.md              隔離,tools: []
│   ├── spec-oracle.md              隔離,tools: []
│   ├── code-adversary.md           有 Bash,要真的去跑重現;測試假綠只開改壞清單,由腳本跑
│   ├── fix-reviewer.md             審查後的修正只看那段 diff(增量審查)
│   ├── red-writer.md               S7 寫測試並擷取 RED 證據
│   └── green-writer.md             S8 實作;「衝突就停」寫死在定義裡
├── scripts/
│   ├── gates/                       關卡的實作(+ smoke / test-review / findings / mutation / loop / pr-comment / cleanup / dispatch)
│   ├── setup.sh
│   └── init-project.sh
├── commands/                        slash commands
└── templates/
    ├── project-AGENTS.md.template
    └── skills/{android,ios}/        每個 stack 兩個:test-writer、rd-implementer
```

---

## 關卡腳本自己的測試

```bash
scripts/gates/tests/run
```

```bash
scripts/gates/tests/mutate     # 測試自己有沒有牙齒
```

**驗收標準是變異存活率,不是測試條數。**

`mutate` 把已知的破壞逐一注入關卡腳本,跑測試,看有沒有被抓到。
存活 = 那條防線目前是裝飾品。`--max-survivors N` 可以當 CI 門檻。

軌跡:對抗審查初測 **1/29 被殺(存活 97%)** → 現在 **54 條變異全被殺(存活 0%)**。

77 條測試,每一條都對應真實出過的錯,不是為了覆蓋率而寫:

- 完備性指向別的 Requirement 的 Scenario(挑洞者抓到的,linter 當時擋不住)
- 指紋一致但 YAML 載不進來(切片凍結了一個解析不了的規格)
- 參數化測試的 issue 行格式(錨點選錯把 4 條正常測試誤判成沒跑)
- 測試掛住導致後面靜默不執行(只解析結果會誤報成全過)
- 可達性搜尋外包給 `git grep -E`(POSIX ERE 不支援 `\b`,pattern 靜默匹配不到)

**一個反覆出現的失誤模式:用「本來就會通過」的案例去驗一個檢查。**
這在開發過程中出現四次 —— 用沒有測試檔的乾淨 struct 驗可達性、
用 `TBD` 驗中文佔位符偵測、斷言 `"mapping" in out` 卻被 YAML 錯誤訊息滿足、
斷言 `"error" in out` 卻被統計行滿足。每一次那個檢查都看起來有效,其實沒有。
`mutate` 存在的理由就是把「這條測試真的守著那個行為嗎」自動化,不靠自覺。

**門檻要照語言校。** 中文密度高,一句 33 個字的話低於拉丁文校出來的 40 字上限而漏過;
中文另設 20 字門檻,純 ASCII 無空白的 token(query 參數、識別字)則不受長度規則管。

**兩個方向都要測。** 可達性那條的假訊號是「全部誤報成到不了」——
只測「該擋有沒有擋」看不出來,要有「該過有沒有過」才抓得到。
反過來,存活的變異幾乎全是把某個 `f.error` 換成 `pass` ——
**沉默地放行**才是最危險的失效方向,而只驗「正常情況能不能過」對它毫無保護力。

## 核心原則

1. **證據** —— 每一句「這是對的」都要跑得出來。附不出重現就自動作廢,不需要人裁決。
2. **凍結** —— 規格批准後凍結,測試 RED 後凍結。要改是明確事件。
3. **成本** —— 腳本關卡全綠才啟動付費關卡。
4. **隔離** —— 獨立讀者看不到程式碼,那是它存在的全部理由。
5. **缺席** —— 「必須附重現」會低估缺席類問題,所以可達性是獨立的機械關卡。

---

## 這條線本身是怎麼驗證的

設計不是推理出來的。它在一個真實的 iOS 專案上跑完一個完整功能
(規格 → 59 條測試 → 實作 → 關卡 → pre-commit 證據表 → commit → delivery 證據表),
過程中撞出**九個設計缺陷**並全部修正,包括:

- 「實作前就綠 = 假測試」會誤判純值型別 → 改成書面豁免 + 機械條件
- `failure_class` 漏了「掛住」—— 它會讓後面的測試靜默不執行
- lint gate 要求整包乾淨,在有歷史債的 repo 上等於從第一天就失效
- 「必須附重現」低估缺席類問題 → 新增可達性關卡(已用變異驗證)
- **規格從來沒被機器讀過** —— 凍結了一個載不進來的 YAML,凍得很成功但毫無意義

最後一條是 `spec-lint` 第一次執行就抓到的。

---

## License

隨意取用。建議:對外分享用 MIT;自用可以不放 license。
