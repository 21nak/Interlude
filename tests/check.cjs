const path=require('node:path')
const {pathToFileURL}=require('node:url')
const assert=require('node:assert/strict')
const {chromium}=require('playwright')
const scenarios=[]
function scenario(name,run){scenarios.push({name,run})}
scenario('四个时段共 50 张离线 4K 风景，每轮不重复且换轮不连播',async({inspect})=>{
  const result=await inspect(async()=>{
    const files=[]
    for (const [period,count] of Object.entries(landscapeCounts)) {
      const cycle=Array.from({length:count},()=>nextLandscape(period))
      if (cycle.at(-1)===nextLandscape(period)) throw Error(period)
      for (const file of cycle) {
        const photo=new Image()
        photo.src=file
        await photo.decode()
        if (photo.naturalWidth!==3840 || photo.naturalHeight!==2160) throw Error(file)
        files.push(file)
      }
    }
    return [new Set(files).size,Array.from({length:24},(_,hour)=>landscapePeriod(hour))]
  })
  assert.deepEqual(result,[50,[...Array(5).fill('night'),...Array(7).fill('morning'),...Array(5).fill('afternoon'),...Array(3).fill('evening'),...Array(4).fill('night')]])
})
scenario('离线风景跨时段自动切换，换图保留计时，图片缺失保留原背景',async({page,inspect,click,seek})=>{
  await page.emulateMedia({reducedMotion:'reduce'})
  await page.addInitScript(()=>{Date.prototype.getHours=()=>11;Math.random=()=>0})
  await page.reload()
  await inspect(()=>{prefs.sound=false;start('eye')})
  assert.equal(await page.locator('.landscape').count(),0)
  await seek(30)
  await page.waitForSelector('img[src="scenery/morning-01.webp"]')
  const initial=await inspect(()=>[session.start,session.limit,today().length])
  await click('scenery')
  await page.waitForSelector('img[src="scenery/morning-02.webp"]')
  assert.deepEqual(await inspect(()=>[session.start,session.limit,today().length]),initial)
  await click('skip');await page.reload();await click('eye');await seek(30)
  await page.waitForSelector('img[src="scenery/morning-03.webp"]')
  const before=await inspect(()=>{Date.prototype.getHours=()=>12;return session.start})
  await page.waitForSelector('img[src="scenery/afternoon-01.webp"]')
  assert.equal(await inspect(()=>session.start),before)
  await click('skip');await inspect(()=>{nextLandscape=()=>'scenery/missing.webp'})
  await click('eye');await seek(30)
  await page.waitForFunction(()=>session.photo?.complete && !session.photo.naturalWidth)
  assert.equal(await page.locator('.rest .valley').isVisible(),true)
  await click('skip')
})
scenario('自由休息给每块屏幕分配不同的风景，换图、暂停和跨时段都不重置计时',async({page,inspect,click,seek})=>{
  await page.addInitScript(()=>{
    window.scenes=[]
    Date.prototype.getHours=()=>16
    window.webkit={messageHandlers:{interlude:{postMessage:message=>{
      if (message.command==='scenery') scenes.push(message.photos)
    }}}}
  })
  await page.reload()
  await page.emulateMedia({reducedMotion:'reduce'})
  await inspect(()=>{prefs.sound=false;start('eye')})
  assert.equal(await inspect(()=>scenes.length),0)
  await seek(30)
  const snapshot=async(number,period,count)=>{
    await page.waitForFunction(expected=>scenes.length===expected,number)
    const photos=await inspect(()=>scenes.at(-1))
    assert.equal(photos[0],await page.locator('img.landscape').getAttribute('src'))
    assert.equal(new Set(photos).size,50)
    assert.equal(photos.length,50)
    assert.ok(photos.slice(0,count).every(photo=>photo.startsWith(`scenery/${period}-`)))
    return photos
  }
  const first=await snapshot(1,'afternoon',13)
  const start=await inspect(()=>session.start)
  await click('scenery')
  const second=await snapshot(2,'afternoon',13)
  assert.ok(second.every((photo,index)=>photo!==first[index]))
  await inspect(()=>{act('scenery');act('scenery');act('scenery')})
  const latest=await snapshot(3,'afternoon',13)
  assert.ok(latest.every((photo,index)=>photo!==second[index]))
  assert.equal(await inspect(()=>session.start),start)
  await click('pause');await click('windowMode');await click('windowMode')
  assert.equal(await inspect(()=>scenes.length),3)
  await inspect(()=>{Date.prototype.getHours=()=>17})
  await click('pause')
  await snapshot(4,'evening',12)
  await click('skip')
  assert.equal(await inspect(()=>session),null)
})
scenario('Windows 副屏等比铺满，更新倒计时不重新加载图片，失败保留上张',async({page,inspect})=>{
  await page.setViewportSize({width:720,height:1280})
  await page.emulateMedia({reducedMotion:'reduce'})
  await page.addInitScript(()=>{
    window.chrome ??= {}
    window.chrome.webview=new EventTarget()
    window.sync=data=>chrome.webview.dispatchEvent(new MessageEvent('message',{data}))
  })
  await page.goto(pathToFileURL(path.resolve(__dirname,'../src/web/backdrop.html')).href)
  await inspect(()=>sync({photo:'scenery/night-03.webp',counter:'间奏 · 04:00'}))
  await page.waitForSelector('img[src="scenery/night-03.webp"]')
  assert.deepEqual(await inspect(()=>{
    const image=document.querySelector('img')
    window.original=image
    return [image.width,image.height,getComputedStyle(image).objectFit]
  }),[720,1280,'cover'])
  await inspect(()=>sync({photo:'scenery/night-03.webp',counter:'已暂停'}))
  assert.equal(await page.locator('main').textContent(),'已暂停')
  assert.equal(await inspect(()=>original===document.querySelector('img')),true)
  const failure=page.waitForEvent('requestfailed',request=>request.url().endsWith('/night-99.webp'))
  await inspect(()=>sync({photo:'scenery/night-99.webp',counter:'间奏 · 03:59'}))
  await failure
  assert.equal(await inspect(()=>original.isConnected),true)
  await inspect(()=>{
    sync({photo:'scenery/night-06.webp',counter:'间奏 · 03:58'})
    sync({photo:'scenery/night-07.webp',counter:'间奏 · 03:58'})
  })
  await page.waitForSelector('img[src="scenery/night-07.webp"]')
  assert.equal(await page.locator('img').count(),1)
})
scenario('右下角小窗默认关闭，设置可取消并保存，临时切换不改下一轮',async({page,inspect,click,seek})=>{
  assert.equal(await page.locator('[data-act=windowMode]').count(),0)
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:message=>events.push(message)}}}
  })
  await page.reload()
  assert.equal(await inspect(()=>prefs.compact),false)
  await click('settings');await click('tabLessons');await page.check('#compact');await click('close')
  await click('foot');await seek(22);await click('pause')
  assert.deepEqual(await inspect(()=>events.find(event=>event.command==='lock')),{command:'lock',compact:false})
  const state=await inspect(()=>[session.start,session.limit,session.paused,session.phase,byId('score').textContent])
  await click('windowMode')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'windowMode',compact:true})
  assert.deepEqual(await inspect(()=>[session.start,session.limit,session.paused,session.phase,byId('score').textContent]),state)
  await page.keyboard.press('p');assert.deepEqual(await inspect(()=>events.at(-1)),{command:'windowMode',compact:false})
  await click('resume');await click('windowMode');await click('swap')
  assert.deepEqual(await inspect(()=>[session.compact,prefs.compact,events.filter(event=>event.command==='lock').length]),[true,false,1])
  await click('skip');await click('eye');assert.equal(await inspect(()=>session.compact),false)
  await seek(3.2);await click('skip');await click('settings');await click('tabLessons');await page.check('#compact');await click('save')
  await page.reload();await inspect(()=>{deadline=Date.now()-1;tick(true)})
  assert.deepEqual(await inspect(()=>events.find(event=>event.command==='lock')),{command:'lock',compact:true})
  await seek(26);assert.equal(await inspect(()=>session.completed && session.compact),true)
  await click('windowMode');assert.equal(await inspect(()=>session.completed && !session.compact && prefs.compact),true)
  await seek(301);assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>!session && !document.body.classList.contains('compact')),true)
})
scenario('Windows 小窗五种动作、自由休息和暂停控件不重叠，会议时自动收起',async({page,inspect,click,seek})=>{
  await page.addInitScript(()=>{
    window.events=[];window.chrome ??= {};window.chrome.webview={postMessage:message=>events.push(message)}
  })
  await page.reload();await page.setViewportSize({width:320,height:352})
  await inspect(()=>{prefs.compact=true;prefs.sound=false})
  for (const kind of ['eye','foot','lift','shrug','spread']) {
    await inspect(()=>events.splice(0));await page.evaluate(name=>start(name),kind)
    assert.deepEqual(await inspect(()=>events[0]),{command:'lock',compact:true})
    for (const time of [1,7,110]) {
      await seek(time)
      const fits=await inspect(()=>{
        const scene=byId('scene').getBoundingClientRect()
        const mode=app.querySelector('[data-act=windowMode]').getBoundingClientRect()
        const controls=app.querySelector('footer').getBoundingClientRect()
        return scene.top>=mode.bottom-1 && scene.bottom<=controls.top+1 && mode.right<=innerWidth &&
          [...app.querySelectorAll('footer button:not([hidden])')].every(item=>{
            const box=item.getBoundingClientRect();return box.width>0 && box.left>=0 && box.right<=innerWidth && box.bottom<=innerHeight
          })
      })
      assert.ok(fits,`${kind} at ${time}s`)
    }
    await click('pause');await click('windowMode');await page.keyboard.press('p');await click('resume');await click('skip')
  }
  await inspect(()=>{start('eye');setActivity('meeting')})
  assert.deepEqual(await inspect(()=>[!!session,events.at(-2).command,events.at(-1).deadline]),[false,'unlock',0])
})
scenario('首次启动使用默认专注、休息、训练与喝水提醒',async({page,inspect})=>{
  assert.equal(await page.locator('.panel .title').innerText(),'间奏 · Interlude')
  assert.deepEqual(await inspect(()=>[prefs.minutes,prefs.breakMinutes,next(),prefs.reminders.length,prefs.reminders[0].minutes,prefs.reminders[0].enabled,prefs.detectMeetings,prefs.idleMinutes,today().length]),[25,5,'eye',1,40,true,true,5,0])
})
scenario('重新打开间奏恢复偏好、专注暂停和自定义提醒',async({page,inspect,click})=>{
  await inspect(()=>{
    localStorage.setItem('interlude-v1',JSON.stringify({minutes:37,breakMinutes:6,reminders:[{text:'站起来',minutes:28,enabled:true}],detectMeetings:false,idleMinutes:10}))
    localStorage.setItem('interlude-clock-v1',JSON.stringify({minutes:37,held:123000}))
  })
  await page.reload()
  assert.equal(await page.locator('.panel .title').innerText(),'间奏 · Interlude')
  assert.deepEqual(await inspect(()=>[prefs.minutes,prefs.breakMinutes,remaining(),prefs.reminders[0].text,prefs.detectMeetings,prefs.idleMinutes]),[37,6,123,'站起来',false,10])
  await click('hold');await click('eye')
  assert.equal(await page.title(),'间奏 · 休息中')
})
scenario('损坏的配置不会挡住启动',async({page,inspect})=>{
  await inspect(()=>localStorage.setItem('interlude-v1',JSON.stringify({order:[],cursor:-2,minutes:0,records:[null,{kind:'nothing'}]})))
  await page.reload()
  assert.deepEqual(await inspect(()=>[next(),remaining(),today().length]),['eye',1500,0])
  await inspect(()=>localStorage.setItem('interlude-v1','{'))
  await page.reload()
  assert.equal(await page.locator('.option').count(),5)
})
scenario('跨日保留近七天的完整训练',async({inspect,click,page})=>{
  await inspect(()=>{prefs.records=[1,9].map(days=>({end:Date.now()-days*86400000,kind:'eye'}));start('eye');session.start-=25001;render()})
  await page.reload()
  assert.deepEqual(await inspect(()=>[today().length,prefs.records.length]),[1,2])
  await click('history')
  assert.match(await page.locator('dialog').innerText(),/40 秒/)
})
scenario('取消清除、确认删除与关闭记录',async({inspect,click,page})=>{
  await inspect(()=>{start('eye');session.start-=300001;render()})
  await page.keyboard.press('Enter')
  await click('history');await page.uncheck('#logging');await click('clear');await click('close')
  assert.equal(await inspect(()=>today().length),1)
  await click('history');await click('clear');await click('erase');await page.reload()
  await inspect(()=>{start('eye');session.start-=300001;render()})
  assert.deepEqual(await inspect(()=>[prefs.log,today().length]),[false,0])
})
scenario('重开后恢复专注和手动暂停，过期不补锁',async({page,inspect,click})=>{
  await inspect(()=>{deadline=Date.now()+378000;notify()});await page.reload()
  assert.equal(await inspect(()=>remaining()),378)
  await click('hold');await page.reload();assert.equal(await inspect(()=>held!==null),true)
  await inspect(()=>{held=null;deadline=Date.now()-1000;notify()});await page.reload()
  assert.equal(await inspect(()=>!session && remaining()>1495),true)
})
scenario('试练退出保留专注，暂停时推迟不擅自开始',async({inspect,click,page,seek})=>{
  await inspect(()=>{deadline=Date.now()+488000})
  await click('foot');await page.keyboard.press('Escape');await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>remaining()),488)
  await click('hold');await click('eye');assert.equal(await page.locator('[data-act=later]').isVisible(),false);await seek(3.2);await click('skip')
  assert.equal(await inspect(()=>held!==null && remaining()===488 && today().length===0),true)
})
scenario('会议免打扰跨重启，到时自动继续',async({page,inspect,click})=>{
  await inspect(()=>{deadline=Date.now()+2000});await click('meeting');await click('quiet30');await page.reload()
  assert.equal(await inspect(()=>meetingUntil>Date.now()+1795000 && held!==null),true)
  await inspect(()=>{meetingUntil=Date.now()-1;tick()})
  assert.equal(await inspect(()=>held===null && remaining()>=15 && !session),true)
})
scenario('离席、睡眠、会议交叠只冻结一次，恢复精确到原剩余时间',async({inspect})=>{
  const result=await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    deadline=now+378000
    prefs.reminders[0].due=now+90000
    const snapshots=[]
    for (const reason of ['idle','sleep','idle','meeting','meeting','idle']) {
      setActivity(reason);now+=900000;tick(true);act('start')
      snapshots.push([remaining(),nextReminderTime(),session,byId('time').textContent])
    }
    setActivity('');tick(true)
    const left=[remaining(),nextReminderTime()-now,session]
    now+=5000;setActivity('');tick(true)
    return {snapshots,left,after:remaining()}
  })
  for (const snapshot of result.snapshots) assert.deepEqual(snapshot,[378,0,null,'06:18'])
  assert.deepEqual(result.left,[378,90000,null]);assert.equal(result.after,373)
})
scenario('会议开始立即撤销预告和提醒，恢复时补足收尾缓冲避免瞬间弹窗',async({inspect,page})=>{
  await page.addInitScript(()=>{
    window.signals=[]
    window.webkit={messageHandlers:{interlude:{postMessage:message=>signals.push(message)}}}
  })
  await page.reload()
  const result=await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    deadline=now+6000;tick();setActivity('meeting')
    now+=3600000;tick(true);start('eye')
    const state=[signals.at(-1).deadline,signals.at(-1).reminderAt,warning,remaining(),session,app.querySelector('.work .dim').textContent]
    setActivity('');tick(true)
    return [state,remaining(),warning,signals.at(-1).deadline-now,signals.some(item=>item.command==='lock' || item.command==='reminder')]
  })
  assert.deepEqual(result,[[0,0,false,6,null,'会议中 · 计时已暂停'],17,false,17000,false])
})
scenario('会议结束不解除手动暂停，免打扰到期不越过离席',async({inspect,click})=>{
  await inspect(()=>{deadline=Date.now()+378000})
  await click('hold')
  assert.equal(await inspect(()=>{setActivity('meeting');setActivity('');return held!==null && remaining()===378}),true)
  await click('hold');await click('meeting');await click('quiet15')
  assert.deepEqual(await inspect(()=>{
    setActivity('idle');meetingUntil=Date.now()-1;tick(true)
    const result=[held,quiet,pauseReason,remaining(),nextReminderTime()]
    setActivity('');return [...result,remaining()]
  }),[null,false,'idle',378,0,378])
})
scenario('钉钉、飞书和腾讯会议切换时只更新名称，不重置暂停时间',async({inspect})=>{
  const result=await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    deadline=now+594000;prefs.reminders[0].due=now+83000
    const labels=['钉钉','飞书','腾讯'].map(name=>{
      setActivity('meeting',now,name);now+=1200000;tick(true)
      return [app.querySelector('.work .dim').textContent,remaining(),nextReminderTime()]
    })
    setActivity('idle');now+=600000;setActivity('')
    return [labels,remaining(),nextReminderTime()-now,meetingName]
  })
  assert.deepEqual(result,[['钉钉','飞书','腾讯'].map(name=>[name+'会议中 · 计时已暂停',594,0]),594,83000,''])
})
scenario('投屏和会议一起结束，保留剩余时间而非重新开始整轮',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    deadline=now+317000;setActivity('meeting');projecting(true)
    now+=5400000;projecting(false);tick(true)
    const before=[remaining(),nextReminderTime(),session]
    setActivity('');now+=2000;tick(true)
    return [...before,remaining()]
  }),[317,0,null,315])
})
scenario('自动暂停重开后保留专注和每条提醒的剩余时间',async({page,inspect})=>{
  await inspect(()=>{
    const earlier=Date.now()-3600000
    deadline=earlier+378000;prefs.reminders[0].due=earlier+64000;save();setActivity('meeting',earlier)
  })
  await page.reload()
  assert.deepEqual(await inspect(()=>[remaining(),Math.ceil((nextReminderTime()-Date.now())/1000),pauseReason]),[378,64,''])
})
scenario('会议中新增提醒从恢复时开始，未改动的提醒接着计时',async({page,inspect,click})=>{
  await inspect(()=>{prefs.reminders[0].due=Date.now()+78000;setActivity('meeting')})
  await click('reminders');await click('addReminder')
  await page.locator('[aria-label=提醒内容]').last().fill('站起来')
  await page.locator('[aria-label=提醒间隔]').last().fill('3')
  await click('saveReminders')
  assert.deepEqual(await inspect(()=>{
    const now=Date.now()+3600000
    setActivity('',now)
    return prefs.reminders.map(item=>Math.ceil((item.due-now)/1000))
  }),[78,180])
})
scenario('免打扰面板自动暂停选项即时生效、重启保留，布局无裁切',async({page,inspect,click})=>{
  await page.addInitScript(()=>{
    window.webkit={messageHandlers:{interlude:{postMessage:message=>{if(message.command==='schedule') window.latest=message}}}}
  })
  await page.reload();await click('meeting')
  assert.deepEqual(await inspect(()=>[latest.detectScreenRecording,latest.detectMeetings,latest.detectCamera,latest.detectVideo,latest.idleMinutes,prefs.smartIdleReset]),[true,true,true,true,5,true])
  for (const height of [388,468]) {
    await page.setViewportSize({width:356,height})
    assert.equal(await inspect(()=>modal.scrollHeight<=modal.clientHeight && modal.scrollWidth<=modal.clientWidth),true)
  }
  await page.uncheck('#detectScreenRecording');await page.uncheck('#detectMeetings');await page.uncheck('#detectCamera');await page.uncheck('#detectVideo');await page.uncheck('#smartIdleReset');await page.selectOption('#idleMinutes','0')
  assert.deepEqual(await inspect(()=>[latest.detectScreenRecording,latest.detectMeetings,latest.detectCamera,latest.detectVideo,latest.idleMinutes,prefs.smartIdleReset]),[false,false,false,false,0,false])
  await page.selectOption('#idleMinutes','3');await page.reload();await click('meeting')
  assert.deepEqual(await inspect(()=>[byId('detectScreenRecording').checked,byId('detectMeetings').checked,byId('detectCamera').checked,byId('detectVideo').checked,byId('smartIdleReset').checked,byId('idleMinutes').value,latest.idleMinutes]),[false,false,false,false,false,'3',3])
})
scenario('训练时接通会议撤去遮罩，不误记完成，不丢失试练前的时间',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    prefs.sound=false;deadline=Date.now()+356000;start('foot');setActivity('meeting');tick(true)
    return [session,remaining(),today().length,document.body.className,nextReminderTime()]
  }),[null,356,0,'',0])
})
scenario('任意专注分钟数，越界和空训练不保存',async({page,inspect,click})=>{
  await click('settings');await page.fill('#minutes','0');await click('save')
  assert.equal(await inspect(()=>modal.open && prefs.minutes===25),true)
  await page.fill('#minutes','37');await click('tabLessons')
  for(const kind of ['lift','foot','eye','shrug','spread']) await page.uncheck(`[value=${kind}]`)
  await click('save');assert.equal(await inspect(()=>modal.open),true)
  await page.check('[value=eye]');await click('save');await page.reload()
  assert.deepEqual(await inspect(()=>[prefs.minutes,prefs.order]),[37,['eye']])
})
scenario('工作日跨夜按开始日计算，排除周末',async({inspect,click,page})=>{
  const result=await inspect(()=>{
    const hours={enabled:true,start:'22:00',end:'06:00',weekdays:true}
    return [[4,22],[5,5],[5,6],[5,23],[7,4]].map(([date,hour])=>working(new Date(2026,11,date,hour),hours))
  })
  assert.deepEqual(result,[true,true,false,false,false])
  await click('settings');await click('tabHours');await page.check('#limited');await page.fill('#toHour','09:00');await click('save')
  assert.equal(await inspect(()=>modal.open),true)
})
scenario('正在编辑时不打断，关闭后重新预告',async({inspect,click,page})=>{
  await click('settings');await page.fill('#minutes','47')
  assert.deepEqual(await inspect(()=>{deadline=Date.now()-5;tick(true);return [session,modal.open,byId('minutes').value]}),[null,true,'47'])
  await click('close');await page.waitForFunction(()=>remaining()>14)
  assert.equal(await inspect(()=>prefs.minutes),25)
})
scenario('60 分钟已专注 20 分钟，改成 50 分钟还剩 30 分钟，继续调整保留秒数',async({page,inspect,click})=>{
  await inspect(()=>{
    window.now=Date.now();Date.now=()=>window.now
    prefs.minutes=60;deadline=now+40*60000;home()
  })
  const due=await inspect(()=>prefs.reminders[0].due)
  await click('settings');await page.fill('#minutes','50');await click('save')
  assert.deepEqual(await inspect(()=>[byId('time').textContent,remaining(),warning,session,prefs.reminders[0].due]),['30:00',1800,false,null,due])
  await inspect(()=>{window.now+=37350})
  await click('settings');await click('preset60');await click('save')
  assert.equal(await inspect(()=>deadline-now),40*60000-37350)
  await click('settings');await click('preset25');await click('close')
  assert.equal(await inspect(()=>deadline-now),40*60000-37350)
})
scenario('0.1.0 计时和提醒升级，改时长后仍保持精确进度',async({page,inspect,click})=>{
  await inspect(()=>{
    localStorage.setItem('interlude-v1',JSON.stringify({minutes:60,breakMinutes:8,snooze:3,reminders:[{text:'走一走',enabled:true,minutes:35}]}))
    localStorage.setItem('interlude-clock-v1',JSON.stringify({minutes:60,held:null,deadline:Date.now()+2400000,meetingUntil:0,quiet:false,pausedAt:0}))
  })
  await page.reload();await click('settings');await page.fill('#minutes','50');await click('save')
  assert.deepEqual(await inspect(()=>[remaining(),prefs.breakMinutes,prefs.snooze,prefs.reminders[0].text]),[1800,8,3,'走一走'])
})
scenario('新目标还差几秒时预览会走时，保存不扩充倒计时，到点进入正常休息',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.minutes=60;deadline=now+40*60000+7000;settings();byId('minutes').value=20;markDuration()
    const first=byId('focusHint').textContent
    now+=3000;tick();const second=byId('focusHint').textContent
    applySettings();const preview=[remaining(),warning]
    now+=4000;tick(true)
    return [first,second,...preview,session?.kind]
  }),['还剩 00:07','还剩 00:04',4,true,'eye'])
})
scenario('同一轮可再次拒绝，每次只推迟指定时长，过期操作不打断休息',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    deadline=now+15000;prefs.snooze=1;home();act('later')
    const first=remaining()
    now+=45000;tick();const second=deadline;declineNotice(second)
    const deferred=remaining()
    now+=60000;tick(true);declineNotice(second)
    return [first,deferred,session?.kind]
  }),[60,60,'eye'])
})
scenario('已专注 50 分钟改为 30 分钟，完整预告后直接开始 30 分钟专注，下一次正常休息',async({page,click,inspect})=>{
  await inspect(()=>{
    window.now=Date.now();Date.now=()=>window.now
    prefs.minutes=60;deadline=now+10*60000;home()
  })
  await click('settings');await page.fill('#minutes','30');await page.selectOption('#notice','10');await click('save')
  assert.deepEqual(await inspect(()=>[warning,remaining(),session]),[true,10,null])
  assert.match(await page.locator('.work .dim').innerText(),/专注/)
  assert.deepEqual(await inspect(()=>{
    window.now+=9999;tick(true)
    const before=[remaining(),session]
    window.now+=1;tick(true)
    return [...before,remaining(),warning,session,today().length,next()]
  }),[1,null,1800,false,null,0,'eye'])
  assert.equal(await inspect(()=>{window.now+=1800000;tick(true);return session?.kind}),'eye')
})
scenario('刚好达到目标时预告，预告期间改长可继续原进度',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.minutes=60;deadline=now+40*60000
    settings();byId('minutes').value=20;applySettings()
    const before=[warning,remaining()]
    now+=5000;settings();byId('minutes').value=45;applySettings()
    return [...before,warning,remaining(),session]
  }),[true,15,false,1495,null])
})
scenario('手动暂停和会中改时长只计算实际专注，恢复补足缓冲后开始超时预告',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.minutes=60;deadline=now+40*60000;act('hold');now+=3600000
    settings();byId('minutes').value=50;applySettings()
    const manual=[held,remaining(),warning]
    act('hold');setActivity('meeting');now+=3600000
    settings();byId('minutes').value=15;applySettings()
    const meeting=[remaining(),warning,session]
    now+=3600000;setActivity('')
    const buffered=[remaining(),warning]
    now+=2000;tick(true)
    const notice=[remaining(),warning]
    now+=15000;tick(true)
    return [...manual,...meeting,...buffered,...notice,remaining(),session]
  }),[1800000,1800,false,15,false,null,17,false,15,true,900,null])
})
scenario('拒绝时长可填 1–60 分钟，越界不保存，预告可拒绝且不重置提醒',async({page,inspect,click})=>{
  await click('settings')
  for(const invalid of ['0','61','1.5','']) {
    await page.fill('#snooze',invalid);await click('save')
    assert.equal(await inspect(()=>modal.open && prefs.snooze===5),true)
  }
  await page.fill('#snooze','7');await click('save');await page.reload()
  const due=await inspect(()=>{deadline=Date.now()+12000;tick();return prefs.reminders[0].due})
  assert.match(await page.locator('[data-act=later]').innerText(),/拒绝.*7/)
  await click('later')
  assert.deepEqual(await inspect(()=>[remaining(),prefs.snooze,warning,session,prefs.reminders[0].due]),[420,7,false,null,due])
})
scenario('原生拒绝不关闭编辑框，旧预告重复点击无效，推迟后调整仍保留已专注时间',async({inspect})=>{
  assert.deepEqual(await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.minutes=60;deadline=now+10000;home();settings();byId('minutes').value=70
    const original=deadline
    declineNotice(original);now+=10000;declineNotice(original)
    const deferred=[remaining(),modal.open,byId('minutes').value]
    applySettings()
    return [...deferred,remaining(),session]
  }),[290,true,'70',600,null])
})
scenario('超时预告拒绝后仍按新目标开始专注，重启不丢失计划',async({inspect,page})=>{
  await inspect(()=>{
    prefs.minutes=60;deadline=Date.now()+600000
    settings();byId('minutes').value=30;applySettings();act('later')
  })
  await page.reload()
  assert.equal(await inspect(()=>remaining()),300)
  assert.deepEqual(await inspect(()=>{deadline=Date.now()-1;tick(true);return [remaining(),session,today().length]}),[1800,null,0])
})
scenario('面板与训练页都按设定时间推迟',async({page,inspect,click})=>{
  await click('settings');await page.selectOption('#notice','30');await page.fill('#snooze','10');await click('save')
  await inspect(()=>{deadline=Date.now()+25000;tick()});await click('later')
  assert.equal(await inspect(()=>remaining()),600)
  await click('eye');await click('later');assert.equal(await inspect(()=>remaining()),600)
})
scenario('试听、节拍、恢复和结束音直接跟随系统，不受额外配置影响',async({page,inspect,click,seek})=>{
  await inspect(()=>localStorage.setItem('interlude-v1',JSON.stringify({...prefs,volume:10,reminderVolume:25})))
  await page.reload()
  assert.deepEqual(await inspect(()=>[Object.hasOwn(prefs,'volume'),prefs.reminderVolume]),[false,25])
  await click('settings');await click('tabLessons')
  assert.equal(await page.locator('#volume').count(),0)
  assert.match(await page.locator('#tabLessons').innerText(),/跟随系统音量/)
  await click('listen');assert.equal(await inspect(()=>bellBus.gain.value),1)
  await click('save');await click('foot')
  await page.waitForFunction(()=>session.bus?.gain.value===1)
  await click('sound');assert.equal(await inspect(()=>session.bus),null)
  await click('sound');await page.waitForFunction(()=>session.bus?.gain.value===1)
  await seek(301);assert.equal(await inspect(()=>bellBus.gain.value),1)
})
scenario('重新打开后保留训练静音，不影响自定义提醒',async({page,inspect,click,seek})=>{
  await inspect(()=>localStorage.setItem('interlude-v1',JSON.stringify({...prefs,sound:false,volume:75})))
  await page.reload();await click('eye');await seek(4)
  assert.equal(await inspect(()=>!prefs.sound && !session.bus && prefs.reminderSound),true)
  await seek(301);assert.equal(await inspect(()=>!bellBus),true)
})
scenario('五种训练跟随系统，准备、动作和结束音都有足够响度且无削波',async({inspect})=>{
  const readings=await inspect(async()=>{
    const samples=[]
    const rate=48000
    for (const kind of Object.keys(lessons)) {
      for (const speed of kind==='foot'?choices.speed:[100]) {
        prefs.speed=speed
        const end=durationFor(kind)+3
        const context=new OfflineAudioContext(2,(end+2)*rate,rate)
        const bus=trainingBus(context)
        for (const event of soundtrack(kind)) playNote(context,bus,event,event.at)
        const buffer=await context.startRendering()
        const left=buffer.getChannelData(0),right=buffer.getChannelData(1)
        let peak=0
        for (let frame=0;frame<left.length;frame++) peak=Math.max(peak,Math.abs(left[frame]),Math.abs(right[frame]))
        const energy=at=>{
          const start=Math.round(at*rate)
          let total=0
          for (let frame=start;frame<start+rate/5;frame++) total+=left[frame]**2+right[frame]**2
          return Math.sqrt(total/(2*rate/5))
        }
        const cues=kind==='foot'?footBeats().map(beat=>3+beat.time*100/speed):kind==='eye'?[3,4,7,13,14,17]:kind==='lift'?[3,6]:[3,5,5+lessons[kind].hold]
        samples.push({kind,speed,peak,ready:energy(kind==='lift'?0:.04),quietest:Math.min(...cues.map(energy)),finish:energy(end)})
      }
    }
    return samples
  })
  for (const sample of readings) {
    const detail=JSON.stringify(sample)
    assert.ok(sample.peak<.86,detail)
    assert.ok(sample.ready>.085 && sample.quietest>.07 && sample.finish>.14,detail)
  }
})
scenario('慢速档逐拍对齐声音、示范与累计时间',async({page,click,inspect,seek})=>{
  await click('settings');await click('tabTempo');await page.selectOption('#speed','75');await click('save');await click('foot')
  assert.equal(await inspect(()=>beats.every(beat=>session.music.some(note=>note.pitch===184 && Math.abs(note.at-3-beat.time/.75)<.0001))),true)
  await seek(78.7);assert.match(await page.locator('#score').innerText(),/100/)
  await seek(81.1);assert.equal(await inspect(()=>today()[0].duration),76)
  assert.deepEqual(await inspect(()=>[60,100].map(speed=>{prefs.speed=speed;return durationFor('foot')})),[95,57])
})
scenario('安静远眺不催呼吸，20 秒后才响铃',async({page,click,inspect,seek})=>{
  await click('settings');await click('tabTempo');await page.uncheck('#guided');await click('save');await page.reload()
  await click('eye');await seek(8)
  assert.equal(await page.locator('#breath').innerText(),'自然呼吸')
  assert.equal(await inspect(()=>Math.min(...session.music.map(item=>item.at))),23)
  await click('sound');assert.equal(await inspect(()=>session.bus),null)
})
scenario('锁屏直接换练，只有完整一项计入记录',async({click,inspect,seek})=>{
  await click('eye');await seek(8);await click('swap')
  assert.deepEqual(await inspect(()=>[session.kind,session.scene,today().length]),['foot','ready',0])
  await seek(62.2);assert.deepEqual(await inspect(()=>[today().length,today()[0].kind,next()]),[1,'foot','lift'])
})
scenario('小屏全键盘暂停、换练、静音与退出',async({page,click,inspect})=>{
  await page.setViewportSize({width:320,height:640});await click('eye')
  assert.equal(await inspect(()=>[...app.querySelectorAll('footer button')].every(control=>{const box=control.getBoundingClientRect();return box.left>=0 && box.right<=innerWidth})),true)
  await page.keyboard.press('Space');assert.equal(await inspect(()=>session.paused!==null),true)
  await page.keyboard.press('n');await page.keyboard.press('m')
  assert.deepEqual(await inspect(()=>[session.kind,prefs.sound]),['foot',false])
  await page.keyboard.press('Escape');await page.keyboard.press('Escape');assert.equal(await inspect(()=>session),null)
})
scenario('镜像信号阻止弹窗，退出镜像后完整重计',async({inspect,click})=>{
  await click('foot')
  assert.deepEqual(await inspect(()=>{projecting(true);deadline=Date.now()-1;tick(true);start('eye');return [session,today().length,byId('time').innerText]}),[null,0,'投屏中'])
  assert.equal(await inspect(()=>{projecting(false);return remaining()}),1500)
  await click('hold');assert.equal(await inspect(()=>{projecting(true);projecting(false);return held!==null}),true)
})
scenario('进程停顿后不补播，不把离开时间算成完成',async({page,inspect,click})=>{
  await click('eye')
  assert.deepEqual(await inspect(()=>{
    cancelAnimationFrame(frame);session.start=performance.now()-30000;session.lastFrame=session.start+5000;animate()
    return [session?.paused!=null,today().length,byId('far')?.textContent]
  }),[true,0,'00:18'])
  await page.keyboard.press('Space');await page.waitForTimeout(100)
  assert.equal(await inspect(()=>session.paused===null && session.scene==='active'),true)
})
scenario('新用户能找到退出说明，禁用记录后首页正确反馈',async({inspect,page,click})=>{
  await click('help');assert.match(await page.getByRole('dialog',{name:'使用指南'}).innerText(),/Esc/)
  await page.keyboard.press('Escape');await click('history');await page.uncheck('#logging');await page.keyboard.press('Escape')
  await page.reload();assert.equal(await inspect(()=>app.querySelector('.tail button').innerText),'休息记录已关闭')
})
scenario('开机自启仅在 Mac 显示，等系统确认后更新，不改动计时和偏好',async({page,inspect})=>{
  assert.equal(await page.locator('#loginItem').count(),0)
  await page.addInitScript(()=>{
    window.requests=[]
    window.webkit={messageHandlers:{interlude:{postMessage:data=>{if (data.command==='setLoginItem') requests.push(data.enabled)}}}}
  })
  await page.reload()
  const original=await inspect(()=>[deadline,JSON.stringify(prefs)])
  const toggle=page.getByRole('switch',{name:'开机自启'})
  assert.equal(await toggle.isDisabled(),true)
  await inspect(()=>updateLoginItem('off'))
  await toggle.click()
  assert.deepEqual(await inspect(()=>[requests,byId('loginItem').checked,byId('loginItem').disabled]),[[true],false,true])
  await inspect(()=>{updateLoginItem('on');home()})
  assert.equal(await toggle.isChecked(),true)
  await toggle.click();await inspect(()=>updateLoginItem('off'))
  assert.deepEqual(await inspect(()=>requests),[true,false])
  assert.equal(await toggle.isChecked(),false)
  await inspect(()=>updateLoginItem('approval'))
  assert.equal(await toggle.isChecked(),false)
  assert.match(await page.locator('.loginItem').innerText(),/待批准/)
  await inspect(()=>updateLoginItem('on'))
  assert.equal(await toggle.isChecked(),true)
  assert.deepEqual(await inspect(()=>[deadline,JSON.stringify(prefs)]),original)
})
scenario('原尺寸面板无裁切，非工作时段隐藏暂停操作',async({page,inspect,click})=>{
  await page.addInitScript(()=>window.webkit={messageHandlers:{interlude:{postMessage:()=>{}}}})
  await page.reload();await click('settings')
  for (const mode of ['tabClock','tabLessons','tabTempo','tabHours']) {
    await click(mode)
    assert.equal(await inspect(()=>{const sheet=document.querySelector('.sheet:not([hidden])');return sheet.scrollHeight<=sheet.clientHeight && modal.scrollHeight<=modal.clientHeight}),true,mode)
  }
  await click('close');await click('help')
  assert.equal(await inspect(()=>{const guide=document.querySelector('.guidebook');return guide.scrollHeight<=guide.clientHeight}),true)
  await page.keyboard.press('Escape');await inspect(()=>{outside=true;home()})
  assert.equal(await page.locator('[data-act=hold]').isVisible(),false)
})
scenario('多条自定义提醒独立保存，取消、预览和禁用不改专注时间',async({page,inspect,click})=>{
  const original=await inspect(()=>[deadline,prefs.reminders[0].due])
  await click('reminders')
  assert.equal(await page.getByLabel('提醒间隔').inputValue(),'40')
  await page.getByLabel('提醒内容').fill('喝水 <b>一杯</b>')
  await click('previewReminder')
  assert.equal(await page.locator('#reminderBanner strong').textContent(),'喝水 <b>一杯</b>')
  assert.equal(await page.locator('#reminderBanner b').count(),0)
  await page.locator('#reminderBanner button').click()
  await click('addReminder')
  await page.getByLabel('提醒内容').last().fill('起身走走')
  await page.getByLabel('提醒间隔').last().fill('50')
  await click('saveReminders');await page.reload()
  assert.deepEqual(await inspect(()=>[deadline,prefs.reminders[0].due]),original)
  await click('reminders');await click('removeReminder');await click('close')
  assert.equal(await inspect(()=>prefs.reminders.length),2)
  await click('reminders');await page.getByLabel('开启提醒').first().uncheck();await click('saveReminders')
  assert.equal(await inspect(()=>nextReminderTime()===prefs.reminders[1].due),true)
  await click('reminders');await click('removeReminder');await click('removeReminder');await click('saveReminders');await page.reload()
  assert.equal(await inspect(()=>nextReminderTime()),0)
})
scenario('提醒校验和过期时间恢复，旧训练顺序不被替换',async({page,inspect,click})=>{
  await inspect(()=>localStorage.setItem('interlude-v1',JSON.stringify({order:['foot','eye'],cursor:1,reminders:[{text:'喝水',minutes:40,enabled:true,due:1},null,{text:'x',minutes:-1}]})))
  await page.reload()
  assert.deepEqual(await inspect(()=>[next(),prefs.reminders.length,Math.round((nextReminderTime()-Date.now())/60000)]),['eye',1,40])
  await click('reminders');await page.getByLabel('提醒内容').fill('  ');await click('saveReminders')
  assert.match(await page.locator('#about').innerText(),/提醒/)
  await page.getByLabel('提醒内容').fill('起身走走')
  for (const invalid of ['0','1.5','721','']) {
    await page.getByLabel('提醒间隔').fill(invalid);await click('saveReminders')
    assert.equal(await inspect(()=>modal.open && prefs.reminders[0].minutes===40),true)
  }
  await page.getByLabel('提醒间隔').fill('1');await click('saveReminders')
  assert.equal(await inspect(()=>Math.round((nextReminderTime()-Date.now())/1000)),60)
})
scenario('提醒独立于专注暂停，同一时刻只出现一条，镜像和免打扰不补发',async({inspect,click,page})=>{
  await click('hold')
  assert.deepEqual(await inspect(()=>{
    const before=held
    prefs.reminders[0].due=Date.now()-1
    prefs.reminders.push({text:'站起来',minutes:15,due:Date.now(),enabled:true})
    tick();tick()
    return [held===before,!session,byId('reminderBanner').querySelector('strong').textContent,Math.round((prefs.reminders[0].due-Date.now())/60000),nextReminderTime()>Date.now()]
  }),[true,true,'喝口水吧',40,true])
  await page.locator('#reminderBanner button').click()
  await click('meeting');await click('quiet0');await page.reload()
  assert.equal(await inspect(()=>{prefs.reminders[0].due=1;tick();return quiet && !nextReminderTime() && !byId('reminderBanner').matches(':popover-open')}),true)
  await click('hold')
  assert.equal(await inspect(()=>{projecting(true);prefs.reminders[0].due=1;tick();projecting(false);tick();return nextReminderTime()>Date.now() && !byId('reminderBanner').matches(':popover-open')}),true)
})
scenario('锁屏优先，训练后补一条，唤醒和离席跳过错过的提醒',async({inspect,click,seek})=>{
  assert.equal(await inspect(()=>{prefs.reminders[0].due=1;deadline=Date.now()+6000;tick();return byId('reminderBanner').matches(':popover-open')}),false)
  await click('start');await seek(3.2);await click('skip')
  assert.equal(await inspect(()=>{tick();return byId('reminderBanner').matches(':popover-open')}),true)
  assert.equal(await inspect(()=>{
    byId('reminderBanner').hidePopover();reminderCooldown=0
    setActivity('idle');prefs.reminders[0].due=1;tick();setActivity('');tick()
    setActivity('sleep');prefs.reminders[0].due=1;setActivity('');tick()
    return nextReminderTime()>Date.now() && !byId('reminderBanner').matches(':popover-open')
  }),true)
})
scenario('双肩和手指阶段、节拍、减弱动态效果与完成记录同步',async({page,inspect,click,seek})=>{
  await page.setViewportSize({width:1280,height:800})
  for (const [kind,hold,release] of [['shrug',4,'慢慢沉肩'],['spread',5,'慢慢并拢']]) {
    await click(kind);await seek(3.2)
    assert.equal(await page.locator('.stretch').isVisible(),true)
    await seek(5.2);assert.match(await page.locator('#move').innerText(),/保持/)
    assert.equal(await inspect(()=>session.music.some(note=>note.at===5+lessons[session.kind].hold)),true)
    await seek(5.1+hold);assert.match(await page.locator('#move').innerText(),new RegExp(release))
    await page.emulateMedia({reducedMotion:'reduce'})
    await seek(5.1+2*(hold+4));assert.match(await page.locator('#score').innerText(),/03/)
    await seek(3*(hold+4)+5.1);assert.equal(await inspect(()=>today().at(-1).kind),kind)
    assert.equal(await inspect(()=>session.scene),'rest');await click('skip')
  }
})
scenario('休息总时长单独保存，取消及非法输入不影响当前专注',async({page,inspect,click})=>{
  const before=await inspect(()=>deadline)
  await click('settings');await click('restPreset10');await click('close')
  assert.equal(await inspect(()=>prefs.breakMinutes),5)
  await click('settings')
  for (const invalid of ['0','1.5','61','']) {
    await page.fill('#breakMinutes',invalid);await click('save')
    assert.equal(await inspect(()=>modal.open && prefs.breakMinutes===5),true)
  }
  await page.fill('#breakMinutes','7');await click('save');await page.reload()
  assert.deepEqual(await inspect(()=>[prefs.breakMinutes,prefs.minutes,deadline]),[7,25,before])
  await click('eye');assert.equal(await inspect(()=>session.limit),420)
})
scenario('五分钟含准备和远眺，时间到后保留壁纸，移动鼠标不误退，点击空白处才开始专注',async({inspect,click,seek,page})=>{
  await click('eye');await seek(22.2)
  assert.equal(await inspect(()=>session.scene),'active')
  await seek(23.1)
  assert.deepEqual(await inspect(()=>[session.scene,byId('restClock').textContent,today().length,next()]),['rest','04:37',1,'foot'])
  await page.keyboard.press('n');await click('pause');await page.keyboard.press('m')
  assert.equal(await inspect(()=>{session.start-=5000;session.paused-=5000;render();return byId('restClock').textContent}),'04:37')
  await click('resume');await seek(299.1)
  assert.deepEqual(await inspect(()=>[session.kind,byId('restClock').textContent,today().length]),['eye','00:01',1])
  await page.waitForSelector('img.landscape')
  await page.mouse.move(20,30)
  await inspect(()=>{window.wallpaper=session.photo})
  await seek(300.01)
  assert.deepEqual(await inspect(()=>[session?.scene,wallpaper.isConnected,!!byId('restClock'),localStorage.getItem(timerKey)]),['waiting',true,false,null])
  assert.match(await page.locator('#scene').innerText(),/休息结束.*点击空白处.*按任意键/s)
  assert.equal(await page.locator('footer').isVisible(),false)
  await page.mouse.move(21,30)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.mouse.click(21,30)
  assert.deepEqual(await inspect(()=>[session,remaining(),today().length,next()]),[null,1500,1,'foot'])
})
scenario('等待期间不重复响铃、不启动专注，首次按键只负责退出，迟到的输入不影响下一轮',async({page,inspect,seek})=>{
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:message=>events.push(message)}}}
  })
  await page.reload()
  await inspect(()=>{
    window.now=Date.now();Date.now=()=>window.now
    window.bells=0;ringTrainingBell=()=>window.bells++
    prefs.sound=true;deadline=Date.now()-1;tick(true)
  })
  await seek(299.8)
  assert.equal(await inspect(()=>events.some(message=>message.command==='fade')),false)
  await seek(300)
  await inspect(()=>{
    window.now+=3600000
    render();tick(true);pause();render();tick(true)
  })
  assert.deepEqual(await inspect(()=>[session.scene,bells,today().length,events.filter(message=>['awaitInput','schedule','unlock','reminder'].includes(message.command)).map(message=>message.command)]),['waiting',1,1,['schedule','awaitInput']])
  await page.keyboard.press('m')
  assert.deepEqual(await inspect(()=>{
    const before=deadline
    window.now+=2000;returnFromRest()
    return [session,prefs.sound,bells,remaining(),before===deadline,events.filter(message=>message.command==='unlock').length]
  }),[null,true,1,1498,true,1])
})
scenario('小窗到点等滚轮或点击，原先手动暂停的专注不会自行恢复',async({page,inspect,seek})=>{
  await page.addInitScript(()=>{
    window.chrome ??= {};window.chrome.webview={postMessage:()=>{}}
  })
  await page.reload();await page.setViewportSize({width:320,height:352})
  await inspect(()=>{prefs.compact=true;prefs.sound=false;held=420000;start('eye')})
  await seek(301)
  assert.deepEqual(await inspect(()=>[session.scene,session.compact,!!bellBus]),['waiting',true,false])
  assert.equal(await page.locator('#windowMode').isVisible(),false)
  await page.mouse.wheel(0,20)
  await page.waitForFunction(()=>!session)
  assert.equal(await inspect(()=>held),420000)
  await inspect(()=>start('foot'));await seek(301)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.mouse.down();await page.mouse.up()
  assert.deepEqual(await inspect(()=>[session,held,modal.open,today().length]),[null,420000,false,2])
})
scenario('休息结束再锁屏，解锁按键和鼠标余动不收起原图，下一次输入才开始专注',async({page,inspect,seek})=>{
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:data=>events.push(data.command)}}}
  })
  await page.reload()
  await inspect(()=>{
    window.bells=0;ringTrainingBell=()=>bells++
    prefs.sound=true;start('eye')
  })
  await seek(301);await page.waitForSelector('img.landscape')
  await inspect(()=>{
    window.photo=session.photo;window.stamp=performance.now();performance.now=()=>stamp
    setActivity('sleep')
  })
  await page.keyboard.press('Enter')
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await inspect(()=>setActivity(''))
  await page.mouse.move(22,30);await page.keyboard.press('Enter')
  assert.deepEqual(await inspect(()=>[session?.scene,photo.isConnected,bells,today().length,events.filter(command=>command==='unlock').length,localStorage.getItem(timerKey)]),['waiting',true,1,1,0,null])
  await inspect(()=>{window.stamp+=2000;tick(true)})
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.mouse.move(23,30)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.mouse.click(23,30)
  assert.deepEqual(await inspect(()=>[session,remaining(),bells,events.filter(command=>command==='unlock').length]),[null,1500,1,1])
})
scenario('小窗锁屏期间自由休息继续计时，跨过结束点只保留壁纸，不补响铃或提醒',async({page,inspect,seek})=>{
  await page.addInitScript(()=>{
    window.chrome ??= {};window.chrome.webview={postMessage:()=>{}}
  })
  await page.reload()
  await inspect(()=>{
    window.stamp=1000;performance.now=()=>stamp
    window.now=Date.now();Date.now=()=>window.now
    window.bells=0;ringTrainingBell=()=>bells++
    prefs.reminders[0].due=now+64000;prefs.compact=true;prefs.sound=true;start('eye')
  })
  await seek(100);await page.waitForSelector('img.landscape')
  assert.deepEqual(await inspect(()=>{
    window.photo=session.photo;setActivity('sleep');window.now+=60000;setActivity('')
    return [session?.scene,session?.compact,byId('restClock')?.textContent,photo.isConnected]
  }),['rest',true,'02:20',true])
  assert.deepEqual(await inspect(()=>{
    setActivity('sleep');window.now+=100000;window.stamp+=100000;setActivity('sleep');setActivity('')
    return [byId('restClock')?.textContent,session?.photo===photo]
  }),['00:40',true])
  assert.deepEqual(await inspect(()=>{
    setActivity('sleep');window.now+=60000;setActivity('');tick(true)
    return [session?.scene,session?.compact,session?.photo===photo,today().length,bells,nextReminderTime()]
  }),['waiting',true,true,1,0,0])
  await page.mouse.wheel(0,20)
  await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))))
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await inspect(()=>{window.stamp+=2000});await page.keyboard.press('Space')
  assert.deepEqual(await inspect(()=>[session,remaining(),nextReminderTime()-Date.now(),bells]),[null,1500,64000,0])
})
scenario('锁屏不虚记跟练，不解除手动暂停，休息超时则直接等待返回',async({inspect,seek})=>{
  await inspect(()=>{prefs.sound=false;held=420000;start('foot')})
  await seek(10)
  assert.deepEqual(await inspect(()=>{
    const now=Date.now();setActivity('sleep',now);setActivity('',now+30000)
    return [session?.kind,session?.paused!=null,byId('paused')?.hidden,today().length]
  }),['foot',true,false,0])
  assert.equal(await inspect(()=>{
    const before=elapsedSeconds();const now=Date.now();setActivity('sleep',now);setActivity('',now+3600000)
    return session.paused!==null && elapsedSeconds()===before
  }),true)
  assert.deepEqual(await inspect(()=>{
    act('resume');const now=Date.now();setActivity('sleep',now);setActivity('',now+3600000)
    return [session?.scene,today().length,held]
  }),['waiting',0,420000])
})
scenario('休息结束或锁屏期间，会议和镜像投屏仍优先，下一轮不会被旧输入关闭',async({page,inspect,seek})=>{
  await inspect(()=>{prefs.sound=false})
  for (const reason of ['meeting','projecting']) {
    await inspect(()=>start('eye'));await seek(301)
    assert.equal(await inspect(()=>session?.scene),'waiting')
    await page.evaluate(value=>value==='projecting'?projecting(true):setActivity(value),reason)
    assert.equal(await inspect(()=>session),null)
    await page.evaluate(value=>value==='projecting'?projecting(false):setActivity(''),reason)
    await inspect(()=>start('eye'));await seek(301);await inspect(()=>setActivity('sleep'))
    await page.evaluate(value=>value==='projecting'?projecting(true):setActivity(value),reason)
    await inspect(()=>{setActivity('');projecting(false)})
    assert.equal(await inspect(()=>session),null)
  }
  await inspect(()=>{start('foot');returnFromRest()})
  await page.mouse.move(90,80)
  assert.equal(await inspect(()=>session?.kind),'foot')
})
scenario('换练保留剩余休息，提前结束只记录一次',async({inspect,click,seek})=>{
  await click('eye');await seek(12.1);await click('swap')
  assert.equal(await inspect(()=>Math.ceil(session.limit)),288)
  await seek(60.1)
  assert.deepEqual(await inspect(()=>[byId('restClock').textContent,today().length]),['03:48',1])
  await click('skip')
  assert.deepEqual(await inspect(()=>[session,remaining(),today().length,next()]),[null,1500,1,'lift'])
})
scenario('一分钟慢速勾脚完成五十拍后仍有休息时间',async({page,inspect,click,seek})=>{
  await click('settings');await click('restPreset1');await click('tabTempo');await page.selectOption('#speed','60');await click('save')
  await click('foot');await seek(57.1)
  assert.equal(await inspect(()=>session.music.filter(event=>event.pitch===184).length),50)
  assert.match(await page.locator('#score').innerText(),/50\s*\/ 50/)
  await page.keyboard.press('n');await seek(58.1)
  assert.deepEqual(await inspect(()=>[session.kind,session.scene,byId('restClock').textContent]),['foot','rest','00:02'])
  await seek(60.1);assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.keyboard.press('Space');assert.equal(await inspect(()=>session),null)
})
scenario('肩和手的次数独立设置，取消不生效，时长与开关同步保存',async({page,inspect,click})=>{
  await click('settings');await click('tabLessons')
  await page.getByLabel('轻耸双肩次数').selectOption('5')
  assert.equal(await page.locator('#shrugDuration').innerText(),'40 秒')
  assert.equal(await page.locator('#spreadDuration').innerText(),'27 秒')
  await click('close')
  assert.equal(await inspect(()=>lessons.shrug.count),3)
  await click('settings');await click('tabLessons')
  await page.selectOption('#shrugCount','4');await page.selectOption('#spreadCount','6')
  await click('save');await page.reload()
  assert.deepEqual(await inspect(()=>[lessons.shrug.count,lessons.spread.count,durationFor('shrug'),durationFor('spread'),prefs.order.length]),[4,6,32,54,5])
  assert.match(await page.locator('[data-act=spread]').innerText(),/6 次/)
  await inspect(()=>localStorage.setItem('interlude-v1',JSON.stringify({...prefs,shrugCount:0,spreadCount:100})))
  await page.reload()
  assert.deepEqual(await inspect(()=>[lessons.shrug.count,lessons.spread.count]),[3,3])
})
scenario('一分钟内六次手指开合，节拍、动画、计数与自由休息同步',async({page,inspect,click,seek})=>{
  await click('settings');await click('restPreset1');await click('tabLessons')
  await page.selectOption('#spreadCount','6');await click('save');await click('spread')
  assert.match(await page.locator('.lessonMark').innerText(),/6 次 · 54 秒/)
  assert.deepEqual(await inspect(()=>session.music.filter(note=>note.pitch===392).map(note=>note.at)),[10,19,28,37,46,55])
  await seek(53.1)
  assert.equal(await page.locator('.segments i').count(),6)
  assert.match(await page.locator('#score').innerText(),/06\s*\/ 06/)
  await seek(57.1)
  assert.deepEqual(await inspect(()=>[session.scene,byId('restClock').textContent,today()[0].duration]),['rest','00:03',54])
  await seek(60.1)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.keyboard.press('a')
  assert.deepEqual(await inspect(()=>[session,today().length,remaining()]),[null,1,1500])
})
scenario('预览使用当前提醒音量，保存不重置计时，静音独立于训练',async({page,inspect,click})=>{
  await page.addInitScript(()=>{
    window.alerts=[]
    window.webkit={messageHandlers:{interlude:{postMessage:message=>{if(message.command==='reminder') alerts.push(message)}}}}
  })
  await page.reload()
  const initial=await inspect(()=>[deadline,prefs.reminders[0].due])
  await click('reminders');await click('previewReminder')
  assert.equal(await inspect(()=>alerts.at(-1).volume),50)
  await page.selectOption('#reminderVolume','25');await click('previewReminder')
  assert.deepEqual(await inspect(()=>[alerts.at(-1).volume,alerts.at(-1).preview,prefs.reminderVolume]),[25,true,50])
  await page.uncheck('#reminderSound');await click('previewReminder')
  assert.equal(await inspect(()=>alerts.at(-1).volume),0)
  await click('saveReminders');await page.reload()
  assert.deepEqual(await inspect(()=>[deadline,prefs.reminders[0].due]),initial)
  assert.deepEqual(await inspect(()=>[prefs.reminderSound,prefs.reminderVolume,prefs.sound]),[false,25,true])
  await inspect(()=>{prefs.reminders[0].due=1;tick(true);tick(true)})
  assert.deepEqual(await inspect(()=>alerts.map(message=>[message.volume,message.preview])),[[0,false]])
  await click('reminders');await page.check('#reminderSound');await click('saveReminders')
  await inspect(()=>{prefs.sound=false;reminderCooldown=0;prefs.reminders[0].due=1;tick(true);tick(true)})
  assert.deepEqual(await inspect(()=>alerts.map(message=>message.volume)),[0,25])
})
scenario('自动更新显示下载、待重启和失败状态，不打断专注或打开网页',async({page,click,inspect})=>{
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:data=>events.push(data)}}}
  })
  await page.reload()
  const before=await inspect(()=>[deadline,prefs.reminders[0].due])
  await click('settings');await page.fill('#minutes','37')
  await inspect(()=>setUpdateState({installed:'0.1.3',available:'0.1.10',automatic:true,checking:false,checkedAt:Date.now(),outcome:'available'}))
  assert.equal(await page.inputValue('#minutes'),'37')
  assert.equal(await inspect(()=>events.some(event=>event.command==='openRelease')),false)
  await click('close');await inspect(()=>home())
  assert.equal(await page.locator('#updateBadge').count(),1)
  await page.click('#updateBadge')
  assert.match(await page.locator('#updateStatus').innerText(),/发现新版本 0\.1\.10/)
  await inspect(()=>setUpdateState({...updateState,phase:'downloading',checking:true}))
  assert.match(await page.locator('#updateStatus').innerText(),/下载并验证/)
  await inspect(()=>setUpdateState({...updateState,phase:'ready',checking:false}))
  assert.equal(await page.locator('#checkUpdates').isVisible(),false)
  assert.match(await page.locator('#updateStatus').innerText(),/重启/)
  await click('installUpdate')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'closePanel'})
  await inspect(()=>setUpdateState({...updateState,phase:'failed'}))
  assert.match(await page.locator('#updateStatus').innerText(),/保留当前版本/)
  await click('openRelease')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'openRelease'})
  await page.uncheck('#automaticChecks')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'setAutomaticChecks',enabled:false})
  await click('checkUpdates')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'checkUpdates'})
  await inspect(()=>setUpdateState({...updateState,checking:true,automatic:false}))
  assert.equal(await page.locator('#checkUpdates').isDisabled(),true)
  await inspect(()=>setUpdateState({...updateState,checking:false,available:'',outcome:'current'}))
  assert.equal(await page.locator('#openRelease').isVisible(),false)
  assert.equal(await page.locator('#updateBadge').count(),0)
  assert.deepEqual(await inspect(()=>[deadline,prefs.reminders[0].due]),before)
})
scenario('匿名检查失败或限流不误报最新版，允许手动打开发布页，训练中不弹窗',async({page,click,inspect,seek})=>{
  await click('help');assert.equal(await page.locator('[data-act=updates]').count(),0)
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:data=>events.push(data)}}}
  })
  await page.reload();await click('help');await click('updates')
  for (const outcome of ['rateLimited','invalid','unavailable']) {
    await page.evaluate(value=>setUpdateState({installed:'0.1.3',available:'',automatic:true,checking:false,checkedAt:Date.now(),outcome:value}),outcome)
    assert.doesNotMatch(await page.locator('dialog').innerText(),/最新版本|正在读取|GitHub CLI|私有仓库/)
    assert.match(await page.locator('#updateStatus').innerText(),/限制检查频率|不完整|无法连接/)
    assert.equal(await page.locator('#openRelease').innerText(),'打开发布页')
    assert.equal(await page.locator('#updateBadge').count(),0)
    assert.equal(await inspect(()=>events.some(event=>event.command==='openRelease')),false)
    assert.equal(await inspect(()=>modal.scrollHeight<=modal.clientHeight && modal.querySelector('.sheet').scrollHeight<=modal.querySelector('.sheet').clientHeight),true)
  }
  await click('openRelease')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'openRelease'})
  await page.keyboard.press('Escape');await click('eye')
  assert.deepEqual(await inspect(()=>{
    setUpdateState({...updateState,outcome:'available',available:'1.0.0'});showUpdates()
    return [session.kind,modal.open]
  }),['eye',false])
  await seek(3.2);await click('skip');assert.equal(await page.locator('#updateBadge').isVisible(),true)
})
scenario('更新限流期间保留发布入口，等待结束后恢复手动检查',async({page,click,inspect})=>{
  await page.addInitScript(()=>{
    window.events=[]
    window.webkit={messageHandlers:{interlude:{postMessage:data=>events.push(data)}}}
  })
  await page.reload();await click('help');await click('updates')
  await inspect(()=>{
    setUpdateState({installed:'0.2.1',available:'0.2.2',automatic:false,checkedAt:Date.now(),outcome:'rateLimited',blockedUntil:Date.now()+7200000})
    act('checkUpdates')
  })
  assert.match(await page.locator('#updateStatus').innerText(),/GitHub 限流.*后可重试/)
  assert.equal(await page.locator('#checkUpdates').isDisabled(),true)
  assert.equal(await page.locator('#openRelease').innerText(),'查看 0.2.2')
  assert.equal(await inspect(()=>events.some(event=>event.command==='checkUpdates')),false)
  await inspect(()=>setUpdateState({...updateState,blockedUntil:Date.now()+150}))
  await page.waitForSelector('#checkUpdates:enabled')
  assert.equal(await inspect(()=>events.some(event=>event.command==='checkUpdates')),false)
  await click('checkUpdates')
  assert.equal(await inspect(()=>events.filter(event=>event.command==='checkUpdates').length),1)
})
scenario('Windows 托盘接口使用 WebView2，提醒和开机自启发往本机，训练结束后继续休息',async({page,click,inspect,seek})=>{
  await page.addInitScript(()=>{
    window.events=[]
    window.chrome ??= {}
    window.chrome.webview={postMessage:message=>events.push(message)}
  })
  await page.reload()
  assert.equal(await inspect(()=>events[0].command),'schedule')
  await inspect(()=>updateLoginItem('off'))
  assert.match(await page.locator('.loginItem').getAttribute('title'),/Windows/)
  await page.click('#loginItem')
  assert.deepEqual(await inspect(()=>events.at(-1)),{command:'setLoginItem',enabled:true})
  await inspect(()=>showReminder('喝水吧',40))
  assert.equal(await inspect(()=>events.at(-1).command),'reminder')
  await click('eye');await seek(25)
  assert.ok(await inspect(()=>session.completed && events.some(event=>event.command==='lock')))
  assert.equal(await page.locator('#restClock').innerText(),'04:35')
  await page.keyboard.press('Escape');await page.keyboard.press('Escape')
  assert.deepEqual(await inspect(()=>events.slice(-2).map(event=>event.command)),['unlock','schedule'])
  await click('help')
  assert.match(await page.locator('dialog').innerText(),/托盘图标/)
})
scenario('全部 50 张壁纸按稳定键离线提供真实地点、详情与跳转链接，切图与详情卡同步',async({page,inspect,click,seek})=>{
  const audit=await inspect(()=>{
    const meta=globalThis.SCENERY_META || {}
    const keys=Object.values(landscapeGroups).flat()
    const missing=keys.filter(k=>!meta[k] || !meta[k].title || !meta[k].region || !meta[k].intro || !meta[k].detail || !meta[k].wikiUrl || !meta[k].mapUrl || !Array.isArray(meta[k].coords))
    const badCopy=keys.filter(k=>/未知|暂无位置|N\/A|undefined/i.test(`${meta[k]?.title}${meta[k]?.region}${meta[k]?.intro}${meta[k]?.detail}`))
    const verified=keys.filter(k=>meta[k]?.locationVerified).length
    const sceneOnly=keys.filter(k=>meta[k] && !meta[k].locationVerified).length
    return {total:keys.length,missing,badCopy,verified,sceneOnly}
  })
  assert.deepEqual(audit,{total:50,missing:[],badCopy:[],verified:50,sceneOnly:0})

  await page.setViewportSize({width:1440,height:900})
  await page.emulateMedia({reducedMotion:'reduce'})
  await inspect(()=>{
    window.seq=['scenery/afternoon-01.webp','scenery/afternoon-08.webp','scenery/morning-01.webp']
    nextLandscape=()=>window.seq.shift() || 'scenery/night-12.webp'
    prefs.sound=false
    start('eye')
  })
  await seek(30)
  await page.waitForSelector('img[src="scenery/afternoon-01.webp"]')
  const verifiedState=await inspect(()=>{
    const headerBox=app.querySelector('header').getBoundingClientRect()
    const clockBox=byId('restClock').getBoundingClientRect()
    const plaqueBox=byId('sceneryPlaque').getBoundingClientRect()
    const exploreBox=app.querySelector('.rest-explore').getBoundingClientRect()
    const dockBox=app.querySelector('footer').getBoundingClientRect()
    return {
      title:byId('sceneryTitle').textContent,
      region:byId('sceneryRegionText').textContent,
      coords:byId('sceneryCoords').textContent,
      factsCount:byId('sceneryFacts').children.length,
      exploreHeight:exploreBox.height,
      intro:byId('sceneryIntro').textContent,
      verified:byId('sceneryPlaque').dataset.verified,
      topTone:app.dataset.topTone,
      headerTopRight:headerBox.left>innerWidth*0.5 && headerBox.top<innerHeight*0.15 && headerBox.right<=innerWidth && headerBox.bottom<=clockBox.top+1,
      clockTopRight:clockBox.left>innerWidth*0.5 && clockBox.top<innerHeight*0.35,
      plaqueBottomLeft:plaqueBox.left<innerWidth*0.25 && plaqueBox.bottom>innerHeight*0.7,
      noOverlap:plaqueBox.right<dockBox.left
    }
  })
  assert.equal(verifiedState.title,'布莱埃斯湖')
  assert.equal(verifiedState.region,'意大利南蒂罗尔')
  assert.match(verifiedState.coords,/46\.69°N/)
  assert.ok(verifiedState.factsCount>=2)
  assert.ok(verifiedState.exploreHeight>=28)
  assert.ok(verifiedState.intro.length>=12)
  assert.equal(verifiedState.verified,'true')
  assert.equal(verifiedState.headerTopRight,true)
  assert.equal(verifiedState.clockTopRight,true)
  assert.equal(verifiedState.plaqueBottomLeft,true)
  assert.equal(verifiedState.noOverlap,true)

  // Click plaque / "深入了解" opens Liquid Glass detail sheet with deep description & jump buttons
  await click('sceneryDetail')
  const sheetOpen=await inspect(()=>({
    visible:!byId('scenerySheet').hidden,
    title:byId('sheetTitle').textContent,
    detailLen:byId('sheetDetail').textContent.length,
    factsCount:byId('sheetFacts').children.length,
    hasWiki:!byId('sheetWikiBtn').hidden,
    hasMap:!byId('sheetMapBtn').hidden,
    hasSrc:!byId('sheetSourceBtn').hidden
  }))
  assert.equal(sheetOpen.visible,true)
  assert.equal(sheetOpen.title,'布莱埃斯湖')
  assert.ok(sheetOpen.detailLen>=40)
  assert.ok(sheetOpen.factsCount>=3)
  assert.deepEqual([sheetOpen.hasWiki,sheetOpen.hasMap,sheetOpen.hasSrc],[true,true,true])

  // ArrowRight while detail sheet is open live-syncs sheet to next verified landmark (Kythira)
  await page.keyboard.press('ArrowRight')
  await page.waitForSelector('img[src="scenery/afternoon-08.webp"]')
  assert.deepEqual(await inspect(()=>[byId('sceneryTitle').textContent,byId('sheetTitle').textContent,app.dataset.topTone]),['基西拉岛','基西拉岛','bright'])

  // Pressing Esc closes the detail sheet FIRST without exiting rest!
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>byId('scenerySheet').hidden && !!session),true)

  // Button click switches to morning-01 (now verified Mount Fuji!)
  await click('scenery')
  await page.waitForSelector('img[src="scenery/morning-01.webp"]')
  assert.deepEqual(await inspect(()=>[
    byId('sceneryTitle').textContent,
    byId('sceneryRegionText').textContent,
    byId('sceneryPlaque').dataset.verified
  ]),['富士山','日本山梨 / 静冈县','true'])

  // Narrow viewport 420x780: top-right header clears clock; plaque and footer stack cleanly without overlap
  await page.setViewportSize({width:420,height:780})
  const narrowClean=await inspect(()=>{
    const h=app.querySelector('header').getBoundingClientRect()
    const c=byId('restClock').getBoundingClientRect()
    const p=byId('sceneryPlaque').getBoundingClientRect()
    const f=app.querySelector('footer').getBoundingClientRect()
    return h.left>innerWidth*0.3 && h.right<=innerWidth && h.bottom<=c.top+1 && p.bottom<=f.top+1 && p.left>=0 && p.right<=innerWidth && f.right<=innerWidth
  })
  assert.equal(narrowClean,true)
  await click('skip')

  // Verify native top-right cluster (header left of #windowMode, top-left clear) + direct external jump (Wikipedia & Apple Maps)
  await page.setViewportSize({width:1440,height:900})
  await page.addInitScript(()=>{
    window.extCalls=[]
    window.unlockCalls=[]
    window.inspectCalls=[]
    window.webkit={messageHandlers:{interlude:{postMessage:m=>{
      if(m.command==='openExternal')window.extCalls.push(m)
      if(m.command==='unlock')window.unlockCalls.push(m)
      if(m.command==='waitingInspect')window.inspectCalls.push(m.open)
    }}}}
  })
  await page.reload()
  await inspect(()=>{window.seq=['scenery/morning-01.webp','scenery/afternoon-01.webp'];nextLandscape=()=>window.seq.shift()||'scenery/morning-01.webp';prefs.sound=false;start('eye')})
  await seek(30)
  await page.waitForSelector('img[src="scenery/morning-01.webp"]')
  const nativeTopRight=await inspect(()=>{
    const h=app.querySelector('header').getBoundingClientRect()
    const m=byId('windowMode').getBoundingClientRect()
    const c=byId('restClock').getBoundingClientRect()
    const gap=m.left-h.right
    return {
      topLeftClear:h.left>innerWidth*0.5,
      rowAligned:Math.abs(h.top-m.top)<=1 && Math.abs(h.height-m.height)<=1,
      cleanGap:gap>=6 && gap<=12,
      aboveClock:h.bottom<=c.top+1 && m.bottom<=c.top+1,
      withinRight:m.right<=innerWidth
    }
  })
  assert.deepEqual(nativeTopRight,{topLeftClear:true,rowAligned:true,cleanGap:true,aboveClock:true,withinRight:true})
  await page.setViewportSize({width:420,height:780})
  await page.waitForTimeout(60)
  const nativeNarrow=await inspect(()=>{
    const h=app.querySelector('header').getBoundingClientRect()
    const m=byId('windowMode').getBoundingClientRect()
    const c=byId('restClock').getBoundingClientRect()
    const gap=m.left-h.right
    return h.left>=12 && gap>=4 && gap<=10 && Math.abs(h.top-m.top)<=1 && h.bottom<=c.top+1 && m.right<=innerWidth
  })
  assert.equal(nativeNarrow,true)
  await page.setViewportSize({width:1440,height:900})

  // During active rest, clicking Wiki/Maps queues for post-rest open without exiting rest!
  await click('sceneryDetail')
  await click('openSceneryWiki')
  const queuedOne=await inspect(()=>({
    scene:session?.scene,
    extCount:window.extCalls.length,
    queued:session?.deferredLinks?.length,
    wikiQueued:byId('sheetWikiBtn').classList.contains('is-queued'),
    wikiText:byId('sheetWikiBtn').textContent,
    note:byId('sheetQueueNote').textContent,
    exploreText:app.querySelector('.rest-explore').textContent
  }))
  assert.equal(queuedOne.scene,'rest')
  assert.equal(queuedOne.extCount,0)
  assert.equal(queuedOne.queued,1)
  assert.equal(queuedOne.wikiQueued,true)
  assert.match(queuedOne.wikiText,/休完后打开/)
  assert.match(queuedOne.note,/已预约 1 个页面/)
  assert.match(queuedOne.exploreText,/已约 1/)

  // Clicking again cancels the queued link cleanly
  await click('openSceneryWiki')
  assert.deepEqual(await inspect(()=>[session?.scene,session?.deferredLinks?.length,byId('sheetWikiBtn').classList.contains('is-queued')]),['rest',0,false])

  // Queue both Wiki & Apple Maps, transition to waiting -> prompt notes queued count -> click blank opens both!
  await click('openSceneryWiki')
  await click('openSceneryMap')
  assert.equal(await inspect(()=>session?.deferredLinks?.length),2)
  await click('closeScenerySheet')
  await seek(301)
  assert.match(await page.locator('#scene p').innerText(),/将自动打开已预约的 2 个页面/)
  await page.mouse.click(720,200)
  const flushed=await inspect(()=>({
    ended:!session,
    extCalls:window.extCalls,
    openingExternal:window.unlockCalls.at(-1)?.openingExternal
  }))
  assert.equal(flushed.ended,true)
  assert.equal(flushed.openingExternal,true)
  assert.equal(flushed.extCalls.length,1)
  assert.equal(flushed.extCalls[0].urls.length,2)
  assert.match(flushed.extCalls[0].urls[0],/^https:\/\/zh\.wikipedia\.org\/wiki\//)
  assert.match(flushed.extCalls[0].urls[1],/^https:\/\/maps\.apple\.com\//)
  assert.equal(flushed.extCalls[0].exitRest,false)

  // Verify meeting interruption during rest does NOT pop queued browser tabs over the meeting
  await inspect(()=>{window.extCalls.length=0;window.unlockCalls.length=0;window.seq=['scenery/morning-01.webp'];nextLandscape=()=>window.seq.shift()||'scenery/morning-01.webp';prefs.sound=false;start('eye')})
  await seek(30)
  await page.waitForSelector('img[src="scenery/morning-01.webp"]')
  await click('sceneryDetail')
  await click('openSceneryWiki')
  await inspect(()=>setActivity('meeting'))
  assert.deepEqual(await inspect(()=>[!session,window.extCalls.length]),[true,0])
  await inspect(()=>setActivity(''))

  // Verify waiting (post-break) screen keeps plaque & detail sheet interactive, ignores mouse move, and opens immediately when clicked
  await inspect(()=>{window.extCalls.length=0;window.inspectCalls.length=0;window.seq=['scenery/night-02.webp'];nextLandscape=()=>window.seq.shift()||'scenery/night-02.webp';prefs.sound=false;start('eye')})
  await seek(301)
  await page.waitForSelector('img[src="scenery/night-02.webp"]')
  await page.mouse.move(700,450)
  const waitingReady=await inspect(()=>{
    const explore=app.querySelector('.rest-explore').getBoundingClientRect()
    return {scene:session?.scene,exploreVisible:explore.width>0 && explore.height>=28,title:byId('sceneryTitle').textContent}
  })
  assert.deepEqual(waitingReady,{scene:'waiting',exploreVisible:true,title:'特罗姆瑟'})
  await click('sceneryDetail')
  assert.deepEqual(await inspect(()=>[session?.scene,!byId('scenerySheet').hidden,window.inspectCalls.at(-1)]),['waiting',true,true])
  await page.keyboard.press('Escape')
  assert.deepEqual(await inspect(()=>[session?.scene,byId('scenerySheet').hidden,window.inspectCalls.at(-1)]),['waiting',true,false])
  await click('sceneryDetail')
  assert.equal(await inspect(()=>!byId('scenerySheet').hidden),true)
  await page.mouse.click(720,200)
  assert.deepEqual(await inspect(()=>[session?.scene,byId('scenerySheet').hidden]),['waiting',true])
  await page.waitForTimeout(320)
  await click('sceneryDetail')
  await click('openSceneryWiki')
  assert.deepEqual(await inspect(()=>[!session,window.extCalls.length,/^https:\/\/zh\.wikipedia\.org\/wiki\//.test(window.extCalls[0]?.url || '')]),[true,1,true])
})
scenario('V8 快提醒液态玻璃、水滴与站立真实形态变化、设置行悬停同步与减弱动态',async({page,inspect,click})=>{
  await page.setViewportSize({width:960,height:640})
  await click('reminders')
  // Default drink row resolves to water glyph; quick-add stand & eye rows
  assert.equal(await inspect(()=>byId('reminderRows').children[0].querySelector('.reminderGlyph').dataset.kind),'water')
  await page.locator('[data-act=quickReminder][data-qtext="站一下"]').click()
  await page.locator('[data-act=quickReminder][data-qtext="放松眼睛"]').click()
  assert.deepEqual(await inspect(()=>[...byId('reminderRows').children].map(r=>r.querySelector('.reminderGlyph').dataset.kind)),['water','stand','eye'])

  // Hovering water row animates its internal liquid path without opening banner
  await inspect(()=>{
    const row=byId('reminderRows').children[0]
    row.dispatchEvent(new PointerEvent('pointerenter'))
  })
  await page.waitForTimeout(260)
  const hoverW1=await inspect(()=>byId('reminderRows').children[0].querySelector('.g-fill').getAttribute('d'))
  await page.waitForTimeout(420)
  const hoverW2=await inspect(()=>byId('reminderRows').children[0].querySelector('.g-fill').getAttribute('d'))
  assert.notEqual(hoverW1,hoverW2)
  assert.equal(await inspect(()=>byId('reminderBanner').matches(':popover-open')),false)

  // Preview stand reminder -> verifies real joint kinematics (crouch -> arms overhead) inside detached-orb liquid glass banner
  await page.locator('[data-act=previewReminder]').nth(1).click()
  assert.equal(await inspect(()=>byId('reminderBanner').matches(':popover-open')),true)
  assert.equal(await inspect(()=>byId('rbGlyph').querySelector('svg').dataset.gkind),'stand')
  const crouch=await inspect(()=>({
    head:Number(byId('rbGlyph').querySelector('.g-head').getAttribute('cy')),
    leg:byId('rbGlyph').querySelector('.g-legL').getAttribute('d'),
    arm:byId('rbGlyph').querySelector('.g-armR').getAttribute('d'),
    orb:!!byId('reminderBanner').querySelector('.rb-check')
  }))
  assert.equal(crouch.orb,true)
  assert.ok(crouch.head>10.5,`expected crouched head >10.5, got ${crouch.head}`)
  await page.waitForTimeout(1550)
  const stretch=await inspect(()=>({
    head:Number(byId('rbGlyph').querySelector('.g-head').getAttribute('cy')),
    arm:byId('rbGlyph').querySelector('.g-armR').getAttribute('d')
  }))
  assert.ok(stretch.head<6.5,`expected raised head <6.5, got ${stretch.head}`)
  assert.notEqual(crouch.arm,stretch.arm)

  // Reduced motion renders settled static icon pose immediately
  await page.emulateMedia({reducedMotion:'reduce'})
  await page.locator('[data-act=previewReminder]').nth(0).click()
  await page.waitForTimeout(600)
  assert.match(await inspect(()=>byId('rbGlyph').querySelector('.g-fill').getAttribute('d')),/^M4 13\.00/)
  await page.locator('#reminderBanner button').click()
  await click('close')
})
scenario('Windows 副屏 backdrop.html 切图同步壁纸地名简介与明暗文字自适应',async({page,inspect})=>{
  await page.setViewportSize({width:1280,height:720})
  await page.emulateMedia({reducedMotion:'reduce'})
  await page.addInitScript(()=>{
    window.chrome ??= {}
    window.chrome.webview=new EventTarget()
    window.sync=data=>chrome.webview.dispatchEvent(new MessageEvent('message',{data}))
  })
  await page.goto(pathToFileURL(path.resolve(__dirname,'../src/web/backdrop.html')).href)
  await inspect(()=>sync({photo:'scenery/afternoon-01.webp',counter:'04:12'}))
  await page.waitForSelector('img[src="scenery/afternoon-01.webp"]')
  assert.deepEqual(await inspect(()=>[
    document.getElementById('place').textContent,
    document.getElementById('region').textContent,
    document.getElementById('intro').textContent.length>10,
    document.body.dataset.topTone
  ]),['布莱埃斯湖','意大利南蒂罗尔',true,'dark'])
  await inspect(()=>sync({photo:'scenery/afternoon-08.webp',counter:'04:10'}))
  await page.waitForSelector('img[src="scenery/afternoon-08.webp"]')
  assert.deepEqual(await inspect(()=>[document.getElementById('place').textContent,document.body.dataset.topTone]),['基西拉岛','bright'])
})
scenario('预告支持 +1/+5/+15 多档延后、自定义推迟、立即休息与跳过本轮',async({inspect})=>{
  const result=await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    prefs.sound=false
    prefs.minutes=25;prefs.notice=15;prefs.snooze=5
    scheduleFocus(15000,interval()-15000)
    declineNotice(deadline,1)
    const after1=[remaining(),warning]
    now+=45000;tick()
    const reWarned=[remaining(),warning]
    declineNotice(deadline,5)
    const after5=remaining()
    now+=285000;tick()
    declineNotice(deadline,15)
    const after15=remaining()
    now+=885000;tick()
    skipNotice(deadline)
    const afterSkip=[remaining(),session,today().length]
    scheduleFocus(15000,interval()-15000,true)
    startNoticeBreak(deadline)
    const afterRestart=[remaining(),session,restartAfterNotice]
    scheduleFocus(15000,interval()-15000,false)
    startNoticeBreak(deadline)
    const startedKind=session?.kind || null
    finish('skip')
    return {after1,reWarned,after5,after15,afterSkip,afterRestart,startedKind}
  })
  assert.deepEqual(result,{
    after1:[60,false],reWarned:[15,true],after5:300,after15:900,
    afterSkip:[1500,null,0],afterRestart:[1500,null,false],startedKind:'eye'
  })
})
scenario('视频输入、视频播放与会议交叠单次冻结，休息中自动跳过，本次忽略可临时恢复',async({page,inspect,click})=>{
  await page.addInitScript(()=>{
    window.cmds=[]
    window.webkit={messageHandlers:{interlude:{postMessage:m=>cmds.push(m)}}}
  })
  await page.reload()
  const overlap=await inspect(()=>{
    let now=Date.now()
    Date.now=()=>now
    prefs.sound=false
    deadline=now+378000;prefs.reminders[0].due=now+90000
    const labels=[]
    for (const r of ['camera','video','meeting','video','idle']) {
      setActivity(r,now,r==='meeting'?'飞书':'')
      now+=600000;tick(true)
      labels.push([app.querySelector('.work .dim').textContent,remaining()])
    }
    setActivity('',now);tick(true)
    return {labels,resumed:remaining(),remDue:prefs.reminders[0].due-now}
  })
  assert.deepEqual(overlap.labels,[
    ['视频输入中 · 计时已暂停',378],['视频播放中 · 计时已暂停',378],['飞书会议中 · 计时已暂停',378],
    ['视频播放中 · 计时已暂停',378],['离席中 · 计时已暂停',378]
  ])
  assert.equal(overlap.resumed,378)
  assert.equal(overlap.remDue,90000)

  // Auto-skip active training on camera & video
  for (const r of ['camera','video']) {
    const skipped=await page.evaluate(reason=>{
      prefs.sound=false;deadline=Date.now()+356000;start('foot');setActivity(reason);tick(true)
      const out=[session,remaining(),today().length,pauseReason]
      setActivity('');return out
    },r)
    assert.deepEqual(skipped,[null,356,0,r])
  }

  // "本次忽略" escape hatch resumes immediately, ignores same episode, and re-arms after episode ends
  await inspect(()=>{
    prefs.sound=false;deadline=Date.now()+6000;setActivity('video')
  })
  assert.equal(await page.locator('[data-act=ignoreActivity]').isVisible(),true)
  await click('ignoreActivity')
  const afterIgnore=await inspect(()=>{
    const resumed=[pauseReason,remaining()>=17,cmds.some(c=>c.command==='ignoreActivity')]
    setActivity('video')
    const stayedUnpaused=pauseReason===''
    setActivity('')
    setActivity('camera')
    const rearmed=pauseReason==='camera'
    setActivity('')
    return {resumed,stayedUnpaused,rearmed}
  })
  assert.deepEqual(afterIgnore,{resumed:['',true,true],stayedUnpaused:true,rearmed:true})
})
scenario('#1/#2/#3/#4/#7/#9 批量体验优化：打字暂缓、录屏暂停、页内多档延后与防误触、智能离席、临时休息、4套声景（且无5/6/8）',async({page,inspect,click,seek})=>{
  await page.addInitScript(()=>{
    window.sent=[]
    window.webkit={messageHandlers:{interlude:{postMessage:m=>sent.push(m)}}}
  })
  await page.reload()

  // Verify default-ON prefs & zero #5/#6/#8 & cursorCountdown removed
  assert.deepEqual(await inspect(()=>[
    prefs.flowProtect,prefs.hideInScreenCapture,prefs.detectScreenRecording,prefs.exitGuard,
    prefs.smartIdleReset,prefs.globalHotkeys,prefs.soundPack,
    'cursorCountdown' in prefs,'longBreak' in prefs,'focusApps' in prefs,'coalesceReminders' in prefs
  ]),[true,true,true,true,true,true,'bowl',false,false,false,false])

  // #1 Flow Protection: defers scheduled break at 0s while flowDeferred=true; immediate break & notice-start bypass it!
  const flowRes=await inspect(()=>{
    prefs.sound=false;flowDeferred=true;deadline=Date.now()-1;tick(true)
    const deferred=!session
    startImmediateBreak()
    const bypassed=!!session
    finish('skip')
    flowDeferred=true;deadline=Date.now()-1;tick(true)
    flowDeferred=false;tick(true)
    const released=!!session
    finish('skip')
    return {deferred,bypassed,released}
  })
  assert.deepEqual(flowRes,{deferred:true,bypassed:true,released:true})

  // #2 Screen recording pause: single freeze, auto-skip during break, "本次忽略" escape hatch
  const recRes=await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.sound=false;deadline=now+356000;start('foot');setActivity('recording',now);tick(true)
    const label=app.querySelector('.work .dim').textContent
    const autoSkipped=[session,remaining(),today().length,pauseReason]
    now+=600000;setActivity('',now);tick(true)
    return {label,autoSkipped,after:remaining()}
  })
  assert.equal(recRes.label,'录屏/共享中 · 计时已暂停')
  assert.deepEqual(recRes.autoSkipped,[null,356,0,'recording'])
  assert.equal(recRes.after,356)

  // #3 In-break multi-tier snooze (+1 / +5 & custom +10) + single-click skip button at t=0s + double-Esc guard + zero-friction waiting + exitGuard off
  await inspect(()=>{prefs.sound=false;prefs.snooze=5;prefs.exitGuard=true;deadline=Date.now()+600000;start('eye')})
  assert.equal(await page.locator('[data-act=skip]').isDisabled(),false)
  assert.equal(await page.locator('[data-act=skip]').innerText(),'跳过休息')
  assert.equal(await page.locator('[data-act=later1]').isDisabled(),false)
  assert.equal(await page.locator('[data-act=later]').isDisabled(),false)
  // Single click on skip button exits immediately even at t=0s with exitGuard=true
  await click('skip')
  assert.equal(await inspect(()=>!session),true)
  // Free rest skip button also exits on single click
  await inspect(()=>{start('eye')});await seek(40)
  assert.equal(await page.locator('[data-act=skip]').isDisabled(),false)
  assert.equal(await page.locator('[data-act=skip]').innerText(),'提前结束休息')
  await click('skip')
  assert.equal(await inspect(()=>!session),true)
  // Multi-tier +1 snooze button
  await inspect(()=>{start('eye')})
  await click('later1')
  assert.equal(await inspect(()=>!session && remaining()===60),true)

  // Double-Esc guard remains active when exitGuard=true
  await inspect(()=>{prefs.snooze=10;start('eye')})
  assert.equal(await page.locator('[data-act=later]').innerText(),'+10 分')
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>!!session && !byId('escHint').hidden),true)
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>!session),true)

  // Waiting state has ZERO resistance (single Esc returns immediately)
  await inspect(()=>{start('eye')});await seek(301)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>!session),true)

  // Turning exitGuard OFF restores immediate single-Esc exit
  await click('settings');await click('tabTempo');await page.uncheck('#exitGuard');await click('save')
  await inspect(()=>start('eye'))
  assert.equal(await page.locator('[data-act=skip]').isDisabled(),false)
  await page.keyboard.press('Escape')
  assert.equal(await inspect(()=>!session),true)
  await click('settings');await click('tabTempo');await page.check('#exitGuard');await click('save')

  // #4 Smart Idle Return: away >= breakMinutes resets fresh focus + emits idleReset + undo restores previous time; away < breakMinutes silently resumes
  const idleRes=await inspect(()=>{
    let now=Date.now();Date.now=()=>now
    prefs.breakMinutes=5;prefs.smartIdleReset=true
    // Short away (3m < 5m) -> silent resume, NO reset
    deadline=now+420000;sent.splice(0)
    setActivity('idle',now);now+=180000;setActivity('',now)
    const shortRes=[remaining(),sent.some(m=>m.command==='idleReset')]
    // Long away (7m >= 5m) -> auto-reset to 25:00 + emit idleReset + undo restores 420s!
    deadline=now+420000;prefs.reminders[0].due=now+60000;sent.splice(0)
    setActivity('idle',now);now+=420000;setActivity('',now)
    const longRes=[remaining(),sent.find(m=>m.command==='idleReset')?.awayMinutes,prefs.reminders[0].due>now]
    undoSmartIdleReset(now)
    const undone=remaining()
    return {shortRes,longRes,undone}
  })
  assert.deepEqual(idleRes,{shortRes:[420,false],longRes:[1500,7,true],undone:420})

  // #7 Ad-hoc break (does NOT alter prefs.breakMinutes; skipping early preserves original focus) & deferFocus
  const adHocRes=await inspect(()=>{
    prefs.breakMinutes=5;deadline=Date.now()+800000
    deferFocus(5)
    const deferred=remaining()
    startAdHocBreak(2)
    const adHocLimit=[session.limit,prefs.breakMinutes]
    finish('skip')
    return {deferred,adHocLimit,afterSkip:remaining(),savedBreak:prefs.breakMinutes}
  })
  assert.ok(adHocRes.deferred>=1098 && adHocRes.deferred<=1101)
  assert.deepEqual(adHocRes.adHocLimit,[120,5])
  assert.ok(adHocRes.afterSkip>=1095)
  assert.equal(adHocRes.savedBreak,5)

  // #9 Soundscapes persistence + schedule/reminder payload + settings layout fits 356x388 & 356x468
  await click('settings')
  for (const h of [388,468]) {
    await page.setViewportSize({width:356,height:h})
    for (const tab of ['tabClock','tabLessons','tabTempo','tabHours']) {
      await click(tab)
      assert.equal(await inspect(()=>{const s=document.querySelector('.sheet:not([hidden])');return s.scrollHeight<=s.clientHeight && modal.scrollHeight<=modal.clientHeight}),true,`${tab}@${h}`)
    }
  }
  await click('tabLessons');await page.check('#sound');await page.selectOption('#soundPack','wood')
  await click('tabClock');assert.equal(await page.locator('#cursorCountdown').count(),0)
  await click('tabTempo');await page.uncheck('#globalHotkeys');await click('save')
  await page.reload()
  assert.deepEqual(await inspect(()=>[prefs.soundPack,prefs.globalHotkeys]),['wood',false])
})
scenario('Apple Design 休息进退动效：零闪烁延迟 home()、分层退场类、中途打断与减弱动态降级',async ({page,inspect,seek})=>{
  const sent=[]
  await page.addInitScript(()=>{
    window.nativeExitTransition=true
    window.sent=[]
    window.webkit={messageHandlers:{interlude:{postMessage:m=>window.sent.push(m)}}}
  })
  await page.reload()
  await page.setViewportSize({width:1280,height:800})
  await inspect(()=>{prefs.sound=false;start('eye')})
  assert.equal(await inspect(()=>document.body.classList.contains('entering')),true)
  // Reach rest waiting state and exit via returnFromRest() -> .exiting active, NO .panel flash, unlock before schedule
  await seek(301)
  assert.equal(await inspect(()=>session?.scene),'waiting')
  const exitState=await inspect(()=>{
    window.sent.splice(0)
    returnFromRest()
    home()
    tick()
    const cmds=window.sent.map(m=>m.command)
    const unlockMsg=window.sent.find(m=>m.command==='unlock')
    return {
      exiting:document.body.classList.contains('exiting'),
      stillLocked:document.body.classList.contains('locked'),
      hasPanel:!!app.querySelector('.panel'),
      hasPlaque:!!byId('sceneryPlaque'),
      unlockAnimated:unlockMsg?.animated===true,
      cmds:cmds.slice(-2)
    }
  })
  assert.deepEqual(exitState,{exiting:true,stillLocked:true,hasPanel:false,hasPlaque:true,unlockAnimated:true,cmds:['unlock','schedule']})
  // Native finalizeUnlock() restores clean panel after curtain fades out
  const afterFinalize=await inspect(()=>{
    finalizeUnlock()
    return {exiting:document.body.classList.contains('exiting'),locked:document.body.classList.contains('locked'),hasPanel:!!app.querySelector('.panel')}
  })
  assert.deepEqual(afterFinalize,{exiting:false,locked:false,hasPanel:true})

  // Mid-flight interruption: start('foot') before finalizeUnlock() cancels exit cleanly
  const interrupted=await inspect(()=>{
    start('eye')
    finish('skip')
    const midExiting=document.body.classList.contains('exiting')
    start('foot')
    finalizeUnlock()
    return {midExiting,exiting:document.body.classList.contains('exiting'),kind:session?.kind,hasPanel:!!app.querySelector('.panel')}
  })
  assert.deepEqual(interrupted,{midExiting:true,exiting:false,kind:'foot',hasPanel:false})

  // Reduced-motion fallback: uses pure opacity exitReduced with zero scale/blur/translate
  await page.emulateMedia({reducedMotion:'reduce'})
  await page.reload()
  await page.setViewportSize({width:1280,height:800})
  const reducedRes=await inspect(()=>{
    prefs.sound=false;start('eye');session.start=performance.now()-40000;render()
    const entering=document.body.classList.contains('entering')
    finish('skip')
    const headerStyle=getComputedStyle(app.querySelector('header'))
    const mainStyle=getComputedStyle(app)
    return {entering,exiting:document.body.classList.contains('exiting'),headerAnim:headerStyle.animationName,mainAnim:mainStyle.animationName}
  })
  assert.equal(reducedRes.entering,false)
  assert.equal(reducedRes.exiting,true)
  assert.equal(reducedRes.headerAnim,'exitReduced')
  assert.equal(reducedRes.mainAnim,'none')
})
async function run(){
  const browser=await chromium.launch({executablePath:process.env.CHROMIUM})
  const entry=pathToFileURL(process.argv[2] ? path.resolve(process.argv[2]) : path.resolve(__dirname,'../src/web/index.html')).href
  const errors=[]
  try {
    for (const item of scenarios){
      const page=await browser.newPage({viewport:{width:356,height:388}})
      page.setDefaultTimeout(2800)
      page.on('pageerror',error=>errors.push(error.message))
      await page.goto(entry)
      const inspect=fn=>page.evaluate(fn)
      const click=action=>page.locator(`[data-act="${action}"]`).first().click()
      const seek=seconds=>page.evaluate(time=>{session.start=performance.now()-time*1000;render()},seconds)
      try { await item.run({page,inspect,click,seek}) }
      catch (error) { console.error('FAIL:',item.name);throw error }
      assert.deepEqual(errors,[])
      await page.close()
    }
    console.log(`Interlude: ${scenarios.length} scenarios passed`)
  }finally{await browser.close()}
}
run().catch(error=>{console.error(error);process.exitCode=1})
