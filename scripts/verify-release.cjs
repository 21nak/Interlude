const fs=require('node:fs')
const assert=require('node:assert/strict')
const crypto=require('node:crypto')
const version=process.argv[2]
const release=JSON.parse(fs.readFileSync(0,'utf8'))
assert.equal(release.tag_name,`v${version}`)
assert.equal(release.draft,false)
assert.equal(release.prerelease,false)
assert.equal(release.body.trim(),fs.readFileSync('dist/RELEASE.md','utf8').trim())
const expected=[`Interlude-${version}-Universal.dmg`,`Interlude-${version}-Windows-x64.exe`,'SHA256SUMS','latest.json']
assert.deepEqual(release.assets.map(asset=>asset.name).sort(),expected)
for (const asset of release.assets) {
  const bytes=fs.readFileSync(`dist/${asset.name}`)
  assert.equal(asset.state,'uploaded')
  assert.equal(asset.size,bytes.length)
  assert.equal(asset.digest,'sha256:'+crypto.createHash('sha256').update(bytes).digest('hex'))
  console.log('Verified:',asset.name,asset.digest)
}
