# 参与贡献 / Contributing

## 先选对地方 / Pick the right place

| 你想做的事 / You want to | 去哪 / Where |
|---|---|
| 问怎么用、贴配置、晒截图 / Ask usage, share setups | [Discussions · General](https://github.com/SLKUI/banlance/discussions/categories/general) |
| 提功能建议 / Suggest a feature | [Discussions · Ideas](https://github.com/SLKUI/banlance/discussions/categories/ideas) |
| 报一个能复现的错误 / Report a reproducible bug | [Issues · Bug](https://github.com/SLKUI/banlance/issues/new?template=bug_report.yml) |
| 提交代码 / Send code | Pull Request，说明动机、验证方式与影响范围 |

Issues **只收 Bug 和待办**；提问、想法、闲聊一律走 Discussions。
Issues are **for bugs and tasks only**; questions, ideas and chat belong in Discussions.

## 提交前请确认 / Before you open a PR

1. `swift build` 与 `swift test` 通过（26 项单元测试）。
2. UI 改动附真机截图（中英双语各一张）。
3. 涉及 SMC 写入的改动必须回读校验，并在 PR 里写清机型、macOS 版本与实测结果。
4. 不要引入第三方运行时代码；新增依赖需先开 Issue 讨论许可。
5. 文案一律中英双版，术语与现有界面保持一致。

1. `swift build` and `swift test` pass (26 unit tests).
2. UI changes come with real-device screenshots, one per language.
3. SMC writes must be read-back verified; state model, macOS version and measured result in the PR.
4. No third-party runtime code; discuss any new dependency (and its license) in an Issue first.
5. All copy is bilingual and consistent with existing terminology.

## 安全底线 / Safety floor

- 95°C 无条件全速、主 App 退出/超时恢复系统 Auto 等兜底逻辑不接受「可选关闭」的改动。
- 不要建议用户与其他风扇控制软件同时写 SMC。
