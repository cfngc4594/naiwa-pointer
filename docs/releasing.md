# macOS 构建与发布

本文档面向项目维护者，说明 GitHub Actions 的签名配置、发布流程和失败重试方式。

工作流 `.github/workflows/release.yml` 构建 Apple Silicon（arm64）应用，支持 macOS 14 及以上版本。通过 Developer ID 签名、Apple 公证和完整性验证后，DMG 安装包发布至本仓库的 GitHub Releases。

## 签名配置

在组织的 **Settings → Secrets and variables → Actions** 中配置以下项目。每项的 **Repository access** 选择 **Selected repositories**，并授权 `massbug/naiwa-pointer`。

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Secret | `APPLE_CERTIFICATE_P12_BASE64` | 包含 Developer ID Application 证书和私钥的加密 `.p12` 文件，使用单行 Base64 编码 |
| Secret | `APPLE_CERTIFICATE_PASSWORD` | `.p12` 文件的导出密码 |
| Secret | `APPLE_API_PRIVATE_KEY` | App Store Connect 团队 API Key 的 `.p8` 文件原文，保留首尾标记和换行 |
| Secret | `APPLE_API_KEY_ID` | 团队 API Key 的 Key ID |
| Secret | `APPLE_API_ISSUER_ID` | 团队 API Key 的 Issuer ID |
| Variable | `APPLE_TEAM_ID` | Apple Developer 团队的 10 位 Team ID |
| Variable | `APPLE_SIGNING_IDENTITY` | Developer ID Application 证书的 40 位 SHA-1 指纹 |

签名私钥和密码仅存储于 Secrets，不应提交至版本控制。仓库中的 Developer ID G2 中间证书来自 [Apple PKI](https://www.apple.com/certificateauthority/)，属于公开证书，不包含签名私钥。同名仓库级或环境级配置可能覆盖组织级配置，应保持其值一致或删除重复配置。

签名任务使用 `macos-signing` 环境。需要人工审批时，可在仓库的 **Settings → Environments** 中配置该环境的审核人和允许发布的分支。环境审批仅约束引用该环境的任务；组织级 Secrets 仍可被获授权仓库中的其他工作流引用。

发布任务使用 GitHub 自动提供的 `GITHUB_TOKEN`，并单独申请 `contents: write` 权限。构建和签名任务的仓库访问权限为只读。

## 发布流程

工作流仅接受从 `main` 分支发起的手动运行：

1. 确认 **Check release tooling** 检查通过。
2. 进入 **Actions → Release macOS DMG → Run workflow**，选择 `main` 分支。
3. 启用 `sign_and_publish` 以签名并发布；关闭此选项时仅生成未签名构建产物。
4. 在运行摘要中核对源码提交、版本号及未签名压缩包的 SHA-256。如已配置环境审批，审核并批准 `macos-signing` 部署。
5. 运行成功后，在本仓库的 GitHub Releases 下载发布文件。

每次运行固定使用触发时的完整提交 SHA。版本号从该提交 `scripts/build_app.sh` 中的 `CFBundleShortVersionString` 读取，不自动递增。同版本 Release 或标签已存在时，工作流停止；发布新版本前需更新源码中的版本号。

| 发布文件 | 内容 |
| --- | --- |
| `NaiwaPointer-<version>-arm64.dmg` | 已签名、公证并附加公证票据的安装包 |
| `SHA256SUMS.txt` | 安装包的 SHA-256 校验值 |
| `release.json` | 源码提交、构建版本、签名身份及公证记录 |

Release 标签使用 `v<version>`，标题使用 `Naiwa Pointer v<version>`。正文包含安装方法、SHA-256 校验命令、签名与公证说明、源码提交和构建记录，并使用 GitHub 自动生成的 Release Notes 补充更新内容。

## 任务划分与重试

工作流由四个独立任务组成，按以下顺序执行：

```text
prepare → build → sign → publish
```

| 任务 | 职责 | 使用 Apple 凭据 |
| --- | --- | --- |
| `prepare` | 读取版本号并检查是否已发布 | 否 |
| `build` | 编译、验证并上传未签名应用 | 否 |
| `sign` | 校验构建产物，完成签名、DMG 公证和分发验证 | 是，仅签名步骤 |
| `publish` | 校验最终产物并发布 Release | 否 |

构建与签名任务使用独立的运行器。签名任务通过构建任务输出的产物 ID 下载未签名应用，并校验 SHA-256 和应用结构，不执行构建脚本。

| 失败阶段 | 重试方式 | 复用的产物 |
| --- | --- | --- |
| 构建 | 重试 `build` 及后续任务 | 无，重新编译 |
| 签名 | 在同一次运行中选择 **Re-run failed jobs**，或重试 `sign` 任务 | 已成功生成的未签名应用 |
| 发布 | 重试 `publish` 任务 | 已完成签名、公证和验证的发布文件 |

GitHub 会保留未重试任务的输出，并重新运行依赖失败任务的后续任务。**Re-run all jobs** 会重新编译。构建产物、签名产物和公证回执保留 14 天；产物被删除或过期后，需要发起新构建。

发布任务先将版本标签绑定到已签名产物的源码提交，再创建 Release 草稿；若已有标签，校验其实际指向，附注标签会解析到最终提交。附件上传完成后再次校验标签，指向不一致时停止发布，不修改已有标签。

发布重试仅可继续同一次运行、同一源码提交创建的草稿。已上传的文件须与当前产物逐字节一致，工作流不会覆盖不匹配的附件或其他运行创建的 Release。若同次运行已完成发布，校验附件一致后直接返回成功。发布过程中断可能保留标签或草稿，可在同一次运行中重试 `publish`。

仅当版本高于当前 Latest 时才更新 Latest；首次发布可设为 Latest。补发旧版本或当前 Latest 使用无法比较的版本格式时，保留现有 Latest。Release 查询仅将明确的 HTTP 404 视为不存在，权限、限流和服务错误会停止发布。

重试沿用原始源码提交、工作流、版本号和构建编号。需要使用修改后的代码或工作流时，应发起新运行。重试不会改变原运行的 `sign_and_publish` 选项。

## 公证诊断

应用和 DMG 分别签名，仅向 Apple 提交最终 DMG 进行公证，最多等待 60 分钟，每分钟输出一次状态。运行摘要记录提交 ID；`notarization-<run_id>-<attempt>` 构建产物保存回执及已生成的拒绝日志。只有 DMG 公证返回 `Accepted`，且 DMG 公证票据、应用与 DMG 的签名和 Gatekeeper 验证通过，才会执行发布任务。

公证票据附加到分发用 DMG，不单独提交 App ZIP 或为应用附加票据。此流程遵循 [Apple 对嵌套分发容器的建议](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)；若以后增加独立 App ZIP 分发，需要另行处理其公证票据。

公证状态和诊断日志查询遇到超时、临时网络错误、HTTP 429 或服务端临时错误时，最多尝试三次；认证错误不重试。提交请求不自动重试，避免网络结果不明确时产生重复提交。

等待超时不会取消 Apple 端的处理。重试 `sign` 任务会重新签名并提交公证，不会继续等待旧提交。重试前应先查询已有提交的状态。

以下示例中的 `SUBMISSION_ID`、`KEY_PATH`、`APPLE_API_KEY_ID` 和 `APPLE_API_ISSUER_ID` 需在本地设置为实际值。`KEY_PATH` 为 `.p8` 文件路径：

```bash
xcrun notarytool info "$SUBMISSION_ID" \
  --key "$KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID"
```

公证完成后，可使用相同凭据获取诊断日志：

```bash
xcrun notarytool log "$SUBMISSION_ID" \
  --key "$KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID"
```

问题报告可包含提交 ID、状态和诊断信息，不应包含私钥、密码或完整环境变量。

## 工具链与验证

工作流使用 `macos-15`、Xcode 26.2、Python 3.12.10 和 Pillow 12.0.0。第三方 Actions 固定完整提交 SHA，Pillow 安装包固定 SHA-256。运行器镜像更新后若不再提供指定 Xcode，需审查并更新 `DEVELOPER_DIR`。

发布工具的本地检查命令：

```bash
python3 -m unittest discover -s tests/release -v
shellcheck scripts/ci/*.sh
actionlint .github/workflows/*.yml
npx --yes markdownlint-cli2@0.24.2
git diff --check
```

测试使用模拟的 Apple 工具，不需要真实凭据。实际发布仍需验证签名、公证结果，以及安装包在目标 macOS 版本上的安装和运行情况。发布工具的许可证位于 `scripts/ci/LICENSE`。
