const fs=require('node:fs')
const path=require('node:path')
const crypto=require('node:crypto')
const assert=require('node:assert/strict')
const [version,folder]=process.argv.slice(2)
assert.match(version,/^\d+\.\d+\.\d+$/)
const names=[`Interlude-${version}-Universal.dmg`,`Interlude-${version}-Windows-x64.exe`,'SHA256SUMS']
const assets=names.map(name=>{
  const bytes=fs.readFileSync(path.join(folder,name))
  assert.ok(bytes.length>0,`空文件 ${name}`)
  return {name,size:bytes.length,sha256:crypto.createHash('sha256').update(bytes).digest('hex'),state:'uploaded'}
})
const checksums=assets.slice(0,2).map(asset=>`${asset.sha256}  ${asset.name}\n`).join('')
assert.equal(fs.readFileSync(path.join(folder,'SHA256SUMS'),'utf8'),checksums)
console.log(JSON.stringify({tag_name:`v${version}`,draft:false,prerelease:false,assets},null,2))
