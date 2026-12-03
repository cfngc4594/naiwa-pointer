# macOS 构建与发布

本文档面向项目维护者，说明 GitHub Actions 的签名配置、发布流程和失败重试方式。

工作流 `.github/workflows/release.yml` 构建 Universal 应用，支持运行 macOS 14 及以上版本的 Apple Silicon（arm64）和 Intel（x86_64）Mac。通过 Developer ID 签名、Apple 公证和完整性验证后，同一个 DMG 安装包发布至本仓库的 GitHub Releases。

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

签名任务使用 `macos-signing` 环境。若配置部署来源限制，需分别允许 `main` 分支和 `v*` 标签；是否启用审核人由环境设置决定。

发布任务使用 GitHub 自动提供的 `GITHUB_TOKEN`，并单独申请 `contents: write` 权限。构建和签名任务的仓库访问权限为只读。

## 发布流程

工作流支持版本标签自动发布，并保留手动入口。首次使用前，需将工作流合并至 `main`，并确认 **Check release tooling** 检查通过。

| 触发方式 | 行为 |
| --- | --- |
| 推送新建的 `vX.Y.Z` 标签 | 使用标签中的版本号自动构建、签名、公证和发布 |
| 从 `main` 手动运行，开启 `sign_and_publish` | 构建、签名、公证和发布 |
| 从 `main` 手动运行，关闭 `sign_and_publish` | 仅生成未签名构建产物 |
| 普通分支推送、合并 PR、修改或删除已有标签 | 不触发自动发布 |

### 标签发布

1. 确认待发布代码已合并至 `main`，且检查通过。
2. 将本地 `main` 更新至待发布提交，并确认该提交包含自动发布工作流。
3. 创建并推送版本标签，例如发布 `1.0.1`：

   ```bash
   git switch main
   git pull --ff-only
   git tag -a v1.0.1 -m "Release v1.0.1"
   git push origin v1.0.1
   ```

4. 在 **Actions → Release macOS DMG** 查看运行结果；成功后从本仓库 GitHub Releases 下载发布文件。

轻量标签和附注标签均受支持。发布版本仅从标签读取，例如 `v1.0.1` 对应 `1.0.1`，无需修改源码中的版本常量。目前只接受三段数字版本，不接受预发布后缀。标签必须指向 `main` 历史中的提交；未合并提交、无效版本、已存在同版本 Release 或标签指向改变时停止发布。更新或删除已有标签不会启动新的发布，失败恢复应使用原运行的重试入口。

### 手动发布

1. 进入 **Actions → Release macOS DMG → Run workflow**，选择 `main` 分支。
2. 在 `version` 中填写版本号，例如 `1.0.1`，不含 `v` 前缀。
3. 启用 `sign_and_publish` 以签名并发布；关闭此选项时仅生成未签名构建产物。
4. 在运行摘要中核对源码提交、版本号及未签名压缩包的 SHA-256。
5. 运行成功后，从本仓库 GitHub Releases 下载发布文件。

每次运行固定使用事件对应的完整源码提交，附注标签对象会解析为其指向的提交。标签发布使用标签中的版本号，手动运行使用 `version` 输入，不自动递增。手动入口保留重复标签检查：已有同版本标签时，应使用对应标签运行的重试入口，或更新版本号后发起新发布。

手动发布由 `GITHUB_TOKEN` 创建的标签不会再次触发自动发布，无需额外 PAT。

### 应用版本元数据

构建脚本通过 `scripts/generate_info_plist.py` 生成 `Info.plist`：`CFBundleShortVersionString` 使用已解析的发布版本，`CFBundleVersion` 使用 Actions 运行编号。归档阶段只校验元数据，不改写版本号。生成文件位于已忽略的 `build/` 目录，不提交至版本控制。

本地构建的默认应用版本为 `0.0.0`，构建编号为 `1`。`scripts/build_app.sh` 分别编译 arm64 和 x86_64，用 `lipo` 合并并验证两个架构，再组装并签名应用。以下命令可指定版本，检查两个架构并在 Finder 会话中创建本地 DMG。

```bash
RELEASE_VERSION=1.0.1 BUILD_NUMBER=1 ./scripts/build_app.sh
lipo -archs build/NaiwaPointer.app/Contents/MacOS/NaiwaPointer
./scripts/build_dmg.sh
```

本地 DMG 默认写入 `build/NaiwaPointer-1.0.1-universal.dmg`，文件名的版本来自应用的 `Info.plist`。

### 发布产物

| 发布文件 | 内容 |
| --- | --- |
| `NaiwaPointer-<version>-universal.dmg` | 已签名、公证并附加公证票据的 Universal 安装包 |
| `SHA256SUMS.txt` | 安装包的 SHA-256 校验值 |
| `release.json` | 源码提交、构建版本、架构（`universal`）、签名身份及公证记录 |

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

构建与签名任务使用独立的运行器。签名任务通过构建任务输出的产物 ID 下载未签名应用，在加载 Apple 凭据之前校验 SHA-256、应用结构和 arm64、x86_64 两个 Mach-O 切片。签名后会校验两个切片的签名。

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
shellcheck scripts/build_app.sh scripts/build_dmg.sh scripts/ci/*.sh
actionlint .github/workflows/*.yml
npx --yes markdownlint-cli2@0.24.2
git diff --check
```

测试使用模拟的 Apple 工具，不需要真实凭据。实际发布仍需验证签名、公证结果，以及安装包在目标 macOS 版本上的安装和运行情况。发布工具的许可证位于 `scripts/ci/LICENSE`。
