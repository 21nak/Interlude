const fs=require('node:fs')
const rate=48000
const frames=Math.round(1.36*rate)
const wave=Buffer.alloc(44+frames*2)
wave.write('RIFF')
wave.writeUInt32LE(wave.length-8,4)
wave.write('WAVEfmt ',8)
wave.writeUInt32LE(16,16)
wave.writeUInt16LE(1,20)
wave.writeUInt16LE(1,22)
wave.writeUInt32LE(rate,24)
wave.writeUInt32LE(rate*2,28)
wave.writeUInt16LE(2,32)
wave.writeUInt16LE(16,34)
wave.write('data',36)
wave.writeUInt32LE(frames*2,40)
function note(time,pitch,decay) {
  if (time<0) return 0
  const phase=2*Math.PI*pitch*time
  const attack=1-Math.exp(-time/.006)
  const bell=Math.sin(phase)+.18*Math.sin(phase*2.003)*Math.exp(-time/.15)+.06*Math.sin(phase*3.01)*Math.exp(-time/.075)
  return attack*bell*Math.exp(-time/decay)
}
for (let frame=0;frame<frames;frame++) {
  const time=frame/rate
  const sound=.55*note(time,587.33,.18)+.42*note(time-.19,880,.225)
  const fade=Math.min(1,(frames-frame-1)/(rate*.12))
  wave.writeInt16LE(Math.round(sound*fade*32767),44+frame*2)
}
fs.writeFileSync(process.argv[2],wave)
