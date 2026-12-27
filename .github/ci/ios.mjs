// iOS 客户端（frontend/iOS）的统一入口：生成工程、构建、单元测试、界面测试、截图、格式化、清理与总检查。
// 构建与测试仅 macOS 可用（依赖 Xcode）；lint 与 format 不需要 Xcode，装了 swift-format 的其它系统也能跑。
// 其他系统上 doctor 只打印说明并成功退出，构建测试类命令明确报错。
//
//   node scripts/ios.mjs <命令> [选项] [-- <透传参数>]      也可以 pnpm run ios <命令>
//   node scripts/ios.mjs --help                            命令清单
//
// 不装 xcbeautify：xcodebuild 的完整日志写到 frontend/iOS/.artifacts/logs/<命令>.log，终端只打印摘要，
// 失败时再列出 error 行。选模拟器、版本号、参数、结果摘要都是不碰 Xcode 的纯函数，由 ios.test.mjs 覆盖。
import { spawnSync } from 'node:child_process'
import { closeSync, copyFileSync, existsSync, mkdirSync, openSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join, sep } from 'node:path'
import process from 'node:process'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { computeVersionFromRepo } from './version.mjs'

/** 部署目标是 iOS 26.0，低于它的模拟器装不上 App。 */
export const MIN_IOS = 26
/** 液态玻璃等 API 在 iOS 26 的 SDK 就有；Intel 机型最高只能用 Xcode 26.6。 */
const MIN_XCODE = 26
const SCHEME = 'OneBox'
const PROJECT = 'OneBox.xcodeproj'
// 有多个产品的包，SwiftPM 会自动生成一个 `<包名>-Package` 方案，包含全部目标与测试目标。
const KIT_SCHEME = 'OneBoxKit-Package'
// 两个分开的测试方案各自只挂一个测试目标：`xcodebuild test` 会把方案里所有测试目标都编一遍，
// 只跑宿主测试或只跑界面测试时，不必把另一个也编出来。
const HOSTED_SCHEME = 'OneBoxHosted'
const UI_SCHEME = 'OneBoxUI'
const UI_TEST_TARGET = 'OneBoxUITests'
const HOSTED_TEST_TARGET = 'OneBoxHostedTests'
// lint 与 format 的范围；以点开头的目录（.build 等）不是我们的源码，遍历时跳过。
const SWIFT_DIRS = ['OneBox', 'Packages', 'UITests', 'HostedTests']
// 启动后留给界面渲染的时间，再截图；太短会截到启动画面。
const RUN_SETTLE_MS = 2500

export const COMMANDS = ['doctor', 'generate', 'lint', 'format', 'build', 'test', 'hosted-test', 'ui-test', 'screenshots', 'run', 'clean', 'ci']

const USAGE = `用法：node scripts/ios.mjs <命令> [选项] [-- <透传参数>]      （也可以 pnpm run ios <命令>）

命令：
  doctor                检查 macOS、Xcode、模拟器 SDK、xcodegen、swift-format 与可用的 iPhone 模拟器
  generate              用 xcodegen 生成 frontend/iOS/OneBox.xcodeproj
  lint                  swift-format 严格检查（OneBox/、Packages/、UITests/、HostedTests/）
  format                swift-format 就地格式化
  build [--release]     构建 App（默认 Debug）；版本号取自 scripts/version.mjs
  test                  跑 OneBoxKit 的全部单元测试（在包里跑，不需要宿主 App，最快）
  hosted-test           跑宿主在 App 进程里的单元测试（只放必须有宿主才能做的事，如真实读写钥匙串）
  ui-test [--changed|--smoke|--fast|--full] [--workers N]
                        跑界面测试（XCUITest）；默认快层，--smoke 只跑 smoke.txt，--full 跑全量，--changed 按改动选类
  screenshots [--keep] [--changed|--smoke|--fast|--full]
                        跑界面测试，把附件里的截图导出到 frontend/iOS/.artifacts/screenshots/（默认先清空；--keep 保留已有的）
  run [--release]       构建、装进模拟器、启动并截一张图；-- 之后的参数原样作为启动参数
  clean                 删除生成的工程、构建产物与截图
  ci [--changed|--smoke|--fast|--full] [--workers N]
                        doctor → lint → generate → build → test → hosted-test → ui-test；默认快层，--full 跑全量

透传：build、test、hosted-test、ui-test、screenshots 把 -- 之后的参数交给 xcodebuild（如 -- -only-testing:OneBoxCoreTests）。
环境变量：ONEBOX_IOS_DEVICE 指定模拟器（UDID 或精确名称）；不设则自动挑 iOS ${MIN_IOS} 及以上的 iPhone。
--workers N（1–8）只用于 ui-test 与 ci：并行会让 Xcode 克隆模拟器，16 GB 的机器先试 2，最多 3。
--fast 的清单在 frontend/iOS/UITests/fast.txt；--changed 只改了某个工具时跑它的类，共享层改动回退到快层。
仅 macOS 支持构建与测试；其他系统上 doctor 只打印说明并成功退出，lint 与 format 只要 PATH 上有 swift-format 就能跑。`

// ───────────────────────── 纯函数（不碰 Xcode，由 ios.test.mjs 覆盖） ─────────────────────────

const RUNTIME_PATTERN = /^com\.apple\.CoreSimulator\.SimRuntime\.([A-Z]+)-(\d+(?:-\d+)*)$/iu

/** 运行时标识 `…SimRuntime.iOS-27-0` 拆成平台与版本号数组；不是运行时标识就返回 undefined。 */
export function parseRuntime(runtimeId) {
  const match = RUNTIME_PATTERN.exec(runtimeId)
  return match ? { platform: match[1], version: match[2].split('-').map(Number) } : undefined
}

function compareVersions(a, b) {
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const difference = (a[i] ?? 0) - (b[i] ?? 0)
    if (difference !== 0)
      return difference
  }
  return 0
}

const isIPhone = simulator => /^iPhone/u.test(simulator.name) || /SimDeviceType\.iPhone/u.test(simulator.typeId)

/** 已启动的优先，其次运行时新的，其次名字带 Pro 的，再其次名字短的（Pro 比 Pro Max 小），最后按名字与 UDID 定下唯一的顺序。 */
function compareSimulators(a, b) {
  return Number(b.state === 'Booted') - Number(a.state === 'Booted')
    || compareVersions(b.version, a.version)
    || Number(/\bPro\b/u.test(b.name)) - Number(/\bPro\b/u.test(a.name))
    || a.name.length - b.name.length
    || a.name.localeCompare(b.name)
    || a.udid.localeCompare(b.udid)
}

/**
 * 从 `xcrun simctl list devices available -j` 的解析结果里挑出跑 App 的模拟器，返回 { udid, name, state, os }。
 * 自动挑选只看 iOS 版本不低于 minMajor 的 iPhone；device（UDID 或精确名称，来自 ONEBOX_IOS_DEVICE）是用户的明确选择，
 * 可以是 iPad，但仍不能低于最低版本，因为 App 装不上。挑不出来时抛错，错误信息里写明怎么补。
 */
export function pickSimulator(listing, { device, minMajor = MIN_IOS } = {}) {
  const all = []
  for (const [runtimeId, devices] of Object.entries(listing?.devices ?? {})) {
    const runtime = parseRuntime(runtimeId)
    if (runtime?.platform !== 'iOS')
      continue
    for (const entry of devices) {
      if (entry.isAvailable === false)
        continue
      all.push({
        udid: entry.udid,
        name: entry.name,
        state: entry.state,
        typeId: entry.deviceTypeIdentifier ?? '',
        runtimeId,
        version: runtime.version,
        os: runtime.version.join('.'),
      })
    }
  }
  if (all.length === 0)
    throw new Error(`没有可用的 iOS 模拟器运行时。在 Xcode → Settings → Components 里下载 iOS ${minMajor} 或更新的模拟器运行时。`)

  const usable = all.filter(entry => entry.version[0] >= minMajor)
  const result = ({ udid, name, state, os }) => ({ udid, name, state, os })

  const wanted = device?.trim()
  if (wanted) {
    const named = all.filter(entry => entry.udid.toLowerCase() === wanted.toLowerCase() || entry.name === wanted)
    if (named.length === 0)
      throw new Error(`ONEBOX_IOS_DEVICE="${wanted}" 在可用的 iOS 模拟器里找不到（要 UDID 或完整的名称）。用 xcrun simctl list devices available 查看。`)
    const eligible = named.filter(entry => usable.includes(entry))
    if (eligible.length === 0)
      throw new Error(`ONEBOX_IOS_DEVICE="${wanted}" 是 iOS ${named[0].os} 的模拟器，低于最低版本 iOS ${minMajor}。`)
    return result(eligible.toSorted(compareSimulators)[0])
  }

  if (usable.length === 0) {
    const newest = all.toSorted((a, b) => compareVersions(b.version, a.version))[0]
    throw new Error(`模拟器运行时最高只有 iOS ${newest.os}，低于最低版本 iOS ${minMajor}。在 Xcode → Settings → Components 里下载 iOS ${minMajor} 或更新的模拟器运行时。`)
  }
  const phones = usable.filter(isIPhone)
  if (phones.length === 0) {
    const newest = usable.toSorted((a, b) => compareVersions(b.version, a.version))[0]
    throw new Error(`iOS ${newest.os} 的运行时里没有 iPhone 模拟器。先看有哪些机型：xcrun simctl list devicetypes；再新建：xcrun simctl create "OneBox iPhone" <机型 ID> ${newest.runtimeId}`)
  }
  return result(phones.toSorted(compareSimulators)[0])
}

/**
 * 解析去掉前导 V 后的仓库版本号：四段 V26.12.13.3 拆成营销三段与构建号，三段旧式只给营销段。
 */
function splitRepositoryVersion(version) {
  if (typeof version !== 'string')
    return undefined
  const plain = version.trim().replace(/^V/u, '')
  const four = /^(\d+)\.(\d{1,2})\.(\d{1,2})\.(\d+)$/u.exec(plain)
  if (four)
    return { marketing: `${four[1]}.${four[2]}.${four[3]}`, build: four[4] }
  if (/^\d+(?:\.\d+){0,2}$/u.test(plain))
    return { marketing: plain, build: undefined }
  return undefined
}

/**
 * 仓库版本号转成 Apple 的营销版本号（CFBundleShortVersionString 至多三段）。
 * 转不成（没有版本、dev、带后缀）就返回 undefined，调用方保留工程里的默认值。
 */
export function marketingVersion(version) {
  return splitRepositoryVersion(version)?.marketing
}

/** 四段仓库版本里的当日构建号，供 CURRENT_PROJECT_VERSION；旧式三段没有这一节。 */
export function projectBuildFromVersion(version) {
  return splitRepositoryVersion(version)?.build
}

/** CURRENT_PROJECT_VERSION 必须是整数；没给合法构建号就退回 1。 */
export function buildNumber(text) {
  const plain = typeof text === 'string' ? text.trim() : ''
  return /^\d+$/u.test(plain) ? plain : '1'
}

const RELEASE_COMMANDS = new Set(['build', 'run'])
const PASSTHROUGH_COMMANDS = new Set(['build', 'test', 'hosted-test', 'ui-test', 'screenshots', 'run'])
// 界面测试可以选快层、按改动选或全量；截图只跟着同一套选择，不另开命令。
const TIER_COMMANDS = new Set(['ui-test', 'screenshots', 'ci'])
// 并行会克隆模拟器，只给界面测试开；截图要保持顺序，单元测试与宿主测试也没有必要。
const WORKER_COMMANDS = new Set(['ui-test', 'ci'])

/**
 * 解析命令行：第一个不带横杠的是命令，第一个 `--` 之后的原样透传（run 当启动参数，其余交给 xcodebuild）。
 * 不认识的命令、选项、多余的参数、用在错命令上的选项都抛错。
 */
export function parseArgs(argv) {
  const separator = argv.indexOf('--')
  const own = separator === -1 ? argv : argv.slice(0, separator)
  const options = {
    command: undefined,
    release: false,
    keep: false,
    fast: false,
    changed: false,
    smoke: false,
    full: false,
    workers: undefined,
    help: false,
    passthrough: separator === -1 ? [] : argv.slice(separator + 1),
  }
  for (let index = 0; index < own.length; index++) {
    const arg = own[index]
    if (arg === '--help' || arg === '-h')
      options.help = true
    else if (arg === '--release')
      options.release = true
    else if (arg === '--keep')
      options.keep = true
    else if (arg === '--fast')
      options.fast = true
    else if (arg === '--changed')
      options.changed = true
    else if (arg === '--smoke')
      options.smoke = true
    else if (arg === '--full')
      options.full = true
    else if (arg === '--workers' || arg.startsWith('--workers=')) {
      const text = arg === '--workers' ? own[++index] : arg.slice('--workers='.length)
      if (text === undefined || !/^[1-8]$/u.test(text))
        throw new Error('--workers 只收 1–8 的整数')
      options.workers = Number(text)
    }
    else if (arg.startsWith('-'))
      throw new Error(`未知选项 "${arg}"`)
    else if (options.command !== undefined)
      throw new Error(`多余的参数 "${arg}"`)
    else if (!COMMANDS.includes(arg))
      throw new Error(`未知命令 "${arg}"`)
    else
      options.command = arg
  }
  if (options.help)
    return options
  if (options.command === undefined && (options.release || options.keep || options.fast || options.changed || options.smoke || options.full || options.workers !== undefined || options.passthrough.length > 0))
    throw new Error('缺少命令')
  if (options.command === undefined)
    return options
  if (options.release && !RELEASE_COMMANDS.has(options.command))
    throw new Error('--release 只用于 build 与 run')
  if (options.keep && options.command !== 'screenshots')
    throw new Error('--keep 只用于 screenshots')
  if ((options.fast || options.changed || options.smoke || options.full) && !TIER_COMMANDS.has(options.command))
    throw new Error('--fast、--changed、--smoke 与 --full 只用于 ui-test、screenshots 与 ci')
  if (options.workers !== undefined && !WORKER_COMMANDS.has(options.command))
    throw new Error('--workers 只用于 ui-test 与 ci')
  if ([options.fast, options.changed, options.smoke, options.full].filter(Boolean).length > 1)
    throw new Error('--fast、--changed、--smoke 与 --full 一次只能选一个')
  if (options.passthrough.length > 0 && !PASSTHROUGH_COMMANDS.has(options.command))
    throw new Error(`${options.command} 不接受 -- 之后的参数`)
  return options
}

/**
 * 这次跑哪一层界面测试。日常的 ui-test 与 ci 默认快层，把全量留给夜间与发版前；
 * 截图要的是完整的一套，默认仍然全量。
 */
export function testTier(command, options = {}) {
  if (options.changed)
    return 'changed'
  if (options.smoke)
    return 'smoke'
  if (options.fast)
    return 'fast'
  if (options.full)
    return 'full'
  return command === 'screenshots' ? 'full' : 'fast'
}

/**
 * 拼 xcodebuild 的参数。顺序固定：选项、-only-testing、透传参数、动作、构建设置（KEY=VALUE）。
 * 默认串行；界面测试传 workers 时才开并行，让 Xcode 克隆模拟器分摊 500 多条用例。
 */
export function xcodebuildArgs({ action, project, scheme, configuration, udid, derivedData, resultBundle, only = [], extra = [], settings = [], workers = 1 }) {
  const args = []
  if (project)
    args.push('-project', project)
  args.push('-scheme', scheme)
  if (configuration)
    args.push('-configuration', configuration)
  args.push('-destination', `platform=iOS Simulator,id=${udid}`, '-derivedDataPath', derivedData)
  if (resultBundle)
    args.push('-resultBundlePath', resultBundle)
  if (action === 'test') {
    if (workers > 1)
      args.push('-parallel-testing-enabled', 'YES', '-parallel-testing-worker-count', String(workers))
    else
      args.push('-parallel-testing-enabled', 'NO')
  }
  args.push(...only.map(target => `-only-testing:${target}`), ...extra, action, ...settings)
  return args
}

// 编译错误、XCTest 与 Swift Testing 的失败、xcodebuild 的总结行。
const ERROR_LINE = /(?:^|\s)error:|^✘ |^\*\* (?:BUILD|TEST) FAILED \*\*|^Testing failed:/u

/**
 * 从完整日志里挑出值得在终端上打印的失败行。xcodebuild 会在末尾把错误再汇总一遍，所以去重；
 * 编译器还会把源码画出来、在下面标一行 `- error: …`（trim 之后以 | 开头），那是同一条错误，跳过。
 */
export function errorLines(log, limit = 30) {
  const seen = new Set()
  const lines = []
  for (const raw of log.split(/\r?\n/u)) {
    const line = raw.trim()
    if (line.startsWith('|') || !ERROR_LINE.test(line) || seen.has(line))
      continue
    seen.add(line)
    lines.push(line)
    if (lines.length >= limit)
      break
  }
  return lines
}

/** `xcrun xcresulttool get test-results summary` 的 JSON 转成计数与失败清单；缺字段按 0 算。 */
export function testSummary(summary) {
  const count = value => Number.isInteger(value) ? value : 0
  return {
    result: String(summary.result ?? ''),
    passed: count(summary.passedTests),
    failed: count(summary.failedTests),
    skipped: count(summary.skippedTests),
    total: count(summary.totalTestCount),
    failures: (summary.testFailures ?? []).map(failure => ({
      name: [failure.targetName, failure.testName].filter(Boolean).join('/'),
      text: String(failure.failureText ?? '').split('\n')[0],
    })),
  }
}

export function formatTestSummary(summary) {
  return `通过 ${summary.passed}，失败 ${summary.failed}，跳过 ${summary.skipped}（共 ${summary.total}）`
}

// Xcode 导出附件时，在测试里起的名字后面追加 `_<序号>_<UUID>`。
const ATTACHMENT_SUFFIX = /_\d+_[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}(?=\.[^.]+$)/iu

/** 附件名来自测试代码：路径分隔符与开头的点会让文件跑出目录或变成隐藏文件，所以替换掉。 */
function safeFileStem(name) {
  return name.replace(/[\\/:]+/gu, '_').replace(/^\.+/u, '_') || 'screenshot'
}

/**
 * 从 `xcresulttool export attachments` 写出的 manifest.json 里算出哪些文件要复制成什么名字：
 * 只要 PNG，名字还原成测试里起的那个；同名的依次加 -2、-3，不互相覆盖。
 */
export function screenshotPlan(manifest) {
  const used = new Map()
  const plan = []
  for (const test of manifest) {
    for (const item of test.attachments ?? []) {
      const suggested = item.suggestedHumanReadableName ?? item.exportedFileName
      if (!/\.png$/iu.test(suggested))
        continue
      const stem = safeFileStem(suggested.replace(ATTACHMENT_SUFFIX, '').replace(/\.png$/iu, ''))
      const times = (used.get(stem) ?? 0) + 1
      used.set(stem, times)
      plan.push({ from: item.exportedFileName, to: times === 1 ? `${stem}.png` : `${stem}-${times}.png` })
    }
  }
  return plan
}

/** 不在 macOS 上时怎么办：doctor 成功退出（让共用的脚本能无条件调用它），lint/format 只要本机有 swift-format 也能跑，其余命令明确失败；macOS 上返回 undefined，照常执行。 */
export function platformGate(command, platform) {
  if (platform === 'darwin')
    return undefined
  if (command === 'doctor')
    return { exitCode: 0, message: `iOS 工具链仅 macOS 支持（需要 Xcode），当前系统是 ${platform}，已跳过。` }
  if (command === 'lint' || command === 'format')
    return undefined
  return { exitCode: 1, message: `ios ${command}：iOS 工具链仅 macOS 支持（需要 Xcode），当前系统是 ${platform}。` }
}

/** swift-format 的调用方式：macOS 走 Xcode 自带的 xcrun，其它系统用 PATH 上用户自己装的版本。 */
export function swiftFormatCommand(platform) {
  return platform === 'darwin'
    ? { command: 'xcrun', prefix: ['swift-format'] }
    : { command: 'swift-format', prefix: [] }
}

/** iOS 目录下的各个位置。 */
export function iosPaths(root) {
  const ios = join(root, 'frontend', 'iOS')
  const artifacts = join(ios, '.artifacts')
  return {
    ios,
    spec: join(ios, 'project.yml'),
    project: join(ios, PROJECT),
    kit: join(ios, 'Packages', 'OneBoxKit'),
    // 包的测试与 App 各用一份 DerivedData：它们是两个不同的工作区，共用会互相覆盖产物。
    derivedData: join(ios, '.build', 'DerivedData'),
    kitDerivedData: join(ios, '.build', 'DerivedData-Kit'),
    artifacts,
    logs: join(artifacts, 'logs'),
    results: join(artifacts, 'results'),
    screenshots: join(artifacts, 'screenshots'),
    attachments: join(artifacts, 'attachments'),
  }
}

/** clean 会删的位置：全是生成的、被 .gitignore 忽略的东西，绝不含源码目录，也不含 frontend/iOS 本身。 */
export function cleanTargets(root) {
  const paths = iosPaths(root)
  return [
    join(paths.ios, '.build'),
    paths.artifacts,
    paths.project,
    join(paths.kit, '.build'),
    join(paths.kit, '.swiftpm'),
  ]
}

// 工具目录与界面测试类的对应：改了哪个工具就只跑它的界面测试，共享层改动回退到快层。
const TOOL_TESTS = {
  agent: ['AgentTests', 'AgentConversationTests'],
  backup: ['BackupTests'],
  binance: [
    'BinanceTests', 'BinanceTradeTests', 'BinanceKlineTests', 'BinanceStatsTests', 'BinancePairTests',
  ],
  clash: ['ClashTests'],
  files: ['FilesTests'],
  fund: ['FundTests', 'FundManageTests', 'FundReturnsTests'],
  monitor: ['MonitorTests'],
  meshremote: ['MeshRemoteToolTests'],
  places: ['PlacesTests'],
  rewards: ['RewardsTests', 'RewardsEditTests', 'RewardsLogsTests'],
  system: ['SystemTests', 'SystemMembersTests', 'SystemLogsTests'],
  v2ex: ['V2exTests'],
  weizhang: ['WeizhangTests', 'WeizhangRecordsTests', 'WeizhangReportActionsTests', 'WeizhangDetailTests', 'WeizhangFormTests', 'WeizhangVideoTests', 'WeizhangMarksTests'],
}
/** 快层清单的一行：目标 / 类 / 方法；类与方法都只收标识符，不收空白与注释。 */
const TEST_IDENTIFIER = /^OneBoxUITests\/[A-Za-z][A-Za-z0-9_]*\/test[A-Za-z0-9_]+$/u

/**
 * 读快层清单：空行与 `#` 开头的行跳过，其余原样去掉首尾空白。
 * 格式不对时抛错，免得 xcodebuild 把写错的标识符当成"没匹配到"而一条都不跑。
 */
export function parseTestList(text, label = '快层') {
  const identifiers = text.split(/\r?\n/u).map(line => line.trim()).filter(line => line && !line.startsWith('#'))
  if (identifiers.length === 0)
    throw new Error(`${label}清单是空的`)
  for (const identifier of identifiers) {
    if (!TEST_IDENTIFIER.test(identifier))
      throw new Error(`${label}清单里有一行不是 OneBoxUITests/<类>/<test 方法>：${identifier}`)
  }
  return identifiers
}

/**
 * 按改动文件选界面测试类。改动落在某个工具目录或它的夹具里就只跑那个工具的类；
 * 认证、外壳、设计 Token、工程与脚本影响面太大，回退到快层。
 * 返回 fast 时调用方用快层清单；tests 是类级标识符，跑整个类。
 */
export function selectChangedTests(changedPaths) {
  let fast = false
  const tests = new Set()
  for (const raw of changedPaths) {
    const path = String(raw).replaceAll('\\', '/')
    if (!path.startsWith('frontend/iOS/') && !path.startsWith('scripts/ios'))
      continue
    const swiftTest = /\/UITests\/OneBoxUITests\/([A-Za-z][A-Za-z0-9_]*Tests)\.swift$/u.exec(path)
    if (swiftTest) {
      tests.add(`OneBoxUITests/${swiftTest[1]}`)
      continue
    }
    const tool = /\/Packages\/OneBoxKit\/Sources\/Tool([A-Z][A-Za-z0-9]*)\//u.exec(path)
    if (tool) {
      const classes = TOOL_TESTS[tool[1].toLowerCase()]
      if (classes) {
        for (const name of classes)
          tests.add(`OneBoxUITests/${name}`)
      }
      else {
        fast = true
      }
      continue
    }
    // 认证、外壳与设计 Token 全平台都在用，说不清会影响哪些页面，干脆跑更广的快层。
    if (/\/Packages\/OneBoxKit\/Sources\/(OneBoxCore|OneBoxShell|OneBoxDesign)\//u.test(path)) {
      fast = true
      continue
    }
    const fixture = /\/Fixtures\/([a-z0-9-]+)\//u.exec(path)
    if (fixture) {
      const classes = TOOL_TESTS[fixture[1]]
      if (classes) {
        for (const name of classes)
          tests.add(`OneBoxUITests/${name}`)
      }
      else {
        fast = true
      }
      continue
    }
    fast = true
  }
  return { fast: fast || tests.size === 0, tests: [...tests].sort() }
}

/** `xcodebuild -version` 的第一行 `Xcode 27.2` 取出主、次版本号。 */
export function parseXcodeVersion(text) {
  const match = /^Xcode (\d+)(?:\.(\d+))?/mu.exec(text)
  return match ? { major: Number(match[1]), minor: Number(match[2] ?? 0) } : undefined
}

export function formatDuration(ms) {
  if (ms < 60_000)
    return `${(ms / 1000).toFixed(1)}s`
  return `${Math.floor(ms / 60_000)}m${String(Math.floor(ms / 1000) % 60).padStart(2, '0')}s`
}

// ───────────────────────── 命令（调用 Xcode 与模拟器，由 pnpm run ci:ios 在 macOS 上验证） ─────────────────────────

const root = fileURLToPath(new URL('..', import.meta.url))
const paths = iosPaths(root)

/** 命令失败：细节已经打印过，外层只需要以非零状态退出。 */
class Failure extends Error {}

function fail(message) {
  throw new Failure(message)
}

/** 运行命令并取回输出；命令不存在或失败时 ok 为 false。 */
function capture(command, args, options = {}) {
  const result = spawnSync(command, args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, ...options })
  return { ok: !result.error && result.status === 0, status: result.status, stdout: result.stdout ?? '', stderr: result.stderr ?? '' }
}

/** 把命令的全部输出写进日志文件（长命令只在终端留摘要），返回退出码与日志路径。 */
function runLogged(name, command, args, { cwd } = {}) {
  mkdirSync(paths.logs, { recursive: true })
  const file = join(paths.logs, `${name}.log`)
  const fd = openSync(file, 'w')
  let result
  try {
    result = spawnSync(command, args, { cwd, stdio: ['ignore', fd, fd] })
  }
  finally {
    closeSync(fd)
  }
  if (result.error)
    fail(`无法运行 ${command}：${result.error.message}。先运行 node scripts/ios.mjs doctor 检查工具链。`)
  return { status: result.status ?? 1, file }
}

/** 打印失败原因（优先 error 行，没有就打日志末尾）与日志位置，然后以失败结束这一步。 */
function explainFailure(name, run) {
  const log = readFileSync(run.file, 'utf8')
  const errors = errorLines(log)
  console.error(`\n✗ ${name} 失败（退出码 ${run.status}）`)
  const shown = errors.length > 0 ? errors : log.split(/\r?\n/u).filter(Boolean).slice(-25)
  for (const line of shown)
    console.error(`  ${line}`)
  console.error(`完整日志：${run.file}`)
  fail(`${name} 失败`)
}

function requireProject() {
  if (!existsSync(paths.spec))
    fail('frontend/iOS/project.yml 不存在，iOS 工程还没有建出来。')
}

function requirePackage() {
  if (!existsSync(join(paths.kit, 'Package.swift')))
    fail('frontend/iOS/Packages/OneBoxKit/Package.swift 不存在，iOS 工程还没有建出来。')
}

function selectSimulator() {
  const listing = capture('xcrun', ['simctl', 'list', 'devices', 'available', '-j'])
  if (!listing.ok)
    fail('读不到模拟器列表（xcrun simctl list 失败）。先运行 node scripts/ios.mjs doctor 检查工具链。')
  let parsed
  try {
    parsed = JSON.parse(listing.stdout)
  }
  catch {
    fail('模拟器列表不是合法的 JSON。')
  }
  try {
    return pickSimulator(parsed, { device: process.env.ONEBOX_IOS_DEVICE })
  }
  catch (error) {
    fail(error.message)
  }
}

/** 启动模拟器并等它就绪；已经启动时它什么也不做，所以每次都调用，不用信列表里可能过时的状态。 */
function ensureBooted(simulator) {
  const booted = capture('xcrun', ['simctl', 'bootstatus', simulator.udid, '-b'])
  if (!booted.ok)
    fail(`启动模拟器 ${simulator.name} 失败：${(booted.stderr || booted.stdout).trim()}`)
}

/**
 * 版本号经 xcodebuild 的构建设置注入，覆盖 Base.xcconfig 里的默认值。
 * 前提是 project.yml 的 Info.plist 写成 $(MARKETING_VERSION) 与 $(CURRENT_PROJECT_VERSION)，
 * 否则 XcodeGen 默认写进去的字面量 1.0 与 1 会盖掉注入的值。
 */
function versionSettings() {
  let text = process.env.ONEBOX_VERSION
  if (!text) {
    try {
      text = computeVersionFromRepo(root)
    }
    catch {
      // 浅克隆数不出当日构建序号：不设营销版本号，沿用默认值。
      text = undefined
    }
  }
  const marketing = marketingVersion(text)
  const build = projectBuildFromVersion(text)
  return [
    ...(marketing ? [`MARKETING_VERSION=${marketing}`] : []),
    `CURRENT_PROJECT_VERSION=${buildNumber(build)}`,
  ]
}

/**
 * 同步到公开 iOS 仓库后写入 Base.xcconfig，让没有 git 历史的公开 CI 也能编出与私有仓库一致的版本。
 */
export function stampBaseXcconfig(filePath, displayVersion) {
  const marketing = marketingVersion(displayVersion)
  const build = projectBuildFromVersion(displayVersion)
  if (!marketing || !build)
    throw new Error(`ios: cannot stamp "${filePath}": need a four-part version like V26.12.13.3`)
  let text = readFileSync(filePath, 'utf8')
  text = text.replace(/^MARKETING_VERSION = .*$/mu, `MARKETING_VERSION = ${marketing}`)
  text = text.replace(/^CURRENT_PROJECT_VERSION = .*$/mu, `CURRENT_PROJECT_VERSION = ${build}`)
  writeFileSync(filePath, text, 'utf8')
}

function doctor() {
  console.log('==> doctor')
  const checks = []
  const check = (name, ok, detail, fix) => checks.push({ name, ok, detail, fix })

  const macos = capture('sw_vers', ['-productVersion'])
  check('macOS', true, macos.ok ? macos.stdout.trim() : '版本未知')

  const xcode = capture('xcodebuild', ['-version'])
  const xcodeVersion = xcode.ok ? parseXcodeVersion(xcode.stdout) : undefined
  check(
    'Xcode',
    xcodeVersion !== undefined && xcodeVersion.major >= MIN_XCODE,
    xcodeVersion ? `${xcodeVersion.major}.${xcodeVersion.minor}（要求 ≥ ${MIN_XCODE}）` : '没装，或命令行工具没有指向 Xcode',
    `从 App Store 安装 Xcode ${MIN_XCODE} 或更新版本，再运行 sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`,
  )

  const sdk = capture('xcrun', ['--sdk', 'iphonesimulator', '--show-sdk-version'])
  const sdkVersion = sdk.ok ? sdk.stdout.trim() : ''
  check(
    'iOS 模拟器 SDK',
    Number.parseInt(sdkVersion, 10) >= MIN_IOS,
    sdkVersion ? `${sdkVersion}（要求 ≥ ${MIN_IOS}）` : '读不到',
    'Xcode → Settings → Components 里安装 iOS 模拟器平台',
  )

  const xcodegen = capture('xcodegen', ['--version'])
  check('xcodegen', xcodegen.ok, xcodegen.ok ? xcodegen.stdout.trim().replace(/^Version:\s*/u, '') : '没装', 'brew install xcodegen')

  const format = capture('xcrun', ['swift-format', '--version'])
  check('swift-format', format.ok, format.ok ? format.stdout.trim() : '没找到', '它随 Xcode 提供：确认 xcode-select 指向完整的 Xcode')

  let simulatorOk = false
  let simulatorDetail = '读不到模拟器列表'
  const override = process.env.ONEBOX_IOS_DEVICE?.trim()
  const listing = capture('xcrun', ['simctl', 'list', 'devices', 'available', '-j'])
  if (listing.ok) {
    try {
      const simulator = pickSimulator(JSON.parse(listing.stdout), { device: override })
      simulatorOk = true
      simulatorDetail = `${simulator.name}（iOS ${simulator.os}，${simulator.udid}，${simulator.state === 'Booted' ? '已启动' : '未启动'}）`
    }
    catch (error) {
      simulatorDetail = error.message
    }
  }
  check(
    'iPhone 模拟器',
    simulatorOk,
    simulatorDetail,
    override
      ? `取消环境变量 ONEBOX_IOS_DEVICE，或把它改成一台 iOS ${MIN_IOS} 及以上的模拟器的 UDID 或完整名称`
      : `Xcode → Settings → Components 下载 iOS ${MIN_IOS} 或更新的运行时，并新建一台 iPhone`,
  )

  for (const { name, ok, detail, fix } of checks) {
    console.log(`  ${ok ? '✓' : '✗'} ${name}：${detail}`)
    if (!ok && fix)
      console.log(`      修复：${fix}`)
  }
  const failed = checks.filter(item => !item.ok).length
  if (failed > 0)
    fail(`doctor：${failed} 项没通过`)
}

// 同一次运行里只生成一次：ci 先显式 generate，之后的 build 等就不必重复。
let generated = false

function generate() {
  requireProject()
  console.log('==> generate：xcodegen generate')
  const run = runLogged('generate', 'xcodegen', ['generate'], { cwd: paths.ios })
  if (run.status !== 0)
    explainFailure('generate', run)
  generated = true
}

/** build、界面测试、run 之前都重新生成：XcodeGen 的 sources 在生成时展开，新增的文件与 project.yml 的改动都要重新生成才进工程。 */
function ensureProject() {
  if (!generated)
    generate()
}

/** 遍历源码目录里的 .swift 文件，给 swift-format 一个明确的文件清单，不让它自己去碰构建产物。 */
function swiftFiles() {
  const files = []
  // 上游 MeshRemote 原样镜像进 OneBox，不交给 swift-format 改写，免得每次同步上游都冒出格式差异。
  const vendored = new Set([
    join(paths.ios, 'Packages', 'OneBoxKit', 'Sources', 'MeshRemote'),
    join(paths.ios, 'Packages', 'OneBoxKit', 'Tests', 'MeshRemoteTests'),
  ])
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.name.startsWith('.'))
        continue
      const full = join(dir, entry.name)
      if (entry.isDirectory()) {
        if (!vendored.has(full))
          walk(full)
      }
      else if (entry.name.endsWith('.swift'))
        files.push(full)
    }
  }
  for (const name of SWIFT_DIRS) {
    const dir = join(paths.ios, name)
    if (existsSync(dir))
      walk(dir)
  }
  return files.sort()
}

function swiftFormat(subcommand, extraArgs, name) {
  requireProject()
  const files = swiftFiles()
  if (files.length === 0) {
    console.log(`==> ${name}：没有 Swift 文件`)
    return
  }
  console.log(`==> ${name}：${files.length} 个 Swift 文件`)
  const configuration = join(paths.ios, '.swift-format')
  const { command, prefix } = swiftFormatCommand(process.platform)
  if (command !== 'xcrun' && !capture(command, ['--version']).ok)
    fail(`找不到 ${command}：把它装到用户本地并加进 PATH（装法见 docs/ios.md）再跑 ios ${name}。`)
  const run = runLogged(name, command, [...prefix, subcommand, ...extraArgs, '--parallel', '--configuration', configuration, ...files])
  if (run.status !== 0)
    explainFailure(name, run)
}

const lint = () => swiftFormat('lint', ['--strict'], 'lint')
const format = () => swiftFormat('format', ['--in-place'], 'format')

function appPath(configuration) {
  return join(paths.derivedData, 'Build', 'Products', `${configuration}-iphonesimulator`, `${SCHEME}.app`)
}

function build(release, extra) {
  ensureProject()
  const configuration = release ? 'Release' : 'Debug'
  const simulator = selectSimulator()
  console.log(`==> build（${configuration}）：${simulator.name}（iOS ${simulator.os}）`)
  const args = xcodebuildArgs({
    action: 'build',
    project: PROJECT,
    scheme: SCHEME,
    configuration,
    udid: simulator.udid,
    derivedData: paths.derivedData,
    extra,
    settings: versionSettings(),
  })
  const run = runLogged(release ? 'build-release' : 'build', 'xcodebuild', args, { cwd: paths.ios })
  if (run.status !== 0)
    explainFailure('build', run)
  const app = appPath(configuration)
  if (!existsSync(app))
    fail(`构建成功但没找到产物：${app}`)
  console.log(`    ${app}`)
  return { simulator, app }
}

/** 读一份界面测试清单（fast.txt / smoke.txt）；清单随仓库提交，缺了或写错就失败。 */
function testList(fileName, label) {
  const file = join(paths.ios, 'UITests', fileName)
  if (!existsSync(file))
    fail(`找不到${label}清单：${file}。它随仓库提交，不能缺。`)
  try {
    return parseTestList(readFileSync(file, 'utf8'), label)
  }
  catch (error) {
    fail(error.message)
  }
}

/** 快层清单：挑每个工具的关键流程；全量留给夜间与发版前。 */
const fastTests = () => testList('fast.txt', '快层')
/** 冒烟清单：每个应用只留默认页与一条核心流程，日常改完先跑它。 */
const smokeTests = () => testList('smoke.txt', '冒烟')

/** 工作区里相对 HEAD 的改动，加上未跟踪的新文件（排除 .gitignore 里的东西）。 */
function gitChangedPaths() {
  const tracked = capture('git', ['diff', '--name-only', 'HEAD'], { cwd: root })
  const untracked = capture('git', ['ls-files', '--others', '--exclude-standard'], { cwd: root })
  if (!tracked.ok || !untracked.ok)
    fail('读不到改动文件：--changed 需要在 Git 工作区里运行。')
  return [...tracked.stdout.split(/\r?\n/u), ...untracked.stdout.split(/\r?\n/u)].filter(Boolean)
}

/**
 * 这次界面测试跑哪些：全量、快层，或按改动选。共享层改动影响面太大，回退到快层；
 * 只改了某个工具就只跑它的类，类级标识符会跑整个类。
 */
function uiSelection(base, tier) {
  if (tier === 'full' || tier === 'filtered')
    return { name: base, tests: [], label: tier === 'filtered' ? '透传的测试过滤' : '全量' }
  if (tier === 'smoke')
    return { name: `${base}-smoke`, tests: smokeTests(), label: '冒烟层' }
  if (tier === 'fast')
    return { name: `${base}-fast`, tests: fastTests(), label: '快层' }
  const selected = selectChangedTests(gitChangedPaths())
  if (selected.fast || selected.tests.length === 0)
    return { name: `${base}-changed`, tests: fastTests(), label: '改动（回退到快层）' }
  return { name: `${base}-changed`, tests: selected.tests, label: '改动' }
}

/** `--` 之后自带 -only-testing 时沿用旧办法：只跑指定的那些，不再叠加快层清单。 */
export function hasOnlyTestingFilter(extra) {
  return extra.some(arg => arg === '-only-testing' || arg.startsWith('-only-testing:'))
}

/** 跑一轮 xcodebuild test，读结果包里的摘要并打印；是否算失败交给 finishTests。 */
function runTests({ name, simulator, project, scheme, cwd, derivedData, only, extra, settings, workers }) {
  const resultBundle = join(paths.results, `${name}.xcresult`)
  mkdirSync(paths.results, { recursive: true })
  // xcodebuild 不会覆盖已有的结果包，要先删。
  rmSync(resultBundle, { recursive: true, force: true })
  console.log(`==> ${name}：${simulator.name}（iOS ${simulator.os}）`)
  const run = runLogged(name, 'xcodebuild', xcodebuildArgs({ action: 'test', project, scheme, udid: simulator.udid, derivedData, resultBundle, only, extra, settings, workers }), { cwd })
  let summary
  if (existsSync(resultBundle)) {
    const output = capture('xcrun', ['xcresulttool', 'get', 'test-results', 'summary', '--path', resultBundle])
    if (output.ok) {
      try {
        summary = testSummary(JSON.parse(output.stdout))
      }
      catch {
        summary = undefined
      }
    }
  }
  // 构建失败时 xcodebuild 也会留下一个空的结果包，"通过 0，失败 0"只会误导，所以失败且一个都没跑时不打印。
  if (summary && (run.status === 0 || summary.total > 0))
    console.log(`    ${formatTestSummary(summary)}`)
  else if (!summary)
    console.log('    没读到结果摘要，以 xcodebuild 的退出码为准')
  return { name, run, summary, resultBundle }
}

/** 任何失败都让命令非零退出；退出码为 0 却一个测试都没跑，说明目标或过滤条件配错了，也算失败。 */
function finishTests({ name, run, summary }) {
  if (run.status !== 0) {
    for (const failure of summary?.failures ?? [])
      console.error(`  ✘ ${failure.name}：${failure.text}`)
    explainFailure(name, run)
  }
  if (summary && summary.total === 0)
    fail(`${name}：一个测试都没跑，检查测试目标与 -only-testing 过滤。`)
}

function unitTest(extra) {
  requirePackage()
  const simulator = selectSimulator()
  ensureBooted(simulator)
  finishTests(runTests({ name: 'test', simulator, scheme: KIT_SCHEME, cwd: paths.kit, derivedData: paths.kitDerivedData, only: [], extra, settings: [] }))
}

/** 跑 App 工程里的某个测试目标（宿主测试与界面测试各有一个只挂自己的方案，要先生成工程）。 */
function runProjectTests(name, scheme, target, extra, workers) {
  ensureProject()
  const simulator = selectSimulator()
  ensureBooted(simulator)
  return runTests({ name, simulator, project: PROJECT, scheme, cwd: paths.ios, derivedData: paths.derivedData, only: [target], extra, settings: versionSettings(), workers })
}

const runUITests = (name, extra, workers) => runProjectTests(name, UI_SCHEME, UI_TEST_TARGET, extra, workers)

function uiTest(options, tier = testTier('ui-test', options)) {
  const filtered = hasOnlyTestingFilter(options.passthrough) && !options.fast && !options.changed && !options.smoke && !options.full
  const selection = uiSelection('ui-test', filtered ? 'filtered' : tier)
  if (selection.tests.length > 0)
    console.log(`==> 选择：${selection.label}，${selection.tests.length} 条`)
  const extra = [...selection.tests.map(identifier => `-only-testing:${identifier}`), ...options.passthrough]
  finishTests(runUITests(selection.name, extra, options.workers))
}

const hostedTest = extra => finishTests(runProjectTests('hosted-test', HOSTED_SCHEME, HOSTED_TEST_TARGET, extra))

/** 把结果包里的 PNG 附件复制成以测试里起的名字命名的文件，返回写出的路径。 */
function exportScreenshots(resultBundle, keep) {
  if (!existsSync(resultBundle))
    return []
  rmSync(paths.attachments, { recursive: true, force: true })
  const exported = capture('xcrun', ['xcresulttool', 'export', 'attachments', '--path', resultBundle, '--output-path', paths.attachments])
  if (!exported.ok)
    fail(`导出截图失败：${(exported.stderr || exported.stdout).trim()}`)
  let manifest
  try {
    manifest = JSON.parse(readFileSync(join(paths.attachments, 'manifest.json'), 'utf8'))
  }
  catch {
    fail('导出的附件里没有可读的 manifest.json。')
  }
  if (!keep)
    rmSync(paths.screenshots, { recursive: true, force: true })
  mkdirSync(paths.screenshots, { recursive: true })
  const files = []
  for (const { from, to } of screenshotPlan(manifest)) {
    const destination = join(paths.screenshots, to)
    copyFileSync(join(paths.attachments, from), destination)
    files.push(destination)
  }
  rmSync(paths.attachments, { recursive: true, force: true })
  return files
}

function screenshots(keep, options) {
  const tier = testTier('screenshots', options)
  const selection = uiSelection('screenshots', tier)
  if (selection.tests.length > 0)
    console.log(`==> 选择：${selection.label}，${selection.tests.length} 条`)
  const extra = [...selection.tests.map(identifier => `-only-testing:${identifier}`), ...options.passthrough]
  // 截图要按固定顺序导出，不给它开并行。
  const outcome = runUITests(selection.name, extra)
  // 测试失败时也导出：通过的那些截图与失败现场都有用。
  const files = exportScreenshots(outcome.resultBundle, keep)
  for (const file of files)
    console.log(`    ${file}`)
  finishTests(outcome)
  if (files.length === 0)
    fail('界面测试没有产生任何截图（截图附件要设 lifetime = .keepAlways）。')
  console.log(`    共 ${files.length} 张`)
}

function runApp(release, launchArguments) {
  const { simulator, app } = build(release, [])
  ensureBooted(simulator)
  const identifier = capture('plutil', ['-extract', 'CFBundleIdentifier', 'raw', '-o', '-', join(app, 'Info.plist')])
  if (!identifier.ok)
    fail(`读不到 Bundle ID：${join(app, 'Info.plist')}`)
  const bundleId = identifier.stdout.trim()

  const simctl = (...args) => {
    const output = capture('xcrun', ['simctl', ...args])
    if (!output.ok)
      fail(`simctl ${args[0]} 失败：${(output.stderr || output.stdout).trim()}`)
    return output.stdout.trim()
  }
  console.log(`==> run：${bundleId} → ${simulator.name}`)
  simctl('install', simulator.udid, app)
  console.log(`    ${simctl('launch', '--terminate-running-process', simulator.udid, bundleId, ...launchArguments)}`)
  // 同步等待，让界面画出来再截图。
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, RUN_SETTLE_MS)
  mkdirSync(paths.artifacts, { recursive: true })
  const stamp = new Date().toISOString().replace(/\.\d+Z$/u, '').replaceAll(/[-:]/gu, '').replace('T', '-')
  const file = join(paths.artifacts, `run-${stamp}.png`)
  simctl('io', simulator.udid, 'screenshot', file)
  console.log(`    截图：${file}`)
}

function clean() {
  console.log('==> clean')
  for (const target of cleanTargets(root)) {
    // 双保险：cleanTargets 的测试已经钉住它，这里再确认一次再删。
    if (!target.startsWith(paths.ios + sep))
      fail(`拒绝删除 frontend/iOS 之外的路径：${target}`)
    if (existsSync(target)) {
      rmSync(target, { recursive: true, force: true })
      console.log(`    已删除 ${target}`)
    }
  }
}

function ci(options) {
  const tier = testTier('ci', options)
  const steps = [
    ['doctor', doctor],
    ['lint', lint],
    ['generate', generate],
    ['build', () => build(false, [])],
    ['test', () => unitTest([])],
    ['hosted-test', () => hostedTest([])],
    [`ui-test(${tier})`, () => uiTest(options, tier)],
  ]
  const started = Date.now()
  const results = []
  let failure
  for (const [name, step] of steps) {
    const begin = Date.now()
    try {
      step()
      results.push({ name, ok: true, ms: Date.now() - begin })
    }
    catch (error) {
      results.push({ name, ok: false, ms: Date.now() - begin })
      failure = error
      break
    }
  }
  console.log('\n==> ci 汇总')
  for (const { name, ok, ms } of results)
    console.log(`  ${ok ? '✓' : '✗'} ${name.padEnd(9)} ${formatDuration(ms)}`)
  console.log(`  合计 ${formatDuration(Date.now() - started)}`)
  if (failure)
    throw failure
}

const HANDLERS = {
  'doctor': doctor,
  generate,
  lint,
  format,
  'build': options => build(options.release, options.passthrough),
  'test': options => unitTest(options.passthrough),
  'hosted-test': options => hostedTest(options.passthrough),
  'ui-test': options => uiTest(options),
  'screenshots': options => screenshots(options.keep, options),
  'run': options => runApp(options.release, options.passthrough),
  clean,
  ci: options => ci(options),
}

function main(argv) {
  let options
  try {
    options = parseArgs(argv)
  }
  catch (error) {
    console.error(`ios: ${error.message}\n\n${USAGE}`)
    process.exit(2)
  }
  if (options.help) {
    console.log(USAGE)
    process.exit(0)
  }
  if (options.command === undefined) {
    console.error(USAGE)
    process.exit(2)
  }
  const gate = platformGate(options.command, process.platform)
  if (gate) {
    (gate.exitCode === 0 ? console.log : console.error)(gate.message)
    process.exit(gate.exitCode)
  }
  try {
    HANDLERS[options.command](options)
  }
  catch (error) {
    // Failure 的细节已经打印；别的是脚本自己的缺陷，要看到调用栈。
    if (error instanceof Failure)
      console.error(`ios: ${error.message}`)
    else
      console.error(error)
    process.exit(1)
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  main(process.argv.slice(2))
