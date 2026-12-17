const fs=require('node:fs')
const version=process.argv[2]
const log=fs.readFileSync('CHANGELOG.md','utf8')
const [unreleased,...releases]=log.split(/^## /m).slice(1)
if (unreleased?.trim()!=='未发布') throw Error('请将「未发布」下的变更整理到本次版本说明')
const first=releases[0] || ''
const heading=first.split('\n')[0]
const match=heading.match(/^\[(\d+\.\d+\.\d+)\] - (\d{4}-\d{2}-\d{2})$/)
if (!match || match[1]!==version || !Number.isFinite(Date.parse(match[2])) || new Date(match[2]).toISOString().slice(0,10)!==match[2]) {
  throw Error('CHANGELOG.md 顶部版本必须是 [当前版本] - YYYY-MM-DD')
}
if (releases.filter(section=>section.startsWith(`[${version}]`)).length!==1) throw Error('版本号重复')
const notes=first.slice(heading.length).trim()
for (const section of ['本版变化','安装与升级','已知限制']) {
  const content=notes.split(/^### /m).find(part=>part.startsWith(section+'\n'))
  if (!content?.slice(section.length).trim()) throw Error(`更新日志缺少「${section}」说明`)
}
console.log(notes)
