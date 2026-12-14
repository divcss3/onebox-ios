// 按北京时间 main 的 first-parent 当日提交序号生成版本号 V{年两位}.{月}.{日}.{构建号}；供构建与 CI 使用。
import { spawnSync } from 'node:child_process'
import process from 'node:process'
import { resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const BEIJING_OFFSET_MS = 8 * 60 * 60 * 1000

/** Unix 秒换算为北京时间的公历年、月（1–12）与日（1–31）。 */
export function beijingYMD(unixSeconds) {
  const t = unixSeconds * 1000 + BEIJING_OFFSET_MS
  const d = new Date(t)
  return { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate() }
}

/** Unix 秒换算为北京时间的公历年与月（1–12）。 */
export function beijingYearMonth(unixSeconds) {
  const { year, month } = beijingYMD(unixSeconds)
  return { year, month }
}

/**
 * 根据 first-parent 各提交的 Unix 时间戳与 HEAD 的时间戳算出显示用版本号。
 * 构建号 = 与 HEAD 同年同月同日（北京时间）的提交个数，含 HEAD。
 */
export function formatVersion(timestamps, headTimestamp) {
  const head = beijingYMD(headTimestamp)
  const count = timestamps.filter((ts) => {
    const ymd = beijingYMD(ts)
    return ymd.year === head.year && ymd.month === head.month && ymd.day === head.day
  }).length
  const yy = head.year % 100
  return `V${yy}.${head.month}.${head.day}.${count}`
}

export const VERSION_PATTERN = /^V\d{2}\.\d{1,2}\.\d{1,2}\.\d+$/

function capture(command, args, cwd) {
  const result = spawnSync(command, args, { cwd, encoding: 'utf8' })
  return result.status === 0 ? result.stdout.trim() : undefined
}

/**
 * 在当前 Git 仓库根目录计算版本号；浅克隆抛错，没有 git 或不在仓库里返回 undefined。
 */
export function computeVersionFromRepo(cwd) {
  const shallow = capture('git', ['rev-parse', '--is-shallow-repository'], cwd)
  if (shallow === undefined)
    return undefined
  if (shallow === 'true')
    throw new Error('version: shallow git clone cannot count builds today; fetch full history (fetch-depth: 0)')

  const log = capture('git', ['log', '--first-parent', '--format=%ct', 'HEAD'], cwd)
  if (!log)
    return undefined

  const timestamps = log.split(/\r?\n/u).filter(Boolean).map(line => Number(line))
  if (timestamps.length === 0 || Number.isNaN(timestamps[0]))
    return undefined

  return formatVersion(timestamps, timestamps[0])
}

function scriptEntryPath() {
  const entry = process.argv[1]
  if (!entry)
    return ''
  return fileURLToPath(pathToFileURL(resolve(entry)))
}

const isMain = scriptEntryPath() === fileURLToPath(import.meta.url)

if (isMain) {
  try {
    const version = computeVersionFromRepo(process.cwd())
    if (version === undefined) {
      console.error('version: not a git repository or could not read history')
      process.exit(1)
    }
    process.stdout.write(`${version}\n`)
  }
  catch (err) {
    console.error(err instanceof Error ? err.message : String(err))
    process.exit(1)
  }
}
