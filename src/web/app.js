'use strict'
const windowsHost = window.chrome?.webview
const bridge = window.webkit?.messageHandlers?.interlude ?? windowsHost
const send = (command, data = {}) => bridge?.postMessage({command, ...data})
const byId = id => document.getElementById(id)
const app = byId('app')
const modal = byId('modal')
if (bridge) document.documentElement.classList.add('native')
if (windowsHost) document.documentElement.classList.add('windows')
const paths = {
  scenery:'M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2ZM3 16l5-5 4 4 4-6 5 7M10 8a1 1 0 1 1-2 0 1 1 0 0 1 2 0Z',
  bell:'M4 17h16l-2-4V9a6 6 0 1 0-12 0v4ZM10 20q2 2 4 0',plus:'M12 5v14M5 12h14',
  shrug:'M15.5 6.5a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0ZM3 20v-2q0-3 4-3l3-2m4 0 3 2q4 0 4 3v2M2 10l2-2 2 2m12 0 2-2 2 2',
  spread:'M6.5 13V6a1.4 1.4 0 0 1 2.8 0v5-7a1.4 1.4 0 0 1 2.8 0v7-6a1.4 1.4 0 0 1 2.8 0v7-4a1.4 1.4 0 0 1 2.8 0v7a6 6 0 0 1-11 3l-4-5q-1.2-2 1-2.4Z',
  play:'M7 4L20 12 7 20Z', pause:'M8 5v14M16 5v14', close:'M6 6l12 12M6 18 18 6',
  sound:'M3 9h4l5-4v14l-5-4H3ZM16 8q4 4 0 8M19 5q7 7 0 14', mute:'M3 9h4l5-4v14l-5-4H3ZM16 10l5 5m0-5-5 5',
  right:'M9 5l7 7-7 7',foot:'M4 7h6l4 6 7 2v4H4ZM4 16h16M12 11l-2 2',lift:'M5 13l7-7 7 7M12 6v13M3 15q9 12 18 0',
  clock:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM12 6v6l4 2',eye:'M2 12Q12-4 22 12 12 28 2 12ZM15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0',
  settings:'M3 7h4m5 0h9M3 17h9m5 0h4M12 7a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0M17 17a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0',
  skip:'M4 5l7 7-7 7M12 5l7 7-7 7',power:'M12 3v9M6 6a9 9 0 1 0 12 0',
  swap:'M4 8h16l-4-4M20 16H4l4 4',
  compact:'M4 4h16a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1ZM11 12h7v5h-7Z',
  expand:'M4 9V4h5m6 0h5v5m0 6v5h-5m-6 0H4v-5',
  help:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM9 9a3 3 0 1 1 4 3q-1 .5-1 2m0 3v.1'
}
const icon = name => `<svg class="icon" aria-hidden="true" viewBox="0 0 24 24" fill="${name==='play'?'currentColor':'none'}" stroke="currentColor" stroke-width="${name==='pause'?3:1.8}" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[name]}"/></svg>`
const button = (action, name, title) => `<button class="round" data-act="${action}" title="${title}" aria-label="${title}">${icon(name)}</button>`
function stretchLesson(name,intro,hold,countKey) {
  return {
    name,intro,hold,countKey,cycle:hold+4,
    get count(){return prefs[countKey]},
    get desc(){return `${this.count} 次`},
    get duration(){return this.count*this.cycle}
  }
}
const lessons = {
  eye:{name:'远眺放松',desc:'20 秒',intro:'看向 6 米外，跟着声音轻吸慢呼',duration:20},
  foot:{name:'工位勾脚',get desc(){return prefs.breakMinutes===1?'50 拍':'100 拍'},intro:'脚跟贴地，光条落线时勾起脚尖',get duration(){return prefs.breakMinutes===1?33:57}},
  lift:{name:'盆底轻提',desc:'10 次',intro:'轻提 3 秒，放松 2 秒，保持自然呼吸',duration:55},
  shrug:stretchLesson('轻耸双肩','坐直，手臂自然下垂，目视前方',4,'shrugCount'),
  spread:stretchLesson('手指开合','手肘轻靠桌面，手腕放松，手指朝上',5,'spreadCount')
}
const pad = value => String(value).padStart(2,'0')
const clock = seconds => `${pad(Math.floor(seconds/60))}:${pad(Math.floor(seconds%60))}`
const day = () => new Date().toDateString()
const prefs = {minutes:25,breakMinutes:5,shrugCount:3,spreadCount:3,sound:true,order:Object.keys(lessons),cursor:0,records:[]}
prefs.reminders=[{text:'喝口水吧',minutes:40,enabled:true,due:Date.now()+40*60000}]
prefs.reminderSound=true
prefs.reminderVolume=50
prefs.detectMeetings=true
prefs.detectCamera=true
prefs.detectVideo=true
prefs.detectScreenRecording=true
prefs.hideInScreenCapture=true
prefs.flowProtect=true
prefs.exitGuard=true
prefs.smartIdleReset=true
prefs.globalHotkeys=true
prefs.soundPack='bowl'
prefs.idleMinutes=5
const soundPacks=['bowl','bell','wood','classic']
const soundPackLabels={bowl:'颂钵',bell:'清钟',wood:'木鱼',classic:'经典'}
const idleOptions=[1,3,5,10,15,0]
let meetingAvailable=true
const maxReminders=6
const validInterval=minutes=>Number.isInteger(minutes) && minutes>=1 && minutes<=720
prefs.log=true
const repetitions=[2,3,4,5,6]
const reminderVolumes=[10,25,50,75,100]
const choices={notice:[5,10,15,30],speed:[60,75,100],shrugCount:repetitions,spreadCount:repetitions}
prefs.speed=100
prefs.guided=true
prefs.compact=false
const landscapeCounts={morning:13,afternoon:13,evening:12,night:12}
const landscapeGroups=Object.fromEntries(Object.entries(landscapeCounts).map(([period,count])=>[
  period,Array.from({length:count},(_,index)=>`scenery/${period}-${String(index+1).padStart(2,'0')}.webp`)
]))
prefs.landscapeHistory={}
const durationFor=kind=>kind==='foot'?lessons.foot.duration*100/prefs.speed:lessons[kind].duration
prefs.notice=15
prefs.snooze=5
prefs.hours={enabled:false,start:'09:00',end:'18:00',weekdays:true}
let storageIssue=false
const prefsKey='interlude-v1'
const timerKey='interlude-clock-v1'
let savedClock=null
try { savedClock=JSON.parse(localStorage.getItem(timerKey)) } catch { storageIssue=true }
const resumeOffset=Number.isSafeInteger(savedClock?.pausedAt) && savedClock.pausedAt>0 ? Date.now()-savedClock.pausedAt : 0
let pauseReason=''
let meetingName=''
let pausedAt=0
let hadActivityPause=false
let ignoredActivity=''
let awayOrigin=null
let undoIdleData=null
let lastIdleReset=null
let flowDeferred=false
const timerNow=()=>pausedAt || Date.now()
function restorePrefs() {
  let stored
  try { stored=JSON.parse(localStorage.getItem(prefsKey)) } catch { storageIssue=true }
  if (!stored || typeof stored!=='object') return
  const order=Array.isArray(stored.order)?[...new Set(stored.order.filter(validKind))]:[]
  if (order.length) prefs.order=order
  if (Number.isSafeInteger(stored.cursor) && stored.cursor>=0) prefs.cursor=stored.cursor%prefs.order.length
  if (Number.isInteger(stored.minutes) && stored.minutes>=1 && stored.minutes<=120) prefs.minutes=stored.minutes
  if (Number.isInteger(stored.breakMinutes) && stored.breakMinutes>=1 && stored.breakMinutes<=60) prefs.breakMinutes=stored.breakMinutes
  if (Number.isInteger(stored.snooze) && stored.snooze>=1 && stored.snooze<=60) prefs.snooze=stored.snooze
  if (typeof stored.sound==='boolean') prefs.sound=stored.sound
  if (typeof stored.reminderSound==='boolean') prefs.reminderSound=stored.reminderSound
  if (reminderVolumes.includes(stored.reminderVolume)) prefs.reminderVolume=stored.reminderVolume
  if (typeof stored.detectMeetings==='boolean') prefs.detectMeetings=stored.detectMeetings
  if (typeof stored.detectCamera==='boolean') prefs.detectCamera=stored.detectCamera
  if (typeof stored.detectVideo==='boolean') prefs.detectVideo=stored.detectVideo
  if (typeof stored.detectScreenRecording==='boolean') prefs.detectScreenRecording=stored.detectScreenRecording
  if (typeof stored.hideInScreenCapture==='boolean') prefs.hideInScreenCapture=stored.hideInScreenCapture
  if (typeof stored.flowProtect==='boolean') prefs.flowProtect=stored.flowProtect
  if (typeof stored.exitGuard==='boolean') prefs.exitGuard=stored.exitGuard
  if (typeof stored.smartIdleReset==='boolean') prefs.smartIdleReset=stored.smartIdleReset
  if (typeof stored.globalHotkeys==='boolean') prefs.globalHotkeys=stored.globalHotkeys
  if (soundPacks.includes(stored.soundPack)) prefs.soundPack=stored.soundPack
  if (idleOptions.includes(stored.idleMinutes)) prefs.idleMinutes=stored.idleMinutes
  if (typeof stored.log==='boolean') prefs.log=stored.log
  if (typeof stored.guided==='boolean') prefs.guided=stored.guided
  if (typeof stored.compact==='boolean') prefs.compact=stored.compact
  for (const [period,count] of Object.entries(landscapeCounts)) {
    const history=stored.landscapeHistory?.[period]
    if (Array.isArray(history) && history.length<=count && new Set(history).size===history.length &&
        history.every(number=>Number.isInteger(number) && number>=1 && number<=count)) prefs.landscapeHistory[period]=history
  }
  if (Array.isArray(stored.reminders)) {
    prefs.reminders=stored.reminders.filter(item=>typeof item?.text==='string' && item.text.trim() && item.text.length<=24 && validInterval(item.minutes)).slice(0,maxReminders).map(item=>{
      const latest=Date.now()+item.minutes*60000
      const restored=Number.isSafeInteger(item.due)?item.due+resumeOffset:0
      const due=restored>Date.now() && restored<=latest?restored:latest
      return {text:item.text.trim(),minutes:item.minutes,enabled:item.enabled===true,due}
    })
  }
  for (const [key,options] of Object.entries(choices)) if (options.includes(stored[key])) prefs[key]=stored[key]
  const hours=stored.hours
  if (hours && [hours.start,hours.end].every(value=>typeof value==='string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(value)) && hours.start!==hours.end) {
    prefs.hours={enabled:hours.enabled===true,weekdays:hours.weekdays===true,start:hours.start,end:hours.end}
  }
  if (Array.isArray(stored.records)) prefs.records=stored.records.filter(item=>validKind(item?.kind) && Number.isSafeInteger(item.end) && item.end>0 && item.end<=Date.now())
}
function validKind(kind) { return typeof kind==='string' && Object.hasOwn(lessons,kind) }
function week(records) {
  const first=new Date()
  first.setDate(first.getDate()-6)
  first.setHours(0,0,0,0)
  return records.filter(item=>item.end>=first.getTime())
}
restorePrefs()
prefs.records=week(prefs.records)
function save() {
  try { localStorage.setItem(prefsKey,JSON.stringify(prefs)); storageIssue=false } catch { storageIssue=true }
}
const today = () => prefs.records.filter(record => new Date(record.end).toDateString()===day())
const next = () => prefs.order[prefs.cursor % prefs.order.length]
const interval = () => prefs.minutes*60000
let deadline = Date.now()+interval()
let held = null
let focusSpan = null
let restartAfterNotice = false
let pending=false
let meetingUntil=0
let quiet=false
let reminderCooldown=0
function focusedTime(left=held ?? deadline-timerNow()) {
  return Math.max(0,(focusSpan ?? interval())-left)
}
function scheduleFocus(duration=interval(),elapsed=0,restart=false) {
  deadline=timerNow()+duration
  if (held!==null) held=duration
  focusSpan=elapsed+duration
  restartAfterNotice=restart
  pending=false
}
function restoreTimer(state) {
  if (!state || state.minutes!==prefs.minutes) return
  if (Number.isFinite(state.held) && state.held>=0 && state.held<=7200000) held=state.held
  if (held!==null && Number.isFinite(state.meetingUntil) && state.meetingUntil>0 && state.meetingUntil<=Date.now()+7200000) meetingUntil=state.meetingUntil
  quiet=held!==null && (state.quiet===true || meetingUntil>0)
  const restored=Number.isFinite(state.deadline)?state.deadline+resumeOffset:0
  if (held===null && !(restored>Date.now() && restored<=Date.now()+7200000)) return
  if (held===null) deadline=restored
  if (Number.isSafeInteger(state.focusSpan) && state.focusSpan>0) focusSpan=state.focusSpan
  restartAfterNotice=state.restartAfterNotice===true
}
restoreTimer(savedClock)
function working(date=new Date(),hours=prefs.hours) {
  if (!hours.enabled) return true
  const time=`${pad(date.getHours())}:${pad(date.getMinutes())}`
  const night=hours.start>hours.end
  const weekday=(date.getDay()+(night && time<hours.end?6:0))%7
  if (hours.weekdays && (weekday===0 || weekday===6)) return false
  return night?time>=hours.start || time<hours.end:time>=hours.start && time<hours.end
}
let outside=!working()
let presenting=false
function projecting(active) {
  if (presenting===active) return
  presenting=active
  if (!active) skipMissedReminders()
  if (active && session) finish('skip')
  if (!active && held===null && !pausedAt) scheduleFocus()
  home();notify()
}
let session = null
let warning = false
let displayedDay = day()
const remaining = () => Math.ceil(Math.max(0,held ?? deadline-timerNow())/1000)
function notify() {
  try {localStorage.setItem(timerKey,JSON.stringify({minutes:prefs.minutes,held,deadline,meetingUntil,quiet,pausedAt,focusSpan,restartAfterNotice}))} catch {storageIssue=true}
  send('schedule',{
    deadline:held===null && !outside && !pausedAt && !presenting ? deadline : 0,
    meetingUntil,outside,manualHold:held!==null,reminderAt:nextReminderTime(),
    notice:prefs.notice,snooze:prefs.snooze,breakMinutes:prefs.breakMinutes,lesson:lessons[next()].name,nextFocus:restartAfterNotice?prefs.minutes:0,
    detectScreenRecording:prefs.detectScreenRecording,detectMeetings:prefs.detectMeetings,detectCamera:prefs.detectCamera,detectVideo:prefs.detectVideo,
    hideInScreenCapture:prefs.hideInScreenCapture,flowProtect:prefs.flowProtect,globalHotkeys:prefs.globalHotkeys,
    soundPack:prefs.soundPack,idleMinutes:prefs.idleMinutes
  })
}
function nextReminderTime() {
  if (quiet || outside || presenting || pausedAt || session) return 0
  const times=prefs.reminders.filter(item=>item.enabled).map(item=>item.due)
  return times.length?Math.max(reminderCooldown,Math.min(...times)):0
}
function skipMissedReminders() {
  const now=timerNow()
  const missed=prefs.reminders.filter(item=>item.enabled && item.due<=now)
  if (!missed.length) return
  for (const item of missed) item.due=now+item.minutes*60000
  save()
}
const REMINDER_DROP_PATH='M14 2.6 C14.6 4.2 21.8 11.6 21.8 17.0 A7.8 7.8 0 0 1 6.2 17.0 C6.2 11.6 13.4 4.2 14 2.6 Z'
const periodLabels={morning:'清晨风景',afternoon:'午后风景',evening:'傍晚风景',night:'夜间风景'}
function resolveReminderIcon(text,explicit) {
  if (['water','stand','eye','bell'].includes(explicit)) return explicit
  const s=String(text || '').toLowerCase()
  if (/水|饮|茶|咖啡|water|drink|cup/.test(s)) return 'water'
  if (/站|起|走|伸|腰|背|活动|stand|stretch|walk/.test(s)) return 'stand'
  if (/眼|眺|眨|目|视|eye|blink/.test(s)) return 'eye'
  return 'bell'
}
function reminderGlyphMarkup(id,kind,size=22) {
  if (kind==='water') {
    return `<svg width="${size}" height="${size}" viewBox="0 0 28 28" fill="none" data-gkind="water"><defs><clipPath id="${id}Clip"><path d="${REMINDER_DROP_PATH}"/></clipPath></defs><g clip-path="url(#${id}Clip)"><path class="g-back" d="M4 13 L24 13 V27.5 H4 Z" fill="currentColor" opacity=".14"/><path class="g-fill" d="M4 13 L24 13 V27.5 H4 Z" fill="currentColor" opacity=".90"/><path class="g-rim" d="M4 13 L24 13" stroke="currentColor" stroke-width="1.15" stroke-linecap="round" opacity=".95"/></g><path d="${REMINDER_DROP_PATH}" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round" opacity=".94"/></svg>`
  }
  if (kind==='stand') {
    return `<svg width="${size}" height="${size}" viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" data-gkind="stand"><circle class="g-head" cx="14" cy="6.62" r="2.25" fill="currentColor" stroke="none"/><path class="g-torso" d="M11.35 10.30 L16.65 10.30 Q15.88 13.77 15.48 16.50 L12.52 16.50 Q12.12 13.77 11.35 10.30 Z" fill="currentColor" stroke="currentColor" stroke-width="1.25"/><path class="g-legL" d="M12.52 16.50 L11.98 20.65 L11.65 24.80" stroke-width="2.05"/><path class="g-legR" d="M15.48 16.50 L16.02 20.65 L16.35 24.80" stroke-width="2.05"/><path class="g-armL" d="M11.35 10.30 L10.16 13.96 L9.77 17.69" stroke-width="1.9"/><path class="g-armR" d="M16.65 10.30 L17.84 13.96 L18.23 17.69" stroke-width="1.9"/></svg>`
  }
  if (kind==='eye') {
    return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" data-gkind="eye"><path class="g-top" d="M2.6 12 Q12 5 21.4 12" stroke-width="1.65"/><path class="g-bot" d="M2.6 12 Q12 19 21.4 12" stroke-width="1.55" opacity=".82"/><circle class="g-pupil" cx="12" cy="12" r="2.7" fill="currentColor" stroke="none"/></svg>`
  }
  return `<svg width="${size}" height="${size}" viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" data-gkind="bell"><g class="g-bell"><path d="M6.2 19.6 H21.8 L19.8 15.6 V11.4 A5.8 5.8 0 0 0 8.2 11.4 V15.6 Z"/><path d="M11.7 22.3 Q14 24.4 16.3 22.3"/></g></svg>`
}
const clamp01=v=>Math.max(0,Math.min(1,v))
const lerpNum=(a,b,t)=>a+(b-a)*t
const smoothStep=(e0,e1,x)=>{const t=clamp01((x-e0)/(e1-e0));return t*t*(3-2*t)}
const easeInOut3=t=>t<.5?4*t*t*t:1-Math.pow(-2*t+2,3)/2
function poseReminderGlyph(container,kind,elapsedMs,mode='toast') {
  const svg=container?.querySelector('svg')
  if (!svg) return
  const staticNow=reducedMotion.matches || mode==='rest'
  if (kind==='water') {
    const yEmpty=23.6,yCalm=13.0
    let y=yCalm,env=0,phase=0
    if (!staticNow) {
      if (mode==='hover' && elapsedMs<220) {
        const d=easeInOut3(clamp01(elapsedMs/220))
        y=lerpNum(yCalm,yEmpty,d);env=Math.sin(d*Math.PI)*.55;phase=(elapsedMs/1000)*Math.PI*3.8
      } else {
        const start=mode==='hover'?220:380
        const t=Math.max(0,elapsedMs-start)
        const dur=mode==='hover'?1180:1260
        const rise=1-Math.pow(1-clamp01(t/dur),2.35)
        y=lerpNum(yEmpty,yCalm,rise)
        const damp=t<=dur-80?1:Math.exp(-3.4*((t-(dur-80))/1000))
        env=smoothStep(0,190,t)*damp*(1-smoothStep(dur+800,dur+1060,t))
        phase=(t/1000)*Math.PI*3.85
      }
    }
    const tilt=Math.sin(phase)*2.65*env,crest=Math.cos(phase*1.32+.55)*1.65*env
    const yL=y+tilt,yM=y-crest*.48,yR=y-tilt
    const wave=`M4 ${yL.toFixed(2)} C8.4 ${(yL-crest*1.15).toFixed(2)} 11.2 ${(yM+crest*.65).toFixed(2)} 14 ${yM.toFixed(2)} C16.8 ${(yM-crest*.65).toFixed(2)} 19.6 ${(yR+crest*1.15).toFixed(2)} 24 ${yR.toFixed(2)}`
    svg.querySelector('.g-fill')?.setAttribute('d',`${wave} L24 27.5 L4 27.5 Z`)
    svg.querySelector('.g-rim')?.setAttribute('d',wave)
    const bTilt=-Math.sin(phase+.85)*2.15*env,bCrest=Math.sin(phase*1.25)*1.2*env,by=y-.75*env
    const byL=by+bTilt,byM=by+bCrest*.4,byR=by-bTilt
    const back=svg.querySelector('.g-back')
    back?.setAttribute('d',`M4 ${byL.toFixed(2)} C9 ${(byL+bCrest).toFixed(2)} 11.5 ${(byM-bCrest*.5).toFixed(2)} 14 ${byM.toFixed(2)} C16.5 ${(byM+bCrest*.5).toFixed(2)} 19 ${(byR-bCrest).toFixed(2)} 24 ${byR.toFixed(2)} L24 27.5 L4 27.5 Z`)
    back?.setAttribute('opacity',(.14+.24*env).toFixed(3))
    return
  }
  if (kind==='stand') {
    let standP=1,raiseP=1,raiseFore=1,lowerP=1,lowerFore=1,breath=0
    if (!staticNow) {
      if (mode==='hover' && elapsedMs<240) {
        standP=1-easeInOut3(clamp01(elapsedMs/240));raiseP=raiseFore=lowerP=lowerFore=0
      } else {
        const t=Math.max(0,elapsedMs-(mode==='hover'?240:380))
        standP=easeInOut3(clamp01(t/700))
        raiseP=easeInOut3(clamp01((t-520)/760))
        raiseFore=easeInOut3(clamp01((t-600)/780))
        lowerP=easeInOut3(clamp01((t-1460)/680))
        lowerFore=easeInOut3(clamp01((t-1530)/700))
        breath=Math.sin(clamp01((t-1200)/380)*Math.PI)
      }
    }
    const cx=14,footY=24.8,lift=raiseP*(1-lowerP)
    const footDx=lerpNum(2.85,2.35,standP),hipY=lerpNum(19.75,16.5,standP)-lift*.35-breath*.16
    const hipDx=lerpNum(1.58,1.48,standP),kneeDx=lerpNum(3.85,2.02,standP),kneeY=lerpNum(21.35,20.65,standP)
    const torsoH=lerpNum(5.15,6.2,standP)+lift*.48+breath*.18,shY=hipY-torsoH,shDx=lerpNum(2.55,2.65,standP)
    const waistDx=lerpNum(1.92,1.88,standP),midY=shY+torsoH*.56,headY=shY-lerpNum(3.4,3.68,standP)
    let t1=lerpNum(lerpNum(46,22,standP),145,raiseP),t2=lerpNum(lerpNum(24,8,standP),192,raiseFore)
    t1=lerpNum(t1,18,lowerP)*Math.PI/180;t2=lerpNum(t2,6,lowerFore)*Math.PI/180
    const rShX=cx+shDx,rElbX=rShX+3.85*Math.sin(t1),rElbY=shY+3.85*Math.cos(t1)
    const rWriX=rElbX+3.75*Math.sin(t2),rWriY=rElbY+3.75*Math.cos(t2)
    const mir=x=>2*cx-x
    svg.querySelector('.g-head')?.setAttribute('cy',headY.toFixed(2))
    svg.querySelector('.g-torso')?.setAttribute('d',`M${mir(rShX).toFixed(2)} ${shY.toFixed(2)} L${rShX.toFixed(2)} ${shY.toFixed(2)} Q${(cx+waistDx).toFixed(2)} ${midY.toFixed(2)} ${(cx+hipDx).toFixed(2)} ${hipY.toFixed(2)} L${(cx-hipDx).toFixed(2)} ${hipY.toFixed(2)} Q${(cx-waistDx).toFixed(2)} ${midY.toFixed(2)} ${mir(rShX).toFixed(2)} ${shY.toFixed(2)} Z`)
    svg.querySelector('.g-legL')?.setAttribute('d',`M${(cx-hipDx).toFixed(2)} ${hipY.toFixed(2)} L${(cx-kneeDx).toFixed(2)} ${kneeY.toFixed(2)} L${(cx-footDx).toFixed(2)} ${footY.toFixed(2)}`)
    svg.querySelector('.g-legR')?.setAttribute('d',`M${(cx+hipDx).toFixed(2)} ${hipY.toFixed(2)} L${(cx+kneeDx).toFixed(2)} ${kneeY.toFixed(2)} L${(cx+footDx).toFixed(2)} ${footY.toFixed(2)}`)
    svg.querySelector('.g-armL')?.setAttribute('d',`M${mir(rShX).toFixed(2)} ${shY.toFixed(2)} L${mir(rElbX).toFixed(2)} ${rElbY.toFixed(2)} L${mir(rWriX).toFixed(2)} ${rWriY.toFixed(2)}`)
    svg.querySelector('.g-armR')?.setAttribute('d',`M${rShX.toFixed(2)} ${shY.toFixed(2)} L${rElbX.toFixed(2)} ${rElbY.toFixed(2)} L${rWriX.toFixed(2)} ${rWriY.toFixed(2)}`)
    return
  }
  if (kind==='eye') {
    const t=elapsedMs-(mode==='hover'?-320:0)
    const b1=staticNow?0:Math.sin(clamp01((t-420)/560)*Math.PI)
    const b2=staticNow || mode==='hover'?0:Math.sin(clamp01((t-1650)/480)*Math.PI)*.85
    const blink=Math.max(b1,b2)
    svg.querySelector('.g-top')?.setAttribute('d',`M2.6 12 Q12 ${(5+8.6*blink).toFixed(2)} 21.4 12`)
    svg.querySelector('.g-bot')?.setAttribute('d',`M2.6 12 Q12 ${(19-5.4*blink).toFixed(2)} 21.4 12`)
    svg.querySelector('.g-pupil')?.setAttribute('r',(2.7*Math.max(0,1-blink*1.35)).toFixed(2))
    return
  }
  let deg=0
  if (!staticNow) {
    const t=Math.max(0,elapsedMs-(mode==='hover'?40:380))/1000
    deg=Math.sin(t*Math.PI*4.4)*14*smoothStep(0,.12,t)*Math.exp(-3*t)*(1-smoothStep(1.55,1.85,t))
  }
  svg.querySelector('.g-bell')?.setAttribute('transform',`rotate(${deg.toFixed(2)} 14 5.5)`)
}
function playGlyphContainer(container,kind,mode='toast') {
  if (!container) return
  if (container._raf) cancelAnimationFrame(container._raf)
  container._raf=0
  if (reducedMotion.matches) {poseReminderGlyph(container,kind,0,'rest');return}
  const dur=mode==='hover'?2450:2800
  const started=performance.now()
  const step=now=>{
    const dt=now-started
    poseReminderGlyph(container,kind,dt,mode)
    if (dt<dur && container.isConnected) container._raf=requestAnimationFrame(step)
    else {poseReminderGlyph(container,kind,0,'rest');container._raf=0}
  }
  poseReminderGlyph(container,kind,0,mode)
  container._raf=requestAnimationFrame(step)
}
let reminderGlyphSeq=0
function showReminder(text,minutes,preview=false,explicitIcon) {
  const iconKind=resolveReminderIcon(text,explicitIcon)
  const enabled=preview?byId('reminderSound').checked:prefs.reminderSound
  const volume=enabled?(preview?Number(byId('reminderVolume').value):prefs.reminderVolume):0
  if (bridge) return send('reminder',{text,minutes,preview,volume,icon:iconKind,soundPack:prefs.soundPack})
  const banner=byId('reminderBanner')
  if (modal.open) modal.append(banner)
  banner.querySelector('strong').textContent=text
  banner.querySelector('small').textContent=`${preview?'预览 · ':''}每 ${minutes} 分钟`
  const glyphBox=byId('rbGlyph')
  glyphBox.innerHTML=reminderGlyphMarkup(`rb${++reminderGlyphSeq}`,iconKind,28)
  banner.showPopover()
  playGlyphContainer(glyphBox,iconKind,'toast')
  if (volume) playReminderTone(volume,banner)
  const ttl=preview?4000:12000
  const arm=()=>{clearTimeout(banner.hideTimer);banner.hideTimer=setTimeout(()=>banner.hidePopover(),ttl)}
  banner.onpointerenter=()=>clearTimeout(banner.hideTimer)
  banner.onpointerleave=()=>{if (banner.matches(':popover-open')) arm()}
  arm()
}
function playReminderTone(volume,banner) {
  audioReady()
  audio?.resume().then(()=>{
    if (banner && !banner.matches(':popover-open')) return
    playSoundPack(prefs.soundPack,volume)
  }).catch(()=>{})
}
function checkReminders() {
  const due=nextReminderTime()
  if (!due || due>Date.now() || (held===null && remaining()<=prefs.notice+12)) return
  const item=prefs.reminders.filter(item=>item.enabled).sort((first,second)=>first.due-second.due)[0]
  item.due=Date.now()+item.minutes*60000
  reminderCooldown=Date.now()+13000
  save()
  showReminder(item.text,item.minutes)
  notify()
}
let loginState='loading'
function updateLoginItem(state) {
  loginState=state
  const toggle=byId('loginItem')
  if (!toggle) return
  toggle.disabled=state==='loading'
  toggle.checked=state==='on'
  const label=toggle.closest('label')
  label.querySelector('span').textContent=state==='approval'?'待批准':'开机自启'
  label.title=state==='approval'?'前往系统设置批准开机自启':windowsHost?'登录 Windows 后在系统托盘启动间奏':'登录 Mac 后在菜单栏启动间奏'
  toggle.onchange=()=>{
    const enabled=toggle.checked
    toggle.checked=loginState==='on'
    toggle.disabled=true
    send('setLoginItem',{enabled})
  }
}
const soundButton = () => button('sound',prefs.sound?'sound':'mute',prefs.sound?'关闭提示音':'开启提示音')
const valley=`<svg class="valley" aria-hidden="true" viewBox="0 0 640 240" preserveAspectRatio="xMidYMid slice">
  <defs><linearGradient id="dusk" x2="0" y2="1"><stop stop-color="#4964a6"/><stop offset=".44" stop-color="#9794c4"/><stop offset=".73" stop-color="#efb294"/><stop offset="1" stop-color="#fcdaaa"/></linearGradient>
  <radialGradient id="mistLight"><stop stop-color="#ffeebc"/><stop offset="1" stop-color="#fda587" stop-opacity="0"/></radialGradient></defs>
  <path fill="url(#dusk)" d="M0 0H640V240H0Z"/><ellipse fill="url(#mistLight)" cx="390" cy="106" rx="200" ry="147"/><circle fill="#ffefd0" cx="385" cy="88" r="21"/>
  <path fill="#bd92a0" d="M0 112L253 64 330 117 357 103 412 141 469 116 495 128 615 50 640 58V240H0Z"/>
  <path fill="#8d7da1" d="M0 64L210 66 260 113 311 99 382 143 431 153 485 163 569 117 640 92V240H0Z"/>
  <path fill="#575e8d" d="M640 61L594 90 571 107 536 112 500 135 479 136 435 154 380 161 297 193V240H640Z"/>
  <path fill="#3a4778" d="M0 49L152 87 203 83 267 118 303 121 374 165 426 176 491 210V240H0Z"/>
  <path fill="#263459" d="M640 112L572 133 545 149 496 161 465 178 404 180 348 202 259 240H640Z"/>
  <path fill="#1e2a4f" d="M0 106L119 109 181 133 226 137 301 172 328 176 426 225 493 240H0Z"/></svg>`
function activityPauseLabel(reason,name) {
  if (reason==='recording') return '录屏/共享中 · 计时已暂停'
  if (reason==='meeting') return `${name}会议中 · 计时已暂停`
  if (reason==='camera') return '视频输入中 · 计时已暂停'
  if (reason==='video') return '视频播放中 · 计时已暂停'
  return '离席中 · 计时已暂停'
}
function isMediaOrMeeting(reason) {
  return reason==='recording' || reason==='meeting' || reason==='camera' || reason==='video'
}
function home() {
  if (pendingUnlockHome) return
  displayedDay=day()
  warning=!outside && !pausedAt && !presenting && held===null && remaining()<=prefs.notice
  const canIgnore=pausedAt && !outside && held===null && isMediaOrMeeting(pauseReason)
  const controls=canIgnore?`<button class="capsule" data-act="ignoreActivity" aria-label="忽略本次自动暂停并继续计时">本次忽略</button>`:warning?`<button class="capsule" data-act="later" aria-label="拒绝本次预告，推迟 ${prefs.snooze} 分钟">拒绝 · +${prefs.snooze} 分钟</button>`:button('hold',held===null?'pause':'play',held===null?'暂停':'继续')
  const skipBtn=warning && !restartAfterNotice?'<button data-act="skipNotice" aria-label="跳过本轮休息">跳过</button>':''
  app.innerHTML=`<section class="panel"><div class="row"><div class="line title"><svg class="logo" viewBox="0 0 40 40"><use href="#logo"/></svg>间奏 · Interlude</div><div class="actions">${button('help','help','使用指南')}${soundButton()}${button('settings','settings','设置')}${bridge?button('closePanel','close','收起'):''}</div></div>
  <div class="work"><div class="row"><span class="dim">${meetingUntil?'免打扰至 '+new Date(meetingUntil).toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit'}):quiet?'免打扰中':held!==null?'专注已暂停':warning?'间奏即将开始':'距离下次间奏'} · ${lessons[next()].name}</span><span class="line">${skipBtn}<button data-act="meeting">${icon('clock')}免打扰</button></span></div><div class="row"><div class="line"><span id="time" class="time"></span>${controls}</div><button class="glass" data-act="start">${icon('play')}立即休息</button></div><div class="bar"><div id="bar"></div></div></div>
  <div class="row label"><span>选择工位微练</span><button data-act="settings">专注 ${prefs.minutes} 分钟 · 休息 ${prefs.breakMinutes} 分钟${icon('right')}</button></div>
  ${Object.entries(lessons).map(([kind,item])=>`<button class="option" data-act="${kind}"><span class="line"><span class="tile ${kind}">${icon(kind)}</span>${item.name}</span><span class="line dim">${item.desc}${icon('play')}</span></button>`).join('')}
  <div class="row tail"><button data-act="history" class="dim">${icon('clock')}今日休息 ${today().length} 次${icon('right')}</button>
  ${bridge?'<label class="line dim loginItem"><span>开机自启</span><input id="loginItem" role="switch" aria-label="开机自启" type="checkbox" disabled></label>':''}
  <button data-act="reminders" class="reminderLink">${icon('bell')}提醒${prefs.reminders.some(item=>item.enabled)?'<i></i>':''}</button>${bridge?button('quit','power','退出间奏'):'<span class="dim">网页预览</span>'}</div></section>`
  if (bridge) {
    updateLoginItem(loginState)
    renderUpdates()
  }
  const work=app.querySelector('.work')
  work.insertAdjacentHTML('afterbegin',valley)
  work.classList.toggle('quiet',held!==null || presenting || outside || !!pausedAt)
  work.classList.toggle('notice',warning)
  if (restartAfterNotice && held===null) {
    work.querySelector('.dim').textContent=`${warning?'即将开始':'距下一轮'} · ${prefs.minutes} 分钟专注`
    if (warning) work.querySelector('[data-act=start]').textContent='开始新专注'
  } else if (warning) work.querySelector('[data-act=start]').textContent='现在开始'
  if (held===null && !outside && !presenting && !pausedAt) app.querySelector(`[data-act=${next()}] .tile`).insertAdjacentHTML('afterend','<span class="nextMark">下一项</span>')
  showTime()
  if (!bridge) app.querySelector('.tail span.dim').textContent='仅覆盖此页'
  if (!prefs.log) app.querySelector('.tail button').textContent='休息记录已关闭'
  if (outside && held===null) {
    app.querySelector('.work .dim').textContent='非工作时段 · 自动提醒已停'
    const holdBtn=app.querySelector('[data-act=hold]')
    if (holdBtn) holdBtn.hidden=true
  }
  if (pausedAt) {
    if (!outside && held===null) {
      work.querySelector('.dim').textContent=activityPauseLabel(pauseReason,meetingName)
      const holdBtn=work.querySelector('[data-act=hold]')
      if (holdBtn) holdBtn.hidden=true
    }
    for (const control of app.querySelectorAll('.option,[data-act=start]')) control.disabled=true
  }
  app.querySelector('.bar').style.visibility=outside || presenting?'hidden':'visible'
  if (presenting) {
    app.querySelector('.work .dim').textContent='屏幕镜像中 · 训练暂停'
    for (const control of app.querySelectorAll('.option,.work button')) control.disabled=true
  }
  if (storageIssue) app.querySelector('.tail button').textContent='本地存储异常 · 查看记录'
}
function showTime() {
  if (pendingUnlockHome || !byId('time')) return
  byId('time').textContent=presenting?'投屏中':outside && held===null?'休息中':clock(remaining())
  byId('bar').style.width=Math.max(0,100-remaining()*100000/(focusSpan ?? interval()))+'%'
  document.title=`间奏 · ${held===null?byId('time').textContent:'暂停'}`
}
function dialog(title,content) {
  if (modal.contains(byId('reminderBanner'))) document.body.append(byId('reminderBanner'))
  modal.setAttribute('aria-label',title)
  modal.innerHTML=`<div class="row title">${title}${button('close','close','关闭')}</div>${content}`
  modal.showModal()
  modal.focus({preventScroll:true})
}
function help() {
  dialog('使用指南',`<div class="guidebook">
    <strong>到点会发生什么？</strong>
    <p>${bridge?`默认${prefs.compact?'右下角小窗':'全屏遮罩'}，按 P 切换本轮显示。`:'网页版仅覆盖当前页。'}休息共 ${prefs.breakMinutes} 分钟，含准备、训练和自由休息。到点保留壁纸，点击空白处或按任意键后再开始专注。遮罩不提供密码保护。</p>
    <strong>怎么换练或退出？</strong>
    <p>空格暂停，M 静音，N 换练，Esc 返回。${windowsHost?'右键托盘图标可退出。':bridge?'右键菜单栏图标可退出。':''}不适就停。</p>
    <strong>记录会保存在哪里？</strong>
    <p>本机保留七天播放记录，点记录可停用或清除。${bridge?'在「免打扰」中调整会议和离席自动暂停。':''}</p>
    </div><div class="actions">${bridge?'<button data-act="updates">软件更新</button>':''}<button class="save" data-act="close">知道了</button></div>`)
}
let updateState=null
let updateWaitTimer
function setUpdateState(info) {
  updateState=info
  renderUpdates()
}
function renderUpdates() {
  clearTimeout(updateWaitTimer)
  if (!updateState) return
  const {installed,automatic,available,checkedAt,outcome,checking,phase,blockedUntil=0}=updateState
  const title=app.querySelector('.panel .line.title')
  if (title && available && !byId('updateBadge')) {
    title.insertAdjacentHTML('beforeend','<button class="nextMark" id="updateBadge" data-act="updates">有新版</button>')
  }
  if (!available) byId('updateBadge')?.remove()
  if (!modal.open || !byId('automaticChecks')) return
  const remaining=blockedUntil-Date.now()
  const waiting=!checking && remaining>0
  const until=new Date(blockedUntil).toLocaleString('zh-CN',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit',second:'2-digit',hour12:false})
  if (waiting) updateWaitTimer=setTimeout(renderUpdates,remaining>60000?(remaining%60000 || 60000):Math.min(remaining,1000))
  const messages={
    idle:'尚未检查更新',current:'已是最新版本',available:`发现新版本 ${available}`,
    rateLimited:waiting?`GitHub 限流，${until} 后可重试`:'GitHub 曾限制检查频率，可重新检查。',
    unavailable:'暂时无法连接 GitHub，请检查网络后重试。',
    invalid:'发布信息或安装包不完整，请稍后重试。'
  }
  byId('installedVersion').textContent=installed
  byId('automaticChecks').checked=automatic
  byId('lastCheck').textContent=checkedAt?new Date(checkedAt).toLocaleString('zh-CN',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit',hour12:false}):'尚未检查'
  const stages={downloading:`正在下载并验证 ${available}…`,ready:`${available} 已就绪，收起面板后自动安装并重启`,failed:'自动更新失败，已保留当前版本。可手动下载。'}
  byId('updateStatus').textContent=stages[phase] || (checking?'正在检查更新…':messages[outcome])
  byId('checkUpdates').hidden=phase==='ready'
  byId('checkUpdates').disabled=checking || waiting
  byId('installUpdate').hidden=phase!=='ready'
  const showRelease=!!available || ['rateLimited','unavailable','invalid'].includes(outcome)
  byId('checkUpdates').classList.toggle('save',!showRelease)
  const waitLabel=remaining>60000?`${Math.ceil(remaining/60000)} 分钟后`:`${Math.ceil(remaining/1000)} 秒后`
  byId('checkUpdates').textContent=phase==='downloading'?'下载中…':checking?'检查中…':waiting?waitLabel:'检查更新'
  byId('openRelease').hidden=!showRelease || phase==='ready'
  byId('openRelease').textContent=available?`查看 ${available}`:'打开发布页'
}
function showUpdates() {
  if (!bridge || session) return
  dialog('软件更新',`<div class="sheet">
    <div class="group"><div class="row"><strong>间奏 · Interlude</strong><span class="dim" id="installedVersion"></span></div>
    <div class="row"><span id="updateStatus" role="status" aria-live="polite">正在读取版本…</span></div></div>
    <div class="group"><label class="row">自动检查并安装更新<input type="checkbox" role="switch" id="automaticChecks"></label>
    <div class="row"><span>上次检查</span><span id="lastCheck" class="dim"></span></div></div>
    <p class="hint">每天检查正式版，后台下载并验证签名。面板关闭后自动安装并重启，避开休息和已识别的会议。</p>
    <p class="hint">关闭后仅手动检查，不会自动安装。无需登录 GitHub。</p></div>
    <div class="actions"><button data-act="close">关闭</button><button id="checkUpdates" data-act="checkUpdates">检查更新</button><button class="save" id="openRelease" data-act="openRelease" hidden></button><button class="save" id="installUpdate" data-act="installUpdate" hidden>收起并安装</button></div>`)
  byId('automaticChecks').onchange=event=>send('setAutomaticChecks',{enabled:event.target.checked})
  renderUpdates()
}
function releasePending() {
  if (!pending || modal.open || session || (!bridge && document.hidden)) return
  pending=false
  if (held===null && !pausedAt && deadline<=Date.now()) {
    scheduleFocus(prefs.notice*1000,focusedTime(),restartAfterNotice)
    home();notify()
  }
}
modal.addEventListener('close',()=>{
  if (modal.contains(byId('reminderBanner'))) document.body.append(byId('reminderBanner'))
  releasePending()
})
document.addEventListener('visibilitychange',()=>{
  if (bridge) return
  if (document.hidden && session && session.paused===null) pause()
  if (!document.hidden) {
    if (!session && deadline<=Date.now()) pending=true
    releasePending()
  }
})
function closePanel() {
  if (modal.open) modal.close()
  releasePending()
}
function doNotDisturb() {
  const automatic=bridge?`<div class="group autoPause">
    <label class="row">会议中自动暂停<input id="detectMeetings" role="switch" type="checkbox" ${meetingAvailable && prefs.detectMeetings?'checked':''} ${meetingAvailable?'':'disabled'}></label>
    <label class="row">视频输入（摄像头）时暂停<input id="detectCamera" role="switch" type="checkbox" ${prefs.detectCamera?'checked':''}></label>
    <label class="row">视频播放时暂停<input id="detectVideo" role="switch" type="checkbox" ${prefs.detectVideo?'checked':''}></label>
    <label class="row">录屏或共享屏幕时暂停<input id="detectScreenRecording" role="switch" type="checkbox" ${prefs.detectScreenRecording?'checked':''}></label>
    <label class="row">无操作后暂停<select id="idleMinutes">${idleOptions.map(value=>`<option value="${value}" ${prefs.idleMinutes===value?'selected':''}>${value?value+' 分钟':'关闭'}</option>`).join('')}</select></label>
    <label class="row">离席满一轮休息自动开始新专注<input id="smartIdleReset" role="switch" type="checkbox" ${prefs.smartIdleReset?'checked':''}></label>
    </div><p class="hint">${meetingAvailable?'听纯音乐不暂停，不录音不录屏；浮窗自动对录屏隐身。':'当前系统不支持会议识别，可开启视频/录屏暂停或手动免打扰。'}</p>`:''
  dialog('免打扰',`${automatic}<div class="dim quietTitle">${bridge?'手动暂停专注和提醒':'同时暂停专注和自定义提醒，结束后自动继续。'}</div>
    <div class="quietGrid">${[15,30,60,120].map(minutes=>`<button data-act="quiet${minutes}">${minutes} 分钟</button>`).join('')}</div><button class="option" data-act="quiet0">直到手动继续 ${icon('pause')}</button>`)
  if (!bridge) return
  byId('detectMeetings').onchange=()=>{prefs.detectMeetings=byId('detectMeetings').checked;save();notify()}
  byId('detectCamera').onchange=()=>{prefs.detectCamera=byId('detectCamera').checked;save();notify()}
  byId('detectVideo').onchange=()=>{prefs.detectVideo=byId('detectVideo').checked;save();notify()}
  byId('detectScreenRecording').onchange=()=>{prefs.detectScreenRecording=byId('detectScreenRecording').checked;save();notify()}
  byId('smartIdleReset').onchange=()=>{prefs.smartIdleReset=byId('smartIdleReset').checked;save();notify()}
  byId('idleMinutes').onchange=()=>{prefs.idleMinutes=Number(byId('idleMinutes').value);save();notify()}
}
function reminders() {
  dialog('自定义提醒',`<p class="hint reminderIntro">免打扰、镜像投屏和工作时段外暂停提醒。</p>
    <div class="row reminderAudio"><label class="line">提醒音效<input id="reminderSound" type="checkbox" ${prefs.reminderSound?'checked':''}></label>
    <label class="line">音量${choiceField('reminderVolume','提醒音量','%',reminderVolumes)}</label></div>
    <div class="reminderList"><div id="reminderRows"></div><button class="addReminder" data-act="addReminder">${icon('plus')}添加提醒</button><div class="reminderPresets" id="reminderPresets"></div></div>
    <div class="actions"><span class="hint" id="about" role="alert"></span><button data-act="close">取消</button><button class="save" data-act="saveReminders">保存</button></div>`)
  for (const item of prefs.reminders) addReminderRow(item)
  syncReminderPresets()
  byId('reminderSound').onchange=()=>{byId('reminderVolume').disabled=!byId('reminderSound').checked}
  byId('reminderSound').onchange()
}
const quickReminderPresets=[{text:'喝口水吧',minutes:40},{text:'站一下',minutes:45},{text:'放松眼睛',minutes:20}]
function syncReminderPresets() {
  const box=byId('reminderPresets')
  const rows=byId('reminderRows')
  if (!box || !rows) return
  const existing=new Set([...rows.querySelectorAll('input[type=text]')].map(f=>f.value.trim()))
  const full=rows.childElementCount>=maxReminders
  const avail=full?[]:quickReminderPresets.filter(p=>!existing.has(p.text))
  box.hidden=!avail.length
  box.innerHTML=avail.map(p=>`<button type="button" data-act="quickReminder" data-qtext="${p.text}" data-qmin="${p.minutes}">+ ${p.text}</button>`).join('')
}
function updateRowGlyph(row) {
  const box=row.querySelector('.reminderGlyph')
  const text=row.querySelector('input[type=text]')?.value || ''
  const kind=resolveReminderIcon(text)
  if (box.dataset.kind===kind) return
  box.dataset.kind=kind
  box.innerHTML=reminderGlyphMarkup(`rg${++reminderGlyphSeq}`,kind,22)
  poseReminderGlyph(box,kind,0,'rest')
}
function addReminderRow(item) {
  const rows=byId('reminderRows')
  if (rows.childElementCount>=maxReminders) return
  const row=document.createElement('div')
  row.className='group reminderRow'
  row.innerHTML=`<div class="row"><span class="reminderGlyph" aria-hidden="true"></span><input type="text" maxlength="24" placeholder="提醒我做什么？" aria-label="提醒内容"><input type="checkbox" aria-label="开启提醒">${button('removeReminder','close','移除此条提醒')}</div>
    <div class="row"><label class="line">每 <input aria-label="提醒间隔" type="number" min="1" max="720" required> 分钟</label><span class="dim"></span><button data-act="previewReminder">试一下</button></div>`
  const [text,enabled,minutes]=row.querySelectorAll('input')
  text.value=item?.text??''
  enabled.checked=item?.enabled??true
  minutes.value=item?.minutes??40
  row.original=item
  row.oninput=()=>{
    updateRowGlyph(row)
    syncReminderPresets()
    const unchanged=item?.enabled && item.minutes===minutes.valueAsNumber
    row.querySelector('.dim').textContent=!enabled.checked?'已关闭':!unchanged?'保存后计时':!nextReminderTime()?'暂停中':item.due<=Date.now()?'即将提醒':'下次 '+new Date(item.due).toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit',hour12:false})
    byId('about').textContent=''
  }
  row.addEventListener('pointerenter',()=>{
    const box=row.querySelector('.reminderGlyph')
    if (box && !box._raf) playGlyphContainer(box,box.dataset.kind || resolveReminderIcon(text.value),'hover')
  })
  rows.append(row)
  row.oninput()
  modal.querySelector('.addReminder').hidden=rows.childElementCount>=maxReminders
  syncReminderPresets()
  if (!item) text.focus()
}
function readReminder(row) {
  const [field,toggle,intervalField]=row.querySelectorAll('input')
  const text=field.value.trim()
  const minutes=intervalField.valueAsNumber
  if (!text || text.length>24 || !validInterval(minutes)) {
    const validText=text && text.length<=24
    byId('about').textContent=validText?'请填 1 到 720 的整数':'请填 1 到 24 字的提醒'
    const invalid=validText?intervalField:field
    invalid.focus()
    return null
  }
  const previous=row.original
  const due=previous?.enabled && previous.minutes===minutes?previous.due:timerNow()+minutes*60000
  return {text,minutes,due,enabled:toggle.checked}
}
function saveReminders() {
  const items=[]
  for (const row of byId('reminderRows').children) {
    const item=readReminder(row)
    if (!item) return
    items.push(item)
  }
  prefs.reminders=items
  prefs.reminderSound=byId('reminderSound').checked
  prefs.reminderVolume=Number(byId('reminderVolume').value)
  save();modal.close();home();notify()
}
function choiceField(key,label,unit,options=choices[key]) {
  return `<select id="${key}" aria-label="${label}">${options.map(option=>`<option value="${option}" ${option===prefs[key]?'selected':''}>${option} ${unit}</option>`).join('')}</select>`
}
function picker(key,label,unit) {
  return `<label class="row">${label}${choiceField(key,label,unit)}</label>`
}
function lessonRow([kind,lesson]) {
  const details=lesson.countKey
    ? `<output for="${lesson.countKey}" id="${kind}Duration">${lesson.duration} 秒</output>${choiceField(lesson.countKey,lesson.name+'次数','次')}`
    : `<span id="${kind}Desc">${lesson.desc}</span>`
  return `<div class="row"><label class="line" for="enable-${kind}"><span class="tile ${kind}">${icon(kind)}</span>${lesson.name}</label>
    <span class="line dim">${details}<input id="enable-${kind}" type="checkbox" name="kind" value="${kind}" ${prefs.order.includes(kind)?'checked':''}></span></div>`
}
function settings() {
  const packOptions=soundPacks.map(p=>`<option value="${p}" ${prefs.soundPack===p?'selected':''}>${soundPackLabels[p]}</option>`).join('')
  dialog('间奏设置',`<nav class="tabs"><button data-act="tabClock" aria-pressed="true">计时</button><button data-act="tabLessons" aria-pressed="false">训练</button><button data-act="tabTempo" aria-pressed="false">节奏</button><button data-act="tabHours" aria-pressed="false">工作时段</button></nav>
    <div id="tabTempo" class="sheet" hidden>
      <div class="group">${picker('speed','勾脚速度','%')}<label class="row">远眺时跟随呼吸节奏<input type="checkbox" id="guided" ${prefs.guided?'checked':''}></label></div>
      <div class="group">
        <label class="row">防误触退出（双击 Esc）<input type="checkbox" id="exitGuard" ${prefs.exitGuard?'checked':''}></label>
        ${bridge?`<label class="row"><span class="line">全局快捷键<span class="dim">⌃⌥I / B / P</span></span><input type="checkbox" id="globalHotkeys" ${prefs.globalHotkeys?'checked':''}></label>
        <label class="row">录屏或共享时隐藏浮窗<input type="checkbox" id="hideInScreenCapture" ${prefs.hideInScreenCapture?'checked':''}></label>`:''}
      </div>
      <p class="hint">常规勾脚 100 拍，休息 1 分钟改练前 50 拍；关闭防误触后支持单按 Esc 退出。</p>
    </div>
    <div id="tabHours" class="sheet" hidden><div class="group"><label class="row">限定提醒时段<input type="checkbox" id="limited" ${prefs.hours.enabled?'checked':''}></label>
    <label class="row">开始<input type="time" id="fromHour" value="${prefs.hours.start}"></label><label class="row">结束<input type="time" id="toHour" value="${prefs.hours.end}"></label><label class="row">仅周一至周五<input type="checkbox" id="weekdays" ${prefs.hours.weekdays?'checked':''}></label></div><p class="hint">支持跨午夜，按开始日计算。时段外仍可手动训练。</p></div>
    <div id="tabClock" class="sheet"><div class="group"><label class="row">专注时长<span class="dim" id="focusHint"></span><span class="line"><input type="number" id="minutes" min="1" max="120" aria-label="专注时长" aria-describedby="focusHint" required value="${prefs.minutes}"> 分钟</span></label>
    <div class="row presets" data-field="minutes">${[15,20,25,45,60].map(value=>`<button data-act="preset${value}">${value}</button>`).join('')}</div></div>
    <div class="group"><label class="row">休息总时长<span class="line"><input type="number" id="breakMinutes" min="1" max="60" required value="${prefs.breakMinutes}"> 分钟</span></label>
    <div class="row presets" data-field="breakMinutes">${[1,3,5,10,15].map(value=>`<button data-act="restPreset${value}">${value}</button>`).join('')}</div></div>
    <p class="hint" id="breakHint">包含准备和训练，剩余时间留给自由休息。</p>
    <div class="group">${picker('notice','提前预告','秒')}<label class="row">拒绝后推迟<span class="line"><input type="number" id="snooze" min="1" max="60" required value="${prefs.snooze}"> 分钟</span></label>
    <label class="row">打字或拖拽时暂缓休息<input type="checkbox" id="flowProtect" ${prefs.flowProtect?'checked':''}></label></div></div>
    <div id="tabLessons" class="sheet" hidden>
    ${bridge?`<div class="group"><label class="row compactPref"><span class="line">${icon('compact')}右下角小窗</span><span class="dim" id="modeHint"></span><input id="compact" role="switch" type="checkbox" aria-label="右下角小窗" aria-describedby="modeHint" ${prefs.compact?'checked':''}></label></div>`:''}
    <div class="group">${Object.entries(lessons).map(lessonRow).join('')}</div>
    <div class="group"><div class="row"><label class="line" for="sound">声音<span class="dim">跟随系统音量</span></label><select id="soundPack" aria-label="提示音色">${packOptions}</select><button data-act="listen">${icon('play')}试听</button><input id="sound" type="checkbox" ${prefs.sound?'checked':''}></div></div></div>
    <div class="actions"><span class="hint" id="about" role="alert"></span><button data-act="close">取消</button><button class="save" data-act="save">完成</button></div>`)
  byId('minutes').oninput=markDuration
  byId('breakMinutes').oninput=markDuration
  if (bridge) {
    byId('compact').onchange=()=>{byId('modeHint').textContent=byId('compact').checked?'不遮挡桌面':'全屏遮罩'}
    byId('compact').onchange()
  }
  byId('sound').onchange=()=>{
    const on=byId('sound').checked
    modal.querySelector('[data-act=listen]').disabled=!on
    byId('soundPack').disabled=!on
    if (!on) fadeBus(bellBus)
  }
  byId('soundPack').onchange=()=>{
    if (byId('sound').checked) playSoundPack(byId('soundPack').value,100)
  }
  byId('sound').onchange()
  for (const [kind,lesson] of Object.entries(lessons)) {
    if (lesson.countKey) byId(lesson.countKey).onchange=event=>{
      byId(kind+'Duration').value=`${Number(event.target.value)*lesson.cycle} 秒`
    }
  }
  markDuration()
  byId('limited').onchange=()=>{
    for(const key of ['fromHour','toHour','weekdays']) byId(key).disabled=!byId('limited').checked
  }
  byId('limited').onchange()
}
function updateFocusHint() {
  const hint=byId('focusHint')
  if (!hint) return
  const target=byId('minutes').valueAsNumber
  const left=target*60000-focusedTime()
  const editing=!outside && !presenting && byId('minutes').validity.valid && target!==prefs.minutes
  const text=!editing?'':left<=0?'预告后重新专注':`还剩 ${clock(Math.ceil(left/1000))}`
  if (hint.textContent!==text) hint.textContent=text
}
function markDuration() {
  for(const control of modal.querySelectorAll('.presets button')) {
    control.setAttribute('aria-pressed',Number(control.textContent)===byId(control.parentElement.dataset.field).valueAsNumber)
  }
  const short=byId('breakMinutes').valueAsNumber===1
  updateFocusHint()
  byId('breakHint').textContent=short?'准备和训练都算在内，勾脚缩短为 50 拍。':'包含准备和训练，剩余时间留给自由休息。'
  byId('footDesc').textContent=short?'50 拍':'100 拍'
}
function selectTab(id) {
  modal.querySelector('.tabs').style.setProperty('--selected',[...modal.querySelectorAll('.tabs button')].findIndex(tab=>tab.dataset.act===id))
  for (const tab of modal.querySelectorAll('.tabs button')) {
    const selected=tab.dataset.act===id
    tab.setAttribute('aria-pressed',selected)
    byId(tab.dataset.act).hidden=!selected
  }
  byId('about').textContent=''
}
function applySettings() {
  const hours={enabled:byId('limited').checked,start:byId('fromHour').value,end:byId('toHour').value,weekdays:byId('weekdays').checked}
  if (hours.enabled && (!hours.start || !hours.end || hours.start===hours.end)) {
    selectTab('tabHours');byId('about').textContent='请填不同的起止时间';return
  }
  if (!byId('minutes').validity.valid) {
    selectTab('tabClock');byId('minutes').focus();byId('about').textContent='请填 1 到 120 的整数';return
  }
  if (!byId('breakMinutes').validity.valid) {
    selectTab('tabClock');byId('breakMinutes').focus();byId('about').textContent='休息请填 1 到 60 的整数';return
  }
  if (!byId('snooze').validity.valid) {
    selectTab('tabClock');byId('snooze').focus();byId('about').textContent='推迟请填 1 到 60 的整数';return
  }
  const order=Array.from(modal.querySelectorAll('[name=kind]:checked'),field=>field.value)
  if (!order.length) {selectTab('tabLessons');byId('about').textContent='请至少选择一项训练';return}
  if (order.join()!==prefs.order.join()) prefs.cursor=0
  const minutes=Number(byId('minutes').value)
  prefs.guided=byId('guided').checked
  prefs.flowProtect=byId('flowProtect').checked
  prefs.exitGuard=byId('exitGuard').checked
  if (soundPacks.includes(byId('soundPack').value)) prefs.soundPack=byId('soundPack').value
  if (bridge) {
    prefs.compact=byId('compact').checked
    if (byId('globalHotkeys')) prefs.globalHotkeys=byId('globalHotkeys').checked
    if (byId('hideInScreenCapture')) prefs.hideInScreenCapture=byId('hideInScreenCapture').checked
  }
  for (const key of Object.keys(choices)) prefs[key]=Number(byId(key).value)
  const changed=minutes!==prefs.minutes
  const elapsed=focusedTime()
  const wasOutside=outside
  prefs.hours=hours.enabled?hours:{...prefs.hours,enabled:false}
  if (outside && working()) skipMissedReminders()
  outside=!working()
  Object.assign(prefs,{order,minutes,breakMinutes:byId('breakMinutes').valueAsNumber,snooze:byId('snooze').valueAsNumber,sound:byId('sound').checked})
  if (wasOutside!==outside || (changed && (outside || presenting))) scheduleFocus()
  else if (changed) {
    const left=interval()-elapsed
    scheduleFocus(left>0?left:prefs.notice*1000,elapsed,left<=0)
  }
  save()
  modal.close()
  home()
  notify()
}
function history() {
  const records=week(prefs.records).reverse()
  const seconds=records.reduce((sum,item)=>sum+(Number.isInteger(item.duration) && item.duration>0 && item.duration<600?item.duration:lessons[item.kind].duration),0)
  dialog('近 7 天休息',`<div class="row"><span>${records.length} 次完整播放</span><span>${Math.floor(seconds/60)} 分 ${seconds%60} 秒</span></div><div class="history">${records.map(item=>`<div class="row"><span class="line"><span class="tile ${item.kind}">${icon(item.kind)}</span>${lessons[item.kind].name}</span><span class="dim">${new Date(item.end).toLocaleString('zh-CN',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit'})}</span></div>`).join('') || '<p class="hint">完成第一轮休息后，这里会显示记录。</p>'}</div><p class="hint">仅保存在本机，不检测身体动作。</p>`)
  modal.insertAdjacentHTML('beforeend',`<div class="row"><label class="line"><input id="logging" type="checkbox" ${prefs.log?'checked':''}>记录休息</label>${records.length?'<button data-act="clear">清除记录</button>':''}</div>`)
  byId('logging').onchange=event=>{prefs.log=event.target.checked;save();home()}
}
function clearHistory() {
  modal.close()
  dialog('清除全部休息记录？','<p class="hint">清除后无法恢复。训练偏好和计时不会改变。</p><div class="actions"><button data-act="close">取消</button><button class="save" data-act="erase">确认清除</button></div>')
}
let audio
function audioReady() {
  try {
    audio ??= new AudioContext({latencyHint:'interactive'})
    if (audio.state==='suspended' || audio.state==='interrupted') audio.resume().catch(()=>{})
  } catch {}
}
function reminderTone(frequency,length,delay,level) {
  if (!level) return
  audioReady()
  if (!audio || audio.state!=='running') return
  const start=audio.currentTime+delay
  const source=audio.createOscillator()
  const volume=audio.createGain()
  const stereo=audio.createStereoPanner()
  source.frequency.value=frequency
  volume.gain.setValueAtTime(.0001,start)
  volume.gain.exponentialRampToValueAtTime(.11*level/100,start+.012)
  volume.gain.exponentialRampToValueAtTime(.0001,start+length)
  source.connect(volume).connect(stereo).connect(audio.destination)
  source.start(start)
  source.stop(start+length)
}
const sections=[
  {start:600,step:600,count:30,pattern:[0],label:'双脚同步',cue:'双脚一起'},
  {start:19800,step:600,count:20,pattern:[-1,1],label:'左右交替',cue:'左右交替 · 左脚先'},
  {start:33600,step:300,count:20,pattern:[1,-1],label:'交替加速',cue:'准备加速 · 右脚先'},
  {start:40800,step:600,count:20,pattern:[-1,-1,1,0],label:'四拍变奏',cue:'放慢 · 左、左、右、双'},
  {start:54000,step:300,count:10,pattern:[-1,1,-1,1,-1,1,-1,1,0,0],label:'最后 10 拍',cue:'最后 10 拍 · 左脚先'}
]
const beats=sections.flatMap(section=>Array.from({length:section.count},(_,position)=>({
  time:(section.start+position*section.step)/1000,step:section.step/1000,
  side:section.pattern[position%section.pattern.length],position,section
})))
const breathPattern=[262,330,392,523,494,440,392,330,294,262]
const shortBeats=beats.slice(0,50)
const footBeats=()=>prefs.breakMinutes===1?shortBeats:beats
const footSections=()=>prefs.breakMinutes===1?sections.slice(0,2):sections
const trainingBell=[
  {at:0,pitch:659,endPitch:659,duration:.55,level:.75,pan:0,attack:.012},
  {at:.19,pitch:880,endPitch:880,duration:.72,level:.72,pan:0,attack:.012}
]
function soundtrack(kind) {
  const events=[]
  const note=(at,pitch,duration,level,pan=0,endPitch=pitch,attack=.006)=>{
    events.push({at,pitch,duration,level,pan,endPitch,attack})
  }
  if (kind==='lift') {
    for (let count=0;count<3;count++) note(count,330,.18,.62,0,330,.012)
    for (let count=0;count<10;count++) {
      const at=3+count*5+(count>=5?5:0)
      note(at,588,.48,.75,0,588,.012)
      note(at+3,349,.48,.75,0,349,.012)
    }
    note(28,349,.48,.75,0,349,.012)
    for (const event of trainingBell) events.push({...event,at:58+event.at})
    return events.sort((first,second)=>first.at-second.at)
  }
  if (kind!=='eye' || prefs.guided) {
    for (let count=0;count<3;count++) note(.04+count,330+count*55,.21,.61)
  }
  if (kind==='eye' && prefs.guided) {
    for (let second=0;second<20;second++) {
      const index=second%10
      const edge=index===0 || index===4
      const pitch=breathPattern[index]
      note(3+second,pitch,edge?1.85:1.16,edge?.62:.37,0,pitch,.045)
      note(3+second,pitch*2.003,.66,edge?.20:.11,0,pitch*2,.024)
      if (edge) note(3+second,index===0?131:196,index===0?4:6,.32,0,index===0?196:131,.65)
    }
  } else if (lessons[kind].hold) {
    const {hold,cycle}=lessons[kind]
    for (let start=3;start<3+durationFor(kind);start+=cycle) {
      note(start,440,.65,.72,0,554,.04)
      note(start+2,659,.7,.58,0,659,.04)
      note(start+2+hold,392,.76,.69,0,330,.045)
    }
  } else if (kind==='foot') {
    note(3,880,.18,.58)
    for (const beat of footBeats()) {
      const at=3+beat.time
      const strong=beat.position%4===0
      const pitch=beat.side===0?554:beat.side<0?440:659
      const pan=beat.side*.68
      note(at,184,.215,strong?.45:.35,0,63,.002)
      note(at,pitch,.21,strong?.38:.32,pan,pitch*.91,.003)
      note(at,pitch*2.72,.072,.096,pan,pitch*2,.002)
      if (strong) note(at,110,.32,.12)
      if (beat.step===.6) note(at+.30,2370,.056,.073,-pan*.5,1510,.002)
    }
    for (const section of footSections().slice(1)) {
      const first=3+section.start/1000
      for (const [position,lead] of [1.2,.6,.3].entries()) {
        note(first-lead,587+position*147,.15,.17,0,480+position*147)
      }
    }
  }
  if (kind==='foot') {
    for (const event of events) if (event.at>=3) event.at=3+(event.at-3)*100/prefs.speed
  }
  const end=3+durationFor(kind)
  note(end,659,1,.68)
  note(end+.19,988,1.56,.57)
  note(end+.19,1318,1.14,.16)
  return events.sort((first,second)=>first.at-second.at)
}
function playNote(context,bus,event,time) {
  const source=context.createOscillator()
  const envelope=context.createGain()
  const stereo=context.createStereoPanner()
  stereo.pan.value=event.pan
  source.frequency.setValueAtTime(event.pitch,time)
  source.frequency.exponentialRampToValueAtTime(event.endPitch,time+event.duration*.75)
  envelope.gain.setValueAtTime(0,time)
  envelope.gain.linearRampToValueAtTime(event.level,time+event.attack)
  envelope.gain.linearRampToValueAtTime(event.level*.8,time+event.attack+Math.min(.045,event.duration*.08))
  envelope.gain.exponentialRampToValueAtTime(event.level*.003,time+event.duration*.93)
  envelope.gain.linearRampToValueAtTime(0,time+event.duration)
  source.connect(envelope).connect(stereo).connect(bus)
  source.start(time)
  source.stop(time+event.duration)
}
function fadeBus(bus) {
  if (!bus) return
  bus.gain.setTargetAtTime(0,audio.currentTime,.006)
  setTimeout(()=>bus.disconnect(),60)
}
function trainingBus(context) {
  const bus=context.createGain()
  bus.connect(context.destination)
  return bus
}
let bellBus
function playSoundPack(pack=prefs.soundPack,volume=100) {
  audioReady()
  if (!audio) return
  fadeBus(bellBus)
  bellBus=trainingBus(audio)
  const scale=Math.max(0,Math.min(1,volume/100))
  if (!scale) return
  const t=audio.currentTime
  const play=(pitch,endPitch,duration,level,delay=0,attack=.012)=>{
    playNote(audio,bellBus,{pitch,endPitch,duration,level:level*scale,pan:0,attack},t+delay)
  }
  if (pack==='bowl') {
    play(293.66,293.66,2.15,.56,0,.022)
    play(809.3,807.8,1.35,.16,0,.025)
    play(1587,1585,.65,.055,0,.018)
  } else if (pack==='bell') {
    play(523.25,523.25,1.05,.46,0,.008)
    play(1048.5,1048.5,.42,.11,0,.008)
    play(783.99,783.99,1.25,.40,.17,.008)
    play(1570.5,1570.5,.48,.09,.17,.008)
  } else if (pack==='wood') {
    play(330,244,.22,.58,0,.003)
    play(710,560,.08,.12,0,.003)
    play(294,218,.24,.46,.22,.003)
  } else {
    for (const event of trainingBell) playNote(audio,bellBus,{...event,level:event.level*scale},t+event.at)
  }
}
function ringTrainingBell() {
  playSoundPack(prefs.soundPack,100)
}
function silence() {
  if (!session?.bus) return
  fadeBus(session.bus)
  session.bus=null
}
function scheduleMusic(seconds) {
  if (!session.music || !prefs.sound || session.paused!==null || audio?.state!=='running') return
  const current=audio.currentTime
  if (!session.bus) {
    session.bus=trainingBus(audio)
    session.origin=current-seconds
    session.cursor=0
  }
  while (session.cursor<session.music.length) {
    const event=session.music[session.cursor]
    if (event.at>seconds+.45) break
    session.cursor++
    if (event.at>=seconds-.025) playNote(audio,session.bus,event,Math.max(current,session.origin+event.at))
  }
}
function deskDemo() {
  return `<g class="deskDemo" transform="translate(159 195)" stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M-68 106H149" stroke="#aec8e4" stroke-width="1.4" opacity=".24"/>
    <g stroke="#6c839b" stroke-width="3" opacity=".68"><path d="M-22 23L-19 69Q-19 73-14 73H32M4 74V99M-12 103L4 99 20 103M65 42H143M124 43V103M69 39H96L103 21"/>
    <path stroke-width="7" d="M-23 21L-21 45M-13 70H26"/></g>
    <path d="M5 58L53 55Q57 55 58 59L72 99" stroke="#859bb0" stroke-width="10"/>
    <path d="M-2 59L36 61Q40 61 40 65L37 99" stroke="#c5d7e7" stroke-width="11"/>
    <path d="M-8 22Q-7 14 0 14Q8 14 10 24L9 42 13 58Q8 66-4 64Q-10 62-10 54Z" fill="#e6f3fb"/>
    <path d="M1 28L15 43H43" stroke="#8da3b6" stroke-width="8"/>
    <path d="M0 25L16 41H45" stroke="#e8f4fb" stroke-width="7"/>
    <circle cx="3" cy="2" r="10.3" fill="#edf7ff"/>
    ${[0,1].map(lane=>`<g id="shoe${lane}"><path fill="currentColor" d="M-4 0V-9Q-2-13 5-11L11-7 21-5Q25-4 24 0Z"/>
      <path stroke="#ffffff" opacity=".68" stroke-width="1.5" d="M-3-1H22"/>
      <path d="M24-10L30-16 36-10" stroke-width="2.6" stroke="currentColor"/></g>`).join('')}
  </g>`
}
function footTrack() {
  return `<svg class="track" viewBox="${footViewport()}" role="img" aria-label="脚跟贴地，跟随左右光条抬起脚尖">
    <defs><linearGradient id="runway" x2="0" y2="1"><stop stop-color="#c5e8ff" stop-opacity=".01"/><stop offset="1" stop-color="#a9d9ff" stop-opacity=".09"/></linearGradient>
      <linearGradient id="energy" x2="0" y2="1"><stop stop-color="white" stop-opacity="0"/><stop offset="1" stop-color="white" stop-opacity=".38"/></linearGradient>
      <mask id="trail"><rect x="-69" y="80" width="138" height="83" fill="url(#energy)"/></mask>
      <filter id="shine" x="-40%" y="-400%" width="180%" height="900%"><feGaussianBlur stdDeviation="4"/></filter>
    </defs>
    <path d="M29 158H371" stroke="#abd3ef" opacity=".28" stroke-dasharray="2 4"/>
    ${[0,1].map(lane=>`<g transform="translate(${lane?277:123} 0)" id="lane${lane}">
      <text y="14" fill="currentColor" text-anchor="middle" font-size="13" font-weight="600">${lane?'R　右脚':'L　左脚'}</text>
      <rect x="-69" y="23" rx="9" width="138" height="141" fill="url(#runway)"/>
      <path d="M-69 46V147M69 46V147" stroke="currentColor" opacity=".12"/>
      <rect id="wash${lane}" x="-69" y="80" width="138" height="83" fill="currentColor" mask="url(#trail)"/>
      <g id="notes${lane}">${'<g><rect x="-54" y="-4" width="108" height="8" rx="4" fill="currentColor" filter="url(#shine)" opacity=".68"/><rect x="-54" y="-3.5" width="108" height="7" rx="3.5" fill="currentColor"/><rect x="-51" y="-1.4" width="102" height="2.8" rx="1.4" fill="#fff" opacity=".74"/></g>'.repeat(6)}</g>
      <rect x="-61" y="152" width="122" height="12" rx="6" fill="currentColor" fill-opacity=".11" stroke="currentColor" stroke-opacity=".54"/>
      <g id="hit${lane}"><rect x="-62" y="152" width="124" height="12" rx="6" fill="currentColor" filter="url(#shine)"/>
      <rect x="-61" y="152" width="122" height="12" rx="6" fill="currentColor"/><rect x="-58" y="156" width="116" height="4" rx="2" fill="white" opacity=".9"/></g>
      <g id="echo${lane}" fill="currentColor">${Array.from({length:9},(_,index)=>`<circle cx="${(index-4)*12}" cy="${-index%3*3}" r="${index%2?1.4:1}"/>`).join('')}</g>
    </g>`).join('')}
    ${deskDemo()}</svg>`
}
function track(lift) {
  if (!lift) return footTrack()
  return `<svg class="track" viewBox="0 0 400 310" role="img" aria-label="保持坐姿，轻提时绿色上升，放松时下降">
    <defs><clipPath id="column"><rect x="-31" y="14" width="62" height="132" rx="11"/></clipPath>
      <linearGradient id="jade" x2="0" y2="1"><stop stop-color="#42ac89"/><stop offset="1" stop-color="#006149"/></linearGradient></defs>
    <g id="weights">${[0,1].map(lane=>`<g transform="translate(${lane?265:135} 0)" clip-path="url(#column)">
      <rect x="-31" y="14" width="62" height="132" fill="#303a38"/>
      <path id="fill${lane}" fill="url(#jade)" stroke="#9ce8ca" stroke-width="1.8"/>
      <path d="M0 23V136" stroke="#fff7" stroke-width="1.5" stroke-linecap="round"/></g>`).join('')}
      <path d="M188 15H212M194 48H206M191 80H209M194 113H206M188 145H212" stroke="#1b423d" stroke-opacity=".3" stroke-width="1.5"/>
      <circle id="levelDot" cx="200" r="5" fill="#08664f" stroke="#f2f1e8" stroke-width="2"/></g>
    <rect x="87" y="166" width="226" height="4" rx="2" fill="#0001"/><rect id="holdBar" x="87" y="166" height="4" rx="2" fill="#08644f"/>
    <g transform="translate(173 200)" stroke="#233330" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" fill="none">
      <g opacity=".29"><path d="M-22 21L-18 68H32M5 68V95M-11 99L5 95 21 99M64 41H139M124 41V99M71 37H97L105 20"/><path stroke-width="1.5" d="M-64 101H152"/></g>
      <circle cx="2" r="10"/><path fill="#f7f6ef" d="M-7 24Q-6 13 1 14Q8 14 9 25V47L38 50Q43 50 43 57L47 92 61 95Q65 96 64 99H38L34 61H1Q-8 61-8 53Z"/>
      <path d="M0 24L15 43H43M-2 33L12 49H37" fill="#f7f6ef"/>
      <path id="curve" stroke="#087258" stroke-width="6"/><path id="rise" stroke="#087258" d="M5 95V77M-2 84L5 77 12 84"/>
    </g></svg>`
}
function phase(key) {
  if (session.phase===key) return false
  session.phase=key
  return true
}
function drawFeet(seconds) {
  const pattern=footBeats()
  const index=pattern.findLastIndex(beat=>beat.time<=seconds)
  const beat=pattern[index]
  const nextBeat=pattern[index+1]
  const elapsed=beat?seconds-beat.time:Infinity
  const gap=nextBeat && (!beat || (nextBeat.section!==beat.section && elapsed>=.38))
  const current=gap?nextBeat:beat
  const color=['#21dbff','#30f4cd','#bafb31'][current.side+1]
  if (phase(`${index}-${gap}`)) {
    byId('score').innerHTML=`${String(index+1).padStart(String(pattern.length).length,'0')} <span>/ ${pattern.length}</span>`
    byId('move').textContent=gap?current.section.cue:`${['左','双','右'][current.side+1]}脚勾起`
    byId('scene').style.setProperty('--accent',color)
    byId('caption').textContent=`${pad(sections.indexOf(current.section)+1)}　${current.section.label} · ${Math.round(prefs.speed*.6/current.step)} BPM`
    byId('instruction').textContent=gap?'等光条落线再勾脚':current.section===sections[3]?'左 · 左 · 右 · 双':current.section===sections[4]?'左右交替，最后两拍双脚一起':'光条落线时勾起，随后放下'
    if (gap) byId('instruction').innerHTML='<span class="leadIn" aria-label="预备"><i></i><i></i><i></i></span>'
  }
  if (gap) {
    const lead=nextBeat.time-seconds
    const cues=byId('instruction').firstElementChild.children
    for(const [position,at] of [1.2,.6,.3].entries()) cues[position].classList.toggle('lit',lead<=at)
  }
  const kick=reducedMotion.matches?0:Math.max(0,1-elapsed/.22)**2
  byId('score').style.transform=`scale(${1+.036*kick})`
  for (let lane=0;lane<2;lane++) {
    const side=lane?1:-1
    const lead=nextBeat?nextBeat.time-seconds:Infinity
    const rising=!reducedMotion.matches && lead<.115 && nextBeat.side!==-side
    const tail=beat?.step===.3 ? .21 : .32
    const falling=elapsed<tail && beat.side!==-side
    const fraction=rising?1-lead/.115:falling?Math.min(1,(tail-elapsed)/(tail-.065)):0
    const strength=reducedMotion.matches?Number(falling):fraction*fraction*(3-2*fraction)
    const laneColor=lane?'#bafb31':'#21dbff'
    byId('lane'+lane).style.color=laneColor
    byId('hit'+lane).style.opacity=falling?strength:0
    byId('wash'+lane).style.opacity=reducedMotion.matches?0:strength*.62
    const pedal=byId('pedal'+lane)
    pedal.style.setProperty('--pulse',strength)
    pedal.style.transform=reducedMotion.matches?'none':`rotate(${-strength*5}deg)`
    const trail=byId('echo'+lane)
    const travel=Math.min(1,elapsed/tail)
    trail.style.opacity=falling && !reducedMotion.matches?(1-travel)**2:0
    if(falling) trail.setAttribute('transform',`translate(0 ${155-30*travel}) scale(${1+travel*.28} ${.5+travel})`)
    const shoe=byId('shoe'+lane)
    shoe.style.color=strength>.08?laneColor:'#7c91a6'
    shoe.lastElementChild.style.opacity=strength
    shoe.setAttribute('transform',`translate(${37+lane*35} 104) rotate(${reducedMotion.matches?0:-strength*28})`)
    const notes=byId('notes'+lane).children
    for (let slot=0;slot<notes.length;slot++) {
      const upcoming=pattern[index+slot+1]
      const until=upcoming?upcoming.time-seconds:9
      const visible=until<1.65 && upcoming.side!==-side && (!reducedMotion.matches || slot===0)
      notes[slot].setAttribute('opacity',visible?(reducedMotion.matches?.72:Math.min(1,(1.65-until)*3)):0)
      if(visible) {
        notes[slot].style.color=upcoming.side===0?'#30f4cd':laneColor
        notes[slot].setAttribute('transform',`translate(0 ${reducedMotion.matches?80:158-until*80})`)
      }
    }
  }
}
const reducedMotion=matchMedia('(prefers-reduced-motion: reduce)')
function drawEye(seconds) {
  const cycle=seconds%10
  const inhale=cycle<4
  const part=inhale?cycle/4:(cycle-4)/6
  const progress=(1-Math.cos(Math.PI*part))/2
  const level=inhale?progress:1-progress
  const voice=prefs.sound && audio?.state==='running'
  const left=Math.ceil(20-seconds)
  if (phase(`${left}-${voice}`)) {
    byId('far').textContent=clock(left)
    byId('breath').textContent=prefs.guided?(inhale?'轻轻吸气':'慢慢呼气'):'自然呼吸'
    byId('eyetip').textContent=voice?'把目光停在 6 米外，听到双铃再回来':'把目光停在 6 米外，让眼睛休息一会儿'
  }
  const ring=byId('breathRing')
  const fixed=reducedMotion.matches || !prefs.guided
  ring.style.transform=fixed?'none':`scaleX(${.33+.67*level})`
  ring.style.opacity=fixed?.62:.54+.46*level
  byId('scene').style.setProperty('--air',fixed?.35:level)
}
function drawLift(seconds) {
  const rest=seconds>=25 && seconds<30
  const work=seconds>=30?seconds-5:seconds
  const count=rest?5:Math.floor(work/5)+1
  const cycle=work%5
  const up=!rest && cycle<3
  const left=rest?30-seconds:(up?3:5)-cycle
  if (phase(`${count}-${up}-${rest}`)) {
    byId('score').innerHTML=`${pad(count)} <span>/ 10</span>`
    byId('caption').textContent=rest?'组间休息':`${count>5?'第二':'第一'}组 · 轻提 3 秒，放松 2 秒`
    byId('instruction').textContent=rest?'双脚放平，准备第二组':up?'轻轻收紧，保持自然呼吸':'慢慢松开，让身体放松'
    byId('weights').style.opacity=rest?.18:1
    byId('rise').style.opacity=rest?0:1
  }
  byId('move').textContent=`${rest?'小休一下':up?'轻轻提起':'慢慢放松'}  ·  ${Math.ceil(left)} 秒`
  const fraction=rest?0:up?1-left/3:left/2
  const level=reducedMotion.matches?(up?1:0):fraction*fraction*(3-2*fraction)
  const height=146-level*132
  const ripple=4*Math.sin(level*Math.PI)*(up?1:-1)
  byId('holdBar').setAttribute('width',226*(reducedMotion.matches?Math.ceil(left):left)/(rest?5:up?3:2))
  byId('levelDot').setAttribute('cy',height)
  for (let lane=0;lane<2;lane++) {
    byId('fill'+lane).setAttribute('d',`M-33 ${height}Q0 ${height-ripple} 33 ${height}V150H-33Z`)
  }
  byId('curve').setAttribute('d',`M-18 67 Q5 ${81-23*level} 29 67`)
  byId('rise').setAttribute('transform',`translate(0 ${3-7*level}) rotate(${up?0:180} 5 86)`)
}
function stretchDemo(kind) {
  const shoulders=`<g fill="url(#skin)">
    <path d="M178 92V144H222V92"/><rect x="162" y="21" width="76" height="97" rx="38"/>
    <path d="M162 60Q151 61 157 76L165 81M238 60Q249 61 243 76L235 81"/>
    <path fill="#253249" d="M161 65Q149 15 194 14Q245 7 239 66L230 57 224 42Q211 52 177 45L170 59Z"/>
    <path d="M184 73h4m24 0h4m-24 20q8 5 16 0" stroke="#674b49" stroke-width="3.5" fill="none"/>
    <g id="halfBody"><path id="sleeve" fill="url(#cloth)"/><path id="seam" stroke="#f9fdff" stroke-width="2" opacity=".45" fill="none"/></g>
    <use href="#halfBody" transform="translate(400) scale(-1 1)"/>
    <path d="M178 128Q200 161 222 128" fill="none" stroke="#a3bdeb" stroke-width="5"/>
    <path d="M138 197V260M262 197V260" stroke="#2a4b82" opacity=".5" stroke-width="3"/></g>`
  const hand=`<g transform="translate(8 0)" fill="url(#skin)">
    <path d="M161 273L160 218Q136 184 141 134H248Q252 180 231 218V273Z"/>
    <g stroke="#ffd8b7" stroke-width="25">${[[145,169,98],[154,139,55],[181,134,33],[208,136,46],[235,145,75]].map(([center,base,tip],index)=>`<path id="finger${index}" d="M${center} ${base}V${tip}" style="transform-origin:${center}px ${base}px"/>`).join('')}</g>
    <path d="M145 166Q148 191 165 211" stroke="#ffd8b7" stroke-width="21" fill="none"/>
    <path d="M156 162Q184 168 183 201M178 155Q199 150 225 155" stroke="#cf8068" stroke-opacity=".5" stroke-width="3" fill="none"/>
    <rect x="154" y="231" width="83" height="48" rx="10" fill="url(#cloth)"/><path d="M160 239H231" stroke="#fff" opacity=".4" stroke-width="2"/></g>`
  return `<svg class="track stretch" viewBox="0 0 400 310" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="${lessons[kind].name}示范">
    <defs><linearGradient id="skin" x2="0" y2="1"><stop stop-color="#ffd8b7"/><stop offset="1" stop-color="#eaa283"/></linearGradient>
    <linearGradient id="cloth" x2="0" y2="1"><stop stop-color="#849fed"/><stop offset="1" stop-color="#3d5c9c"/></linearGradient></defs>
    <circle cx="200" cy="141" r="132" fill="currentColor" opacity=".045"/>
    ${kind==='shrug'?shoulders:hand}
    <g stroke="currentColor" stroke-width="5" fill="none"><path id="arrows"/><path d="M120 301H280" opacity=".14"/><path id="stretchProgress" d="M120 301H280" pathLength="100" stroke-dasharray="100"/></g></svg>`
}
function drawStretch(kind,seconds) {
  const {hold,cycle}=lessons[kind]
  const count=Math.floor(seconds/cycle)+1
  const position=seconds%cycle
  const stage=position<2?0:position<hold+2?1:2
  const left=[2,hold+2,cycle][stage]-position
  const shoulders=kind==='shrug'
  const moves=shoulders?['轻轻耸肩','保持，别憋气','慢慢沉肩']:['缓缓张开','轻松保持','慢慢并拢']
  if (phase(`${count}-${stage}-${Math.ceil(left)}`)) {
    byId('score').innerHTML=`${pad(count)} <span>/ ${pad(lessons[kind].count)}</span>`
    byId('caption').textContent=`保持 ${hold} 秒`
    byId('move').textContent=`${moves[stage]} · ${Math.ceil(left)} 秒`
    byId('instruction').textContent=shoulders?'双肩靠近耳朵，头部保持不动':'手肘轻靠桌面，手腕保持自然'
  }
  const progress=1-left/(stage===1?hold:2)
  const amount=reducedMotion.matches?1:(1-Math.cos(progress*Math.PI))/2
  const level=stage===1?1:stage===0?amount:1-amount
  const arrows=byId('arrows')
  arrows.style.opacity=stage===1?0:1
  byId('stretchProgress').setAttribute('stroke-dashoffset',100*(reducedMotion.matches?Math.ceil(left):left)/(stage===1?hold:2))
  if (shoulders) {
    const height=144-36*level
    byId('sleeve').setAttribute('d',`M200 145Q188 141 178 128L133 ${height}Q108 ${height} 100 ${height+32}L88 260H201V145Z`)
    byId('seam').setAttribute('d',`M164 ${139-11*level}L132 ${height+6}Q116 ${height+9} 111 ${height+26}`)
    arrows.setAttribute('d','M70 133V91M59 102L70 91 81 102M330 133V91M319 102L330 91 341 102')
    arrows.setAttribute('transform',`translate(0 ${stage===2?258-28*level:30-28*level}) scale(1 ${stage===2?-1:1})`)
  } else {
    for (const [index,angle] of [-32,-14,-4,6,18].entries()) {
      byId('finger'+index).style.transform=`rotate(${(index===0?-14:0)+angle*level}deg)`
    }
    arrows.setAttribute('d',stage===2?'M36 142H78M67 131L78 142 67 153M364 142H322M333 131L322 142 333 153':'M78 142H36M47 131L36 142 47 153M322 142H364M353 131L364 142 353 153')
  }
}
let frame=0
function restoreFromActivityPause(now,applyBuffer) {
  const offset=now-pausedAt
  deadline=deadline>pausedAt?deadline+offset:now+(prefs.notice+1)*1000
  if (applyBuffer && !session && held===null && !outside) {
    const minLeft=Math.max(prefs.notice+1,10)*1000
    const targetLeft=Math.max(prefs.notice+2,10)*1000
    if (deadline-now<minLeft) deadline=now+targetLeft
  }
  for (const item of prefs.reminders) if (item.enabled) item.due+=offset
  pausedAt=0
  hadActivityPause=false
  awayOrigin=null
  skipMissedReminders()
  save()
  return offset
}
function setActivity(reason,now=Date.now(),appName='') {
  if (!reason) {
    ignoredActivity=''
  } else if (ignoredActivity && isMediaOrMeeting(reason)) {
    return
  }
  if (reason===pauseReason && appName===meetingName) return
  pauseReason=reason
  meetingName=appName
  if (reason) {
    if (!pausedAt) {
      pausedAt=now
      if (!session && held===null && !outside && !presenting && (reason==='idle' || reason==='sleep')) {
        awayOrigin={startedAt:now,previousLeft:Math.max(0,deadline-now),previousSpan:focusSpan,previousRestart:restartAfterNotice}
      }
    }
    if (isMediaOrMeeting(reason)) {
      hadActivityPause=true
      awayOrigin=null
    }
    pending=false
    flowDeferred=false
    if (!bridge) byId('reminderBanner').hidePopover()
    if (session && reason==='sleep') {
      cancelAnimationFrame(frame)
      silence()
      fadeBus(bellBus)
      session.beforeSleep=elapsedSeconds(session.lastFrame)
      return
    }
    if (session) return finish('skip')
  } else {
    const awayMs=pausedAt?Math.max(0,now-pausedAt):0
    if (prefs.smartIdleReset && awayOrigin && !hadActivityPause && !session && held===null && !outside && awayMs>=prefs.breakMinutes*60000) {
      const awayMinutes=Math.max(1,Math.round(awayMs/60000))
      undoIdleData={...awayOrigin,awayMinutes}
      lastIdleReset={awayMinutes,at:now}
      awayOrigin=null
      pausedAt=0
      hadActivityPause=false
      scheduleFocus()
      skipMissedReminders()
      save()
      home();notify()
      send('idleReset',{awayMinutes})
      if (modal.open && byId('reminderRows')) {
        for (const row of byId('reminderRows').children) row.oninput()
      }
      return
    }
    const offset=restoreFromActivityPause(now,hadActivityPause)
    if (session) return resumeBreak(offset)
  }
  home();notify()
  if (modal.open && byId('reminderRows')) {
    for (const row of byId('reminderRows').children) row.oninput()
  }
}
function undoSmartIdleReset(now=Date.now()) {
  if (!undoIdleData || session || pausedAt || presenting || outside || held!==null) return
  const minLeft=Math.max(prefs.notice+1,10)*1000
  const targetLeft=Math.max(prefs.notice+2,10)*1000
  const restoredLeft=undoIdleData.previousLeft<minLeft?targetLeft:undoIdleData.previousLeft
  const prevSpan=undoIdleData.previousSpan ?? interval()
  scheduleFocus(restoredLeft,Math.max(0,prevSpan-restoredLeft),undoIdleData.previousRestart)
  undoIdleData=null
  home();notify()
}
function ignoreActivity(now=Date.now()) {
  if (!pausedAt || !isMediaOrMeeting(pauseReason)) return
  ignoredActivity=pauseReason
  pauseReason=''
  meetingName=''
  restoreFromActivityPause(now,true)
  send('ignoreActivity')
  home();notify()
  if (modal.open && byId('reminderRows')) {
    for (const row of byId('reminderRows').children) row.oninput()
  }
}
function elapsedSeconds(now=performance.now()) {
  return Math.max(0,((session.paused??now)-session.start)/1000)
}
function resumeBreak(sleepDuration) {
  const now=performance.now()
  session.inputAfter=now+1500
  if (session.scene==='waiting') return
  if (session.paused===null) {
    const elapsed=session.beforeSleep+Math.max(0,sleepDuration)/1000
    if (elapsed>=session.limit) return waitForReturn(false)
    session.lastFrame=now
    session.start=now-(session.completed?elapsed:session.beforeSleep)*1000
    if (!session.completed) {
      session.paused=now
      session.last=-1
      render()
      pauseView(true)
    }
  }
  animate()
}
function footViewport() {
  return session.compact?'0 8 400 170':'0 0 400 310'
}
function syncModeWidth() {
  const control=byId('windowMode')
  if (!control) return
  const width=Math.ceil(control.getBoundingClientRect().width)
  if (width>0) app.style.setProperty('--mode-w',`${width}px`)
}
function showWindowMode() {
  const compact=session.compact
  document.body.classList.toggle('compact',compact)
  if (session.kind==='foot') app.querySelector('.track')?.setAttribute('viewBox',footViewport())
  const control=byId('windowMode')
  control.title=compact?'恢复全屏遮罩 (P)':'切到右下角小窗 (P)'
  control.innerHTML=icon(compact?'expand':'compact')+(compact?'全屏':'小窗')
  syncModeWidth()
}
function breakSnoozeSecond() {
  return prefs.snooze===1?5:prefs.snooze
}
function clearEscHint() {
  if (!session) return
  clearTimeout(session.escTimer)
  session.escArmUntil=0
  const hint=byId('escHint')
  if (hint) hint.hidden=true
}
function handleEscape() {
  if (!session) {
    if (!modal.open) send('closePanel')
    return
  }
  const sheet=byId('scenerySheet')
  if (sheet && !sheet.hidden) {
    closeScenerySheet()
    return
  }
  if (pauseReason==='sleep') return
  if (session.scene==='waiting') return returnFromRest()
  if (!prefs.exitGuard) return finish('skip')
  const now=performance.now()
  if (session.escArmUntil && now<=session.escArmUntil) {
    clearEscHint()
    return finish('skip')
  }
  session.escArmUntil=now+1500
  const hint=byId('escHint')
  if (hint) hint.hidden=false
  clearTimeout(session.escTimer)
  session.escTimer=setTimeout(()=>{
    if (session) session.escArmUntil=0
    const h=byId('escHint')
    if (h) h.hidden=true
  },1500)
}
function start(kind,switching=false,limitOverride=null,adHoc=false) {
  if (pausedAt || presenting || (session && !switching) || !validKind(kind)) return
  const limit=session?session.limit-elapsedSeconds():(limitOverride ?? prefs.breakMinutes*60)
  if (switching && (session.completed || limit<durationFor(kind)+3)) return
  const previous=session?.previous??Math.max(0,deadline-Date.now())
  const isAdHoc=session?.adHoc??adHoc
  if (switching) {
    silence()
    cancelAnimationFrame(frame)
  }
  clearTimeout(unlockFallbackTimer)
  unlockFallbackTimer=0
  pendingUnlockHome=false
  clearTimeout(enterClassTimer)
  enterClassTimer=0
  pending=false
  flowDeferred=false
  undoIdleData=null
  if (!bridge) byId('reminderBanner').hidePopover()
  modal.close()
  fadeBus(bellBus)
  if (prefs.sound) audioReady()
  const compact=!!bridge && (session?.compact??prefs.compact)
  const secondSnooze=breakSnoozeSecond()
  session={kind,compact,adHoc:isAdHoc,start:performance.now(),limit,completed:false,paused:null,phase:null,scene:null,last:-1,music:soundtrack(kind),previous,escArmUntil:0,escTimer:0,deferredLinks:[]}
  document.body.className=`locked ${kind}`
  if (!switching && !reducedMotion.matches) {
    document.body.classList.add('entering')
    enterClassTimer=setTimeout(()=>{document.body.classList.remove('entering');enterClassTimer=0},520)
  }
  app.dataset.kind=kind
  app.innerHTML=`<header>${icon('clock')}<span id="wall"></span><span id="breakLeft"></span></header><section id="scene"></section>
    <div id="paused" hidden><div><h1>已暂停</h1><p id="position"></p><button data-act="resume">${icon('play')}继续训练</button></div></div>
    <footer><div class="escHint" id="escHint" role="status" hidden>再按一次 Esc 退出</div><div class="actions"><button data-act="skip">${icon('skip')}<span id="skipLabel">跳过休息</span></button><button data-act="later1" ${held!==null?'hidden':''}>+1 分</button><button data-act="later" ${held!==null?'hidden':''}>+${secondSnooze} 分</button><span id="toggle">${button('pause','pause','暂停')}</span><span id="speaker">${soundButton()}</span></div><p>按 <kbd>空格</kbd> 暂停或继续　按 <kbd>Esc</kbd> 结束休息</p></footer>`
  document.title='间奏 · 休息中'
  if (held===null) {
    try {localStorage.removeItem(timerKey)} catch {storageIssue=true}
  }
  const alternate=prefs.order[(prefs.order.indexOf(kind)+1)%prefs.order.length]
  if (alternate!==kind) {
    session.alternate=alternate
    byId('toggle').insertAdjacentHTML('beforebegin',button('swap','swap',`换为${lessons[alternate].name} (N)`))
  }
  app.querySelector('footer p').innerHTML=`<kbd>空格</kbd> <span id="keyPause">暂停</span>${session.alternate?'　<kbd>N</kbd> 换练':''}　<kbd>M</kbd> <span id="keySound">${prefs.sound?'静音':'开声'}</span>　<kbd>Esc</kbd> ${prefs.exitGuard?'双击退出':'退出'}`
  app.querySelector('footer').setAttribute('aria-label','训练控制')
  if (bridge) {
    app.insertAdjacentHTML('beforeend','<button id="windowMode" data-act="windowMode" aria-keyshortcuts="P"></button>')
    if (typeof ResizeObserver==='function') new ResizeObserver(syncModeWidth).observe(byId('windowMode'))
    showWindowMode()
  }
  if (!switching) send('lock',{compact})
  animate()
}
function completeLesson() {
  if (session.completed) return
  session.completed=true
  const kind=session.kind
  if (prefs.log) prefs.records=[...week(prefs.records),{end:Date.now(),kind,duration:durationFor(kind)}]
  if (prefs.order.includes(kind)) prefs.cursor=(prefs.order.indexOf(kind)+1)%prefs.order.length
  save()
}
function landscapePeriod(hour=new Date().getHours()) {
  if (hour<5 || hour>=20) return 'night'
  if (hour<12) return 'morning'
  return hour<17?'afternoon':'evening'
}
function nextLandscape(period) {
  const count=landscapeCounts[period]
  const history=prefs.landscapeHistory[period] || []
  const complete=history.length===count
  const excluded=complete?history.slice(-1):history
  const available=Array.from({length:count},(_,index)=>index+1).filter(number=>!excluded.includes(number))
  const selected=available[Math.floor(Math.random()*available.length)]
  prefs.landscapeHistory[period]=complete?[selected]:[...history,selected]
  return landscapeGroups[period][selected-1]
}
function displayLandscapes(period,primary) {
  if (!session.deck?.includes(primary)) {
    const deck=[...landscapeGroups[period]]
    for (let end=deck.length-1;end>0;end--) {
      const choice=Math.floor(Math.random()*(end+1))
      const swap=deck[end]
      deck[end]=deck[choice]
      deck[choice]=swap
    }
    session.deck=deck
  }
  const start=session.deck.indexOf(primary)
  const rotate=photos=>[...photos.slice(start),...photos.slice(0,start)]
  const remaining=Object.keys(landscapeGroups).filter(group=>group!==period).flatMap(group=>landscapeGroups[group])
  return [...rotate(session.deck),...rotate(remaining)]
}
function formatCoords(coords) {
  if (!Array.isArray(coords) || coords.length!==2) return ''
  const [lat,lng]=coords
  if (typeof lat!=='number' || typeof lng!=='number') return ''
  return `${Math.abs(lat).toFixed(2)}°${lat>=0?'N':'S'}, ${Math.abs(lng).toFixed(2)}°${lng>=0?'E':'W'}`
}
function sceneryMeta(source) {
  const item=globalThis.SCENERY_META?.[source]
  if (item) return item
  const period=source?.match(/^scenery\/(morning|afternoon|evening|night)-/)?.[1] || landscapePeriod()
  return {period,locationVerified:false,title:periodLabels[period] || '自然风景',region:'',coords:null,facts:[],intro:'',detail:'',photographer:'',license:'',wikiUrl:'',mapUrl:'',sourceUrl:'',topTone:'dark',trScrim:.44,blScrim:.54}
}
function syncDeferredUI() {
  const count=session?.deferredLinks?.length || 0
  const explore=app.querySelector('.rest-explore')
  if (explore) {
    explore.textContent=count?`查看地点详情与跳转 ↗ · 已约 ${count}`:'查看地点详情与跳转 ↗'
    explore.classList.toggle('has-queued',count>0)
  }
  const note=byId('sheetQueueNote')
  if (note) {
    if (session?.scene==='rest') {
      note.hidden=false
      note.classList.toggle('has-items',count>0)
      note.textContent=count?`已预约 ${count} 个页面，本轮休息结束返回桌面时自动打开（再点可取消）`:'休息中点击上方按钮会先收藏，等本轮休息结束后自动打开'
    } else if (session?.scene==='waiting' && count>0) {
      note.hidden=false
      note.classList.add('has-items')
      note.textContent=`已预约 ${count} 个页面，返回桌面时将自动打开`
    } else {
      note.hidden=true
      note.classList.remove('has-items')
      note.textContent=''
    }
  }
  if (session?.scene==='waiting') {
    const prompt=byId('scene')?.querySelector('p')
    if (prompt) prompt.textContent=count?`点击空白处或按任意键返回 · 将自动打开已预约的 ${count} 个页面`:'点击空白处或按任意键返回'
  }
}
function syncScenerySheet(source) {
  const sheet=byId('scenerySheet')
  if (!sheet) return
  const meta=sceneryMeta(source)
  const queued=session?.deferredLinks || []
  sheet.dataset.photo=source
  byId('sheetTitle').textContent=meta.title
  byId('sheetRegionText').textContent=meta.region || periodLabels[meta.period] || ''
  const facts=[...(meta.facts || [])]
  const coordText=formatCoords(meta.coords)
  if (coordText) facts.push(coordText)
  byId('sheetFacts').innerHTML=facts.map(f=>`<span>${f}</span>`).join('')
  byId('sheetDetail').textContent=meta.detail || meta.intro || ''
  const creditParts=[]
  if (meta.photographer) creditParts.push(`摄影 · ${meta.photographer}`)
  if (meta.license) creditParts.push(meta.license)
  byId('sheetCredit').textContent=creditParts.join(' · ')
  const wikiBtn=byId('sheetWikiBtn')
  const mapBtn=byId('sheetMapBtn')
  const srcBtn=byId('sheetSourceBtn')
  if (wikiBtn) {
    const isQueued=!!(meta.wikiUrl && queued.includes(meta.wikiUrl))
    wikiBtn.hidden=!meta.wikiUrl
    wikiBtn.classList.toggle('is-queued',isQueued)
    wikiBtn.setAttribute('aria-pressed',String(isQueued))
    wikiBtn.textContent=isQueued?(meta.wikiLang==='en'?'✓ 休完后打开 Wikipedia':'✓ 休完后打开维基'):(meta.wikiLang==='en'?'Wikipedia 深入了解 ↗':'维基百科 · 深入了解 ↗')
  }
  if (mapBtn) {
    const isQueued=!!(meta.mapUrl && queued.includes(meta.mapUrl))
    mapBtn.hidden=!meta.mapUrl
    mapBtn.classList.toggle('is-queued',isQueued)
    mapBtn.setAttribute('aria-pressed',String(isQueued))
    mapBtn.textContent=isQueued?'✓ 休完后打开地图':'Apple 地图 ↗'
  }
  if (srcBtn) {
    const isQueued=!!(meta.sourceUrl && queued.includes(meta.sourceUrl))
    srcBtn.hidden=!meta.sourceUrl
    srcBtn.classList.toggle('is-queued',isQueued)
    srcBtn.setAttribute('aria-pressed',String(isQueued))
    srcBtn.textContent=isQueued?'✓ 休完后打开原图':'查看原图 ↗'
  }
  syncDeferredUI()
}
function openScenerySheet() {
  if (!session || (session.scene!=='rest' && session.scene!=='waiting') || session.compact) return
  const sheet=byId('scenerySheet')
  const plaque=byId('sceneryPlaque')
  if (!sheet || !plaque) return
  syncScenerySheet(plaque.dataset.photo || '')
  sheet.hidden=false
  plaque.classList.add('is-dim')
  if (bridge && session.scene==='waiting') send('waitingInspect',{open:true})
}
function closeScenerySheet() {
  const sheet=byId('scenerySheet')
  const plaque=byId('sceneryPlaque')
  const wasOpen=!!(sheet && !sheet.hidden)
  if (sheet) sheet.hidden=true
  if (plaque) plaque.classList.remove('is-dim')
  if (wasOpen && session) {
    session.sheetClosedAt=performance.now()
    if (bridge && session.scene==='waiting') send('waitingInspect',{open:false})
  }
}
function openSceneryExternal(field) {
  const photo=byId('scenerySheet')?.dataset.photo || byId('sceneryPlaque')?.dataset.photo
  if (!photo) return
  const meta=sceneryMeta(photo)
  const url=meta[field]
  if (!url) return
  if (session?.scene==='rest') {
    const list=session.deferredLinks || (session.deferredLinks=[])
    const index=list.indexOf(url)
    if (index>=0) list.splice(index,1)
    else if (list.length<8) list.push(url)
    syncScenerySheet(photo)
    return
  }
  const urls=[...(session?.deferredLinks || []).filter(item=>item!==url),url]
  if (session) session.deferredLinks=[]
  if (bridge) {
    closeScenerySheet()
    send('openExternal',{url:urls[0],urls,exitRest:true})
    finish('done')
  } else {
    for (const item of urls) window.open(item,'_blank','noopener,noreferrer')
    if (session?.scene==='waiting') finish('done')
  }
}
function applySceneryPlaque(source) {
  const meta=sceneryMeta(source)
  app.dataset.topTone=meta.topTone || 'dark'
  app.style.setProperty('--r-tr-scrim',String(meta.trScrim ?? .44))
  app.style.setProperty('--r-bl-scrim',String(meta.blScrim ?? .54))
  const plaque=byId('sceneryPlaque')
  if (!plaque) return
  plaque.dataset.verified=String(!!meta.locationVerified)
  plaque.dataset.photo=source
  byId('sceneryTitle').textContent=meta.title
  byId('sceneryRegionText').textContent=meta.region || periodLabels[meta.period] || ''
  const coordEl=byId('sceneryCoords')
  const coordStr=formatCoords(meta.coords)
  if (coordEl) {
    coordEl.textContent=coordStr?`· ${coordStr}`:''
    coordEl.hidden=!coordStr
  }
  const factsEl=byId('sceneryFacts')
  if (factsEl) {
    const facts=meta.facts || []
    factsEl.innerHTML=facts.map(f=>`<span>${f}</span>`).join('')
    factsEl.hidden=!facts.length
  }
  byId('sceneryIntro').textContent=meta.intro || ''
  byId('sceneryCredit').textContent=meta.photographer?`摄影 · ${meta.photographer}`:''
  plaque.hidden=false
  syncScenerySheet(source)
  if (!reducedMotion.matches) {
    plaque.classList.remove('is-swap')
    void plaque.offsetWidth
    plaque.classList.add('is-swap')
  }
}
function changeLandscape(period=landscapePeriod()) {
  session.landscapePeriod=period
  const source=nextLandscape(period)
  const photo=new Image()
  photo.alt=''
  photo.className='landscape'
  session.photo=photo
  photo.onload=()=>{
    if (session?.photo!==photo) return
    const commit=()=>{
      if (session?.photo!==photo) return
      const previous=app.querySelector('.landscape:last-of-type')
      if (previous) {
        app.querySelectorAll('.landscape').forEach(item=>{if (item!==previous) item.remove()})
        previous.after(photo)
        if (reducedMotion.matches) previous.remove()
        else photo.onanimationend=()=>previous.remove()
      } else app.prepend(photo)
      applySceneryPlaque(source)
      if (bridge) {
        const photos=displayLandscapes(period,source)
        const captions=photos.map(path=>{
          const m=sceneryMeta(path)
          return {title:m.title,region:m.region || periodLabels[m.period] || '',intro:m.intro,topTone:m.topTone,trScrim:m.trScrim,blScrim:m.blScrim}
        })
        send('scenery',{photos,captions})
      }
    }
    if (typeof photo.decode==='function') photo.decode().then(commit,commit)
    else commit()
  }
  photo.src=source
  save()
}
function prepareScene(scene) {
  if (session.scene===scene) return
  session.scene=scene
  const kind=session.kind
  const lesson=lessons[kind]
  const target=byId('scene')
  target.style.removeProperty('opacity')
  target.className='message'
  if (scene==='ready') {
    target.className='intro'
    let instructions=lesson.intro
    if (kind==='eye') instructions=!prefs.guided?'看向 6 米外，让眼睛休息 20 秒':prefs.sound?'看向 6 米外，音调升高时吸气，降低时呼气':'看向 6 米外，两轮轻吸慢呼'
    target.innerHTML=`<div class="lessonMark">${icon(kind)}${kind==='eye'?'20 秒':`${lesson.desc} · ${durationFor(kind)} 秒`}</div>
      <h1>${lesson.name}</h1><p>${instructions}</p>
      <div class="countIn"><svg viewBox="0 0 100 100" fill="none" stroke="currentColor" aria-hidden="true">
        <circle cx="50" cy="50" r="46" opacity=".17"/><circle id="readyArc" cx="50" cy="50" r="46" pathLength="100" stroke-width="2.6" stroke-dasharray="100" stroke-linecap="round" transform="rotate(-90 50 50)"/></svg>
        <div class="big" id="ready"></div></div>`
  } else if (scene==='rest') {
    document.body.classList.remove(kind)
    document.body.classList.add('rest')
    app.dataset.kind='rest'
    syncModeWidth()
    session.alternate=null
    byId('breakLeft').hidden=true
    const head=app.querySelector('header')
    if (head && !byId('restDoneBadge')) head.insertAdjacentHTML('beforeend',`<span id="restDoneBadge">· ${lesson.name}已完成</span>`)
    byId('paused').querySelector('button').innerHTML=`${icon('play')}继续休息`
    target.style.removeProperty('--accent')
    target.className='message resting'
    target.innerHTML=`<div class="lessonMark"><svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="10"/><path d="m7.5 12 3 3 6-6"/></svg>${lesson.name}已完成</div>
      <h1>自由休息</h1><div id="restClock" role="timer" aria-label="剩余休息时间"></div>
      <p>慢下来，享受这段间奏</p>`
    app.insertAdjacentHTML('afterbegin',valley)
    if (!byId('sceneryPlaque')) {
      app.insertAdjacentHTML('beforeend',`<aside class="rest-plaque" id="sceneryPlaque" data-act="sceneryDetail" data-verified="false" hidden aria-label="壁纸地点信息，点击查看详情"><h2 class="rest-place" id="sceneryTitle"></h2><div class="rest-region"><svg class="rest-pin" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 21s7-5.6 7-11a7 7 0 1 0-14 0c0 5.4 7 11 7 11Z"/><circle cx="12" cy="10" r="2.5"/></svg><span id="sceneryRegionText"></span><span class="rest-coords" id="sceneryCoords" hidden></span></div><div class="rest-facts" id="sceneryFacts" hidden></div><p class="rest-intro" id="sceneryIntro"></p><div class="rest-meta-row"><button type="button" class="rest-explore" data-act="sceneryDetail">查看地点详情与跳转 ↗</button><div class="rest-credit" id="sceneryCredit"></div></div></aside><section class="scenery-sheet" id="scenerySheet" role="dialog" aria-label="地点详情" hidden><div class="sheet-head"><div><h2 class="sheet-title" id="sheetTitle"></h2><div class="sheet-region"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 21s7-5.6 7-11a7 7 0 1 0-14 0c0 5.4 7 11 7 11Z"/><circle cx="12" cy="10" r="2.5"/></svg><span id="sheetRegionText"></span></div></div><button type="button" class="sheet-close" data-act="closeScenerySheet" aria-label="关闭地点详情">✕</button></div><div class="sheet-facts" id="sheetFacts"></div><p class="sheet-detail" id="sheetDetail"></p><div class="sheet-credit" id="sheetCredit"></div><div class="sheet-actions"><button type="button" class="sheet-btn primary" id="sheetWikiBtn" data-act="openSceneryWiki">维基百科 · 深入了解 ↗</button><button type="button" class="sheet-btn" id="sheetMapBtn" data-act="openSceneryMap">Apple 地图 ↗</button><button type="button" class="sheet-btn" id="sheetSourceBtn" data-act="openScenerySource">查看原图 ↗</button></div><div class="sheet-queue-note" id="sheetQueueNote" hidden></div></section>`)
    }
    const secondSnooze=breakSnoozeSecond()
    app.querySelector('footer').innerHTML=`<div class="escHint" id="escHint" role="status" hidden>再按一次 Esc 退出</div><div class="actions"><button data-act="skip">${icon('skip')}<span id="skipLabel">提前结束休息</span></button><button data-act="later1" ${held!==null?'hidden':''}>+1 分</button><button data-act="later" ${held!==null?'hidden':''}>+${secondSnooze} 分</button><span id="toggle">${button('pause','pause','暂停')}</span><span id="speaker">${soundButton()}</span></div><p><kbd>空格</kbd> <span id="keyPause">暂停</span>　<kbd>M</kbd> <span id="keySound">${prefs.sound?'静音':'开声'}</span>　<kbd>→</kbd> 换图　<kbd>Esc</kbd> ${prefs.exitGuard?'双击退出':'退出'}</p>`
    app.querySelector('footer .actions').insertAdjacentHTML('beforeend',button('scenery','scenery','换一张风景'))
  } else if (kind==='eye') {
    target.className='message horizon'
    target.innerHTML=`<h1>看向远方</h1><p id="eyetip"></p><div class="breathDial"><div id="breathRing"></div>
      <div id="far" class="big"></div><div id="breath"></div></div>`
  } else {
    target.className='training'
    const segments=kind==='foot'?footSections().map((section,index,sequence)=>{
      const begin=index?section.start/1000:0
      const end=sequence[index+1]?sequence[index+1].start/1000:lesson.duration
      return (end-begin)*100/prefs.speed
    }):lesson.hold?Array(lesson.count).fill(lesson.cycle):[25,5,25]
    const guide=kind==='foot'?'<div class="pedals"><span id="pedal0">L　左脚</span><span id="pedal1">R　右脚</span></div>':`<p class="guide">${lesson.hold?'动作轻柔，自然呼吸，不适就停':'放松臀腿，不要屏气，不适就停'}</p>`
    target.innerHTML=`<div class="row"><span>${lesson.name}</span><span id="caption"></span><span id="left"></span></div><div class="segments">${segments.map(length=>`<span style="flex:${length}"><i></i></span>`).join('')}</div><div class="digits" id="score"></div><h1 id="move"></h1><p class="sub" id="instruction"></p>${lesson.hold?stretchDemo(kind):track(kind==='lift')}${guide}`
  }
}
function waitForReturn(ring=true) {
  prepareScene('rest')
  if (!session.photo) changeLandscape()
  session.scene='waiting'
  cancelAnimationFrame(frame)
  silence()
  if (ring && prefs.sound) ringTrainingBell()
  document.body.classList.remove('stopped')
  document.body.classList.add('waiting')
  document.title='间奏 · 休息结束'
  byId('paused').hidden=true
  byId('scene').innerHTML='<div role="status"><h1>休息结束</h1><p>点击空白处或按任意键返回</p></div>'
  session.returnInput=new AbortController()
  for (const type of ['pointerdown','wheel','keydown','click']) {
    document.addEventListener(type,returnFromRest,{capture:true,passive:false,signal:session.returnInput.signal})
  }
  send('awaitInput')
  const sheet=byId('scenerySheet')
  if (sheet && !sheet.hidden) {
    syncScenerySheet(sheet.dataset.photo || byId('sceneryPlaque')?.dataset.photo || '')
    if (bridge) send('waitingInspect',{open:true})
  } else {
    syncDeferredUI()
  }
}
function returnFromRest(event) {
  if (session?.scene!=='waiting' || event?.isTrusted===false) return
  const sheet=byId('scenerySheet')
  const sheetOpen=!!(sheet && !sheet.hidden)
  if (event) {
    const target=event.target instanceof Element?event.target:null
    if (target?.closest('#scenerySheet,#sceneryPlaque')) return
    if (event.type==='click' && performance.now()-(session.sheetClosedAt || 0)<300) {
      event.preventDefault()
      event.stopImmediatePropagation()
      return
    }
    if (sheetOpen) {
      if (event.type==='keydown' && event.code!=='Escape') return
      event.preventDefault()
      event.stopImmediatePropagation()
      closeScenerySheet()
      return
    }
  }
  event?.preventDefault()
  event?.stopImmediatePropagation()
  if (pauseReason==='sleep' || (event && performance.now()<session.inputAfter)) return
  finish('done')
}
function render() {
  if (session.scene==='waiting' || pauseReason==='sleep') return
  const seconds=elapsedSeconds()
  const kind=session.kind
  const duration=durationFor(kind)
  const elapsed=Math.max(0,seconds-3)
  const remainingBreak=session.limit-seconds
  if (elapsed>=duration) completeLesson()
  if (remainingBreak<=0) return waitForReturn()
  scheduleMusic(seconds)
  const left=Math.ceil(remainingBreak)
  if (session.last!==left) {
    session.last=left
    byId('wall').textContent=new Date().toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit',hour12:false})
    byId('breakLeft').textContent=`休息剩余 ${clock(left)}`
    if (session.alternate && remainingBreak<durationFor(session.alternate)+3) {
      const swap=app.querySelector('[data-act=swap]')
      swap.disabled=true
      swap.title='剩余时间不足以完成下一项训练'
    }
    send('tick',{left,paused:session.paused!==null})
  }
  if (seconds<3) {
    prepareScene('ready')
    const count=Math.ceil(3-seconds)
    if (phase(-count)) {
      byId('ready').textContent=count
    }
    const portion=reducedMotion.matches?count/3:1-seconds/3
    byId('readyArc').setAttribute('stroke-dashoffset',100*(1-portion))
    if (!reducedMotion.matches) {
      const impact=Math.max(0,1-seconds%1*3)**3
      byId('ready').style.transform=`scale(${1+.16*impact})`
      byId('scene').style.opacity=Math.min(1,(3-seconds)*5)
    } else {
      byId('ready').style.transform='none'
      byId('scene').style.opacity=1
    }
  } else if (elapsed>=duration) {
    prepareScene('rest')
    if (session.restSecond!==left) {
      session.restSecond=left
      const period=landscapePeriod()
      if (session.landscapePeriod!==period) changeLandscape(period)
      byId('restClock').textContent=clock(left)
      if (left<=3) byId('scene').querySelector('p').textContent='准备好了，继续出发'
    }
  } else {
    prepareScene('active')
    if (kind==='eye') {
      drawEye(elapsed)
    } else {
      byId('left').textContent=clock(Math.ceil(duration-elapsed))
      const position=reducedMotion.matches?Math.floor(elapsed):elapsed
      let passed=0
      for (const segment of app.querySelectorAll('.segments i')) {
        const length=Number(segment.parentElement.style.flexGrow)
        segment.style.width=`${Math.min(1,Math.max(0,(position-passed)/length))*100}%`
        passed+=length
      }
      if (kind==='foot') drawFeet(elapsed*prefs.speed/100)
      else if (lessons[kind].hold) drawStretch(kind,elapsed)
      else drawLift(elapsed)
    }
  }
}
function pauseView(interrupted=false) {
  const stopped=session.paused!==null
  byId('paused').hidden=!stopped
  document.body.classList.toggle('stopped',stopped)
  byId('toggle').innerHTML=stopped?button('pause','play','继续'):button('pause','pause','暂停')
  byId('keyPause').textContent=stopped?'继续':'暂停'
  if (stopped) {
    const position=session.completed?'自由休息':lessons[session.kind].name
    byId('paused').querySelector('h1').textContent=interrupted?'休息已中断':'已暂停'
    byId('position').textContent=`${position} · 休息剩余 ${clock(Math.ceil(session.limit-elapsedSeconds()))}`
  }
}
function pause() {
  if (!session || session.scene==='waiting') return
  if (session.paused===null) {
    session.paused=performance.now()
    silence()
  }
  else {
    session.start+=performance.now()-session.paused
    session.lastFrame=performance.now()
    session.paused=null
  }
  session.last=-1
  render()
  if (session.scene==='waiting') return
  pauseView()
}
let pendingUnlockHome=false
let unlockFallbackTimer=0
let enterClassTimer=0
function finalizeUnlock() {
  clearTimeout(unlockFallbackTimer)
  unlockFallbackTimer=0
  if (!pendingUnlockHome) return
  pendingUnlockHome=false
  if (session) return
  document.body.className=''
  delete app.dataset.kind
  delete app.dataset.topTone
  app.style.removeProperty('--r-tr-scrim')
  app.style.removeProperty('--r-bl-scrim')
  home()
}
function finish(result,delayMinutes=prefs.snooze) {
  const wasLocked=!!session
  const wasCompact=session?.compact===true
  const previous=session?.previous
  const completed=session?.completed
  const adHoc=session?.adHoc===true
  const shouldOpenDeferred=!pausedAt && !presenting && (result==='done' || result==='skip')
  const deferredUrls=shouldOpenDeferred && session?.deferredLinks?.length?[...session.deferredLinks]:[]
  clearTimeout(session?.escTimer)
  clearTimeout(enterClassTimer)
  enterClassTimer=0
  session?.returnInput?.abort()
  cancelAnimationFrame(frame)
  silence()
  session=null
  modal.close()
  const resume=result==='skip' && !completed && (adHoc?previous>0:previous>prefs.notice*1000)
  const delay=Number.isInteger(delayMinutes) && delayMinutes>=1 && delayMinutes<=60 ? delayMinutes : prefs.snooze
  if (result==='later') scheduleFocus(delay*60000,focusedTime(previous))
  else if (resume) deadline=timerNow()+previous
  else if (held===null) scheduleFocus()
  if (wasLocked && window.nativeExitTransition) {
    pendingUnlockHome=true
    document.body.classList.remove('entering')
    document.body.classList.add('exiting')
    send('unlock',{animated:true,compact:wasCompact,reason:result,openingExternal:deferredUrls.length>0})
    if (deferredUrls.length) send('openExternal',{url:deferredUrls[0],urls:deferredUrls,exitRest:false})
    notify()
    clearTimeout(unlockFallbackTimer)
    unlockFallbackTimer=setTimeout(finalizeUnlock,650)
    return
  }
  pendingUnlockHome=false
  clearTimeout(unlockFallbackTimer)
  unlockFallbackTimer=0
  document.body.className=''
  delete app.dataset.kind
  delete app.dataset.topTone
  app.style.removeProperty('--r-tr-scrim')
  app.style.removeProperty('--r-bl-scrim')
  home()
  if (wasLocked) send('unlock',{animated:true,compact:wasCompact,reason:result,openingExternal:deferredUrls.length>0})
  if (deferredUrls.length) {
    if (bridge) send('openExternal',{url:deferredUrls[0],urls:deferredUrls,exitRest:false})
    else for (const url of deferredUrls) window.open(url,'_blank','noopener,noreferrer')
  }
  notify()
}
function startImmediateBreak() {
  flowDeferred=false
  if (session || pausedAt || presenting) return
  if (warning && restartAfterNotice) {scheduleFocus();home();notify();return}
  start(next())
}
function deferFocus(minutes) {
  if (session || pausedAt || presenting || outside || held!==null) return
  const delay=Number.isInteger(minutes) && minutes>=1 && minutes<=60 ? minutes : prefs.snooze
  const left=deadline-timerNow()
  if (left>0 && left<=prefs.notice*1000) return declineNotice(deadline,delay)
  const add=delay*60000
  deadline=Math.max(timerNow(),deadline)+add
  focusSpan=(focusSpan ?? interval())+add
  flowDeferred=false
  home();notify()
}
function startAdHocBreak(minutes) {
  if (session || pausedAt || presenting) return
  const mins=Number.isInteger(minutes) && minutes>=1 && minutes<=60 ? minutes : 5
  flowDeferred=false
  start(next(),false,mins*60,true)
}
function declineNotice(expectedDeadline,delayMinutes=prefs.snooze) {
  if (session || pausedAt || presenting || outside || held!==null || expectedDeadline!==deadline) return
  const left=deadline-timerNow()
  if (left<=0 || left>prefs.notice*1000) return
  const delay=Number.isInteger(delayMinutes) && delayMinutes>=1 && delayMinutes<=60 ? delayMinutes : prefs.snooze
  scheduleFocus(delay*60000,focusedTime(left),restartAfterNotice)
  home();notify()
}
function skipNotice(expectedDeadline) {
  if (session || pausedAt || presenting || outside || held!==null || restartAfterNotice || expectedDeadline!==deadline) return
  const left=deadline-timerNow()
  if (left<=0 || left>prefs.notice*1000) return
  scheduleFocus()
  home();notify()
}
function startNoticeBreak(expectedDeadline) {
  if (session || pausedAt || presenting || outside || held!==null || expectedDeadline!==deadline) return
  const left=deadline-timerNow()
  if (left<=0 || left>prefs.notice*1000) return
  if (restartAfterNotice) {scheduleFocus();home();notify()}
  else start(next())
}
function act(action,control) {
  if (session && pauseReason==='sleep') return
  if (session?.scene==='waiting') {
    if (action==='skip') returnFromRest()
    else if (action==='sceneryDetail') openScenerySheet()
    else if (action==='closeScenerySheet') closeScenerySheet()
    else if (action==='openSceneryWiki') openSceneryExternal('wikiUrl')
    else if (action==='openSceneryMap') openSceneryExternal('mapUrl')
    else if (action==='openScenerySource') openSceneryExternal('sourceUrl')
    return
  }
  if (action==='sound') {
    prefs.sound=!prefs.sound
    save()
    if (!prefs.sound) {silence();fadeBus(bellBus)}
    else if (!session) ringTrainingBell()
    else audioReady()
    if (session) {
      byId('speaker').innerHTML=soundButton()
      byId('keySound').textContent=prefs.sound?'静音':'开声'
    }
    else home()
    return
  }
  if (action==='later' && !session) return declineNotice(deadline)
  if (action==='later1' && session) return finish('later',1)
  if (action==='later' && session) return finish('later',breakSnoozeSecond())
  if (action==='skip') return finish('skip')
  if (session) {
    if (action==='scenery' && session.scene==='rest') changeLandscape()
    if (action==='sceneryDetail' && (session.scene==='rest' || session.scene==='waiting')) openScenerySheet()
    if (action==='closeScenerySheet') closeScenerySheet()
    if (action==='openSceneryWiki') openSceneryExternal('wikiUrl')
    if (action==='openSceneryMap') openSceneryExternal('mapUrl')
    if (action==='openScenerySource') openSceneryExternal('sourceUrl')
    if (action==='windowMode' && bridge) {
      closeScenerySheet()
      session.compact=!session.compact
      showWindowMode()
      send('windowMode',{compact:session.compact})
    }
    if (action==='resume' && session.paused!==null) pause()
    if (action==='pause') pause()
    if (action==='swap' && session.alternate) start(session.alternate,true)
    return
  }
  if (action==='start') {
    if (warning && restartAfterNotice) return startNoticeBreak(deadline)
    return start(next())
  }
  else if (action==='skipNotice') return skipNotice(deadline)
  else if (action==='ignoreActivity') return ignoreActivity()
  else if (action==='meeting') doNotDisturb()
  else if (/^quiet(15|30|60|120|0)$/.test(action)) {
    const minutes=Number(action.slice(5))
    held=held??Math.max(0,deadline-timerNow())
    quiet=true
    meetingUntil=minutes?Date.now()+minutes*60000:0
    modal.close();home();notify()
  }
  else if (Object.hasOwn(lessons,action)) start(action)
  else if (action==='reminders') reminders()
  else if (action==='addReminder') addReminderRow()
  else if (action==='quickReminder') {
    addReminderRow({text:control.dataset.qtext,minutes:Number(control.dataset.qmin) || 40,enabled:true,due:timerNow()+(Number(control.dataset.qmin) || 40)*60000})
    const last=byId('reminderRows')?.lastElementChild
    if (last) playGlyphContainer(last.querySelector('.reminderGlyph'),resolveReminderIcon(control.dataset.qtext),'hover')
  }
  else if (action==='removeReminder') {
    control.closest('.reminderRow').remove()
    modal.querySelector('.addReminder').hidden=false
    syncReminderPresets()
    byId('about').textContent=''
  }
  else if (action==='previewReminder') {
    const row=control.closest('.reminderRow')
    const item=readReminder(row)
    if (item) {
      const iconKind=resolveReminderIcon(item.text)
      playGlyphContainer(row.querySelector('.reminderGlyph'),iconKind,'toast')
      showReminder(item.text,item.minutes,true,iconKind)
    }
  }
  else if (action==='saveReminders') saveReminders()
  else if (action==='settings') settings()
  else if (action==='help') help()
  else if (action==='updates') showUpdates()
  else if (action==='installUpdate' && updateState?.phase==='ready' && updateState.automatic) send('closePanel')
  else if (action==='checkUpdates' && !updateState?.checking && !(updateState?.blockedUntil>Date.now())) send('checkUpdates')
  else if (action==='openRelease' && updateState) send('openRelease')
  else if (action==='listen' && byId('sound').checked) playSoundPack(byId('soundPack')?.value || prefs.soundPack,100)
  else if (action.startsWith('tab')) selectTab(action)
  else if (action.startsWith('preset') || action.startsWith('restPreset')) {
    byId(control.parentElement.dataset.field).value=control.textContent
    markDuration()
  }
  else if (action==='history') history()
  else if (action==='clear') clearHistory()
  else if (action==='erase') {prefs.records=[];save();modal.close();home()}
  else if (action==='close') modal.close()
  else if (action==='save') applySettings()
  else if (action==='quit' || action==='closePanel') send(action)
  else if (action==='hold') {
    if (held===null) held=Math.max(0,deadline-timerNow())
    else {
      if (quiet) skipMissedReminders()
      const duration=quiet || !held?Math.max(held,prefs.notice*1000):held
      scheduleFocus(duration,focusedTime(),restartAfterNotice)
      held=null;meetingUntil=0;quiet=false
    }
    home()
    notify()
  }
}
function tick(nativeWake=false) {
  if (session || presenting || pendingUnlockHome) return
  if (modal.open) updateFocusHint()
  if (outside===working()) {
    outside=!outside
    if (!outside) skipMissedReminders()
    if (held===null) scheduleFocus()
    home();notify()
  }
  if (meetingUntil && Date.now()>=meetingUntil) {act('hold');return}
  if (pausedAt || outside) return
  if (day()!==displayedDay) home()
  if (bridge?nativeWake:!document.hidden) checkReminders()
  if (held!==null) return
  const left=remaining()
  if (left===0) {
    if (modal.open || (!bridge && document.hidden)) {pending=true;return}
    if (!restartAfterNotice && prefs.flowProtect && flowDeferred) return
    if (!bridge || nativeWake) {
      if (restartAfterNotice) {scheduleFocus();home();notify()}
      else start(next())
    }
    return
  }
  if (warning!==(left<=prefs.notice)) home()
  showTime()
}
function animate() {
  if (!session || session.scene==='waiting' || pauseReason==='sleep') return
  const now=performance.now()
  if (session.paused===null) {
    if (!session.completed && session.lastFrame!=null && now-session.lastFrame>2500) {
      session.paused=session.lastFrame
      silence()
      session.last=-1
    }
    render()
    if (session.scene==='waiting') return
    if (session?.paused!=null) pauseView(true)
  }
  if (session) {
    session.lastFrame=now
    frame=requestAnimationFrame(animate)
  }
}
document.addEventListener('click',event=>{
  const control=event.target.closest('[data-act]')
  if (!control) {
    const sheet=byId('scenerySheet')
    if (sheet && !sheet.hidden && !event.target.closest('#scenerySheet')) closeScenerySheet()
    return
  }
  audioReady()
  act(control.dataset.act,control)
})
document.addEventListener('keydown',event=>{
  if (event.repeat || event.altKey || event.metaKey || event.ctrlKey || event.isComposing) return
  if (event.code==='Escape') {
    if (!session && modal.open) return
    event.preventDefault()
    return handleEscape()
  }
  if (!session) return
  const action={Space:'pause',KeyM:'sound',KeyN:'swap',KeyP:bridge?'windowMode':null,ArrowRight:session.scene==='rest'?'scenery':null}[event.code]
  if (action) {event.preventDefault();act(action)}
})
if (!storageIssue) save()
home()
notify()
setInterval(tick,250)
