'use strict'
const $=id=>document.getElementById(id), video=document.querySelector('video'), strip=new Image()
let a,e,id,latest,mode='short',index=0,historyStack=[],path='',token='',action='',drag=false,resume=false,previousCaption='',ctx
const send=(action,args={})=>window.webkit.messageHandlers.cinelatch.postMessage({action,id:id||'',...args})
const clip=()=>e.clips[index],len=c=>c.end-c.start,total=()=>e.clips.reduce((sum,c)=>sum+len(c),0)
const before=i=>e.clips.slice(0,i).reduce((sum,c)=>sum+len(c),0)
const stamp=s=>Math.floor(s/60)+':'+String(Math.floor(s%60)).padStart(2,'0')+'.'+Math.floor(s*10%10)
const clamp=(v,l,h)=>Math.min(h,Math.max(v,l))
const words=c=>a.words.filter(w=>c.start<=(w.s+w.e)/2&&(w.s+w.e)/2<c.end)
const text=c=>c.caption??words(c).map(w=>w.text).join(' ')
const click=(key,func)=>$(key).onclick=func
function alertBox(title,body,show=false){
 $('subject').textContent=title;$('reason').textContent=body;$('find').hidden=!show;$('alert').showModal()
}
function welcome(list){
 video.pause()
 document.body.classList.add('home')
 $('empty').hidden=false
 $('recent').replaceChildren(...list.map(item=>{
   const btn=document.createElement('button')
   const thumb=document.createElement('span'),meta=document.createElement('div')
   const name=document.createElement('b'),folder=document.createElement('small')
   name.textContent=item.name;folder.textContent=item.location;meta.append(name,folder)
   btn.title=item.location
   btn.onclick=()=>send('switch',{key:item.id})
   const img=new Image()
   img.onload=()=>{
     const canvas=document.createElement('canvas')
     canvas.width=144;canvas.height=82
     const count=Math.max(1,Math.floor(img.width/144))
     canvas.getContext('2d').drawImage(img,Math.floor(count*.32)*144,0,144,82,0,0,144,82)
     thumb.append(canvas)
   }
   if(item.thumb)img.src=item.thumb
   btn.append(thumb,meta)
   if(!item.id.startsWith('/')){
      const old=document.createElement('em');old.textContent='Legacy';btn.append(old)
   }
   return btn
 }))
 $('libraryHint').textContent=list.length?(list.some(i=>!i.id.startsWith('/'))?'Use File → Save As to copy a legacy project into a .cinelatch file.':'Double-click a .cinelatch file in Finder to open it here.'):'Your projects will appear here after you import a video.'
}
click('home',()=>send('home'));click('open',()=>send('open'))
click('relink',()=>{video.pause();send('relink')})
function receive(eventName,data){
 if(eventName==='welcome'){welcome(data);return}
 if(eventName==='saved'){$('saved').textContent='Saved at '+new Date().toLocaleTimeString();return}
 if(eventName==='recent'){document.activeElement?.blur();video.pause();send('switch',{key:data});return}
 if(eventName==='command'){
   if(document.querySelector('dialog[open]'))return
   document.activeElement?.blur()
   video.pause()
   if(data==='new')openOptions('import')
   else if(data==='save'||data==='saveAs')send(data,{edit:e})
   else send(data)
 }else if(eventName==='work'){
   $('message').textContent=data
   if(!data)$('progress').close()
   else if(!$('progress').open)$('progress').showModal()
 }else if(eventName==='error')alertBox('Could not finish',data)
 else if(eventName==='done'){select('result',0);alertBox('Short exported',data+' · 1080 × 1920 MP4',true)}
 else if(eventName==='project'){
   if(id!==data.id)historyStack=[]
   else if(JSON.stringify(e)!==JSON.stringify(data.e))historyStack.push(JSON.stringify(e))
   ;({id,a,e,latest}=data)
   path=data.prefix;token=data.token?'?v='+data.token:''
   document.body.classList.remove('home')
   $('relink').hidden=!data.missing
   $('saved').textContent='Autosave on'
   $('empty').hidden=true
   $('projects').replaceChildren(...data.list.map(item=>new Option(item.name,item.id,false,item.id===id)))
   $('limit').value=e.limit||60
   $('notice').textContent=a.warning||''
   strip.onload=()=>{story();timeline()}
   strip.src=path+'strip.jpg'+token
   select('short',0)
 }
}
window.receive=receive
function change(fn){
 let old=JSON.stringify(e),prior=index
 fn()
 if(!e.clips.length||total()>180.00001||e.clips.reduce((s,c)=>s+Math.round(len(c)*30),0)>5400||e.clips.some(c=>!Number.isFinite(len(c))||len(c)<.15||c.start<0||c.end>a.duration+.001)){
  e=JSON.parse(old);index=prior;inspect();alertBox('Check the edit','Keep each clip within the source, at least 0.15 seconds long, and the full Short within 3 minutes.');return
 }
 historyStack.push(old);if(historyStack.length>50)historyStack.shift()
 save()
}
function save(){
 $('saved').textContent='Saving…';send('save',{edit:e})
 if(mode==='result')select('short',index)
 else{story();timeline();inspect();paint()}
}
function openOptions(kind){
 video.pause();action=kind
 $('languages').hidden=kind==='draft'
 $('question').textContent=kind==='draft'?'Create a fresh cut':'New Project'
 $('help').textContent=kind==='draft'?'Replace the current sequence using the full source analysis. You can undo this change.':'Choose a video on your Mac. The original stays in place. Speech and faces are analysed locally.'
 $('go').textContent=kind==='draft'?'Create cut':'Choose video…'
 $('options').showModal()
}
click('import',()=>openOptions('import'));click('first',()=>$('import').click())
click('draft',()=>openOptions('draft'));click('cancel',()=>$('options').close())
click('go',()=>{if(!$('limit').reportValidity())return;$('options').close();send(action,{limit:Number($('limit').value)||60,lang:$('lang').value})})
click('export',()=>{video.pause();send('export')});click('ok',()=>$('alert').close())
click('show',()=>send('show'));click('find',()=>send('reveal'))
$('projects').onchange=()=>send('switch',{key:$('projects').value})
$('progress').oncancel=ev=>ev.preventDefault()
function frame(canvas,t,x,w,h){
 if(!strip.naturalWidth)return
 let n=Math.round(strip.naturalWidth/144),j=clamp(Math.floor(t/a.duration*n),0,n-1)
 canvas.getContext('2d').drawImage(strip,j*144,0,144,82,x,0,w,h)
}
function story(){
 $('count').textContent=e.clips.length+' clips'
 $('story').replaceChildren(...e.clips.map((c,i)=>{
   let b=document.createElement('button')
   b.className=i===index?'selected':''
   b.innerHTML='<canvas width="144" height="82"></canvas><div><b></b><small></small></div>'
   frame(b.firstChild,(c.start+c.end)/2,0,144,82)
   b.querySelector('b').textContent=c.label||'Clip '+(i+1)
   b.querySelector('small').innerHTML=(i===0?'<em>Hook</em>　':'')+stamp(c.start)+'　·　'+len(c).toFixed(1)+'s'
   b.onclick=()=>select('short',i)
   return b
 }))
}
function inspect(){
 const c=clip()
 for(let k of ['start','end','transition'])$(k).value=c[k]
 $('caption').value=text(c);$('type').textContent=c.caption==null?'Transcript':'Custom text'
 $('auto').checked=c.focus==null;$('focus').disabled=$('auto').checked
 $('focus').value=c.focus??.5;$('captions').checked=e.captions;$('accent').value=e.accent;$('sound').checked=c.sound
 $('undo').disabled=!historyStack.length;$('up').disabled=index===0;$('down').disabled=index===e.clips.length-1
 $('remove').disabled=e.clips.length===1;$('add').disabled=mode!=='source'
 $('result').hidden=!latest
 $('result').textContent='Last export'
}
function select(m,i,keep=false){
 video.pause();mode=m;index=i
 for(let k of ['source','short','result'])$(k).classList.toggle('on',mode===k)
 const file=path+(mode==='result'?latest.file:'source.mp4')+token
 if(video.getAttribute('src')!==file)video.src=file
 if(!keep) video.currentTime=mode==='result'?0:clip().start
 story();inspect();resize();paint()
}
for(let m of ['source','short','result'])click(m,()=>select(m,m==='source'?index:0))
function resize(){
 if(!a)return
 let el=$('stage'),ratio=mode==='source'?(video.videoWidth/video.videoHeight||16/9):9/16
 let w=Math.min(el.clientWidth-28,el.clientHeight*ratio)
 $('viewport').style.cssText='width:'+w+'px;height:'+w/ratio+'px'
 $('subtitle').style.fontSize=w*.065+'px'
 timeline()
}
video.onloadedmetadata=()=>{resize();paint()}
video.onerror=()=>alertBox('Preview unavailable','Check that the preview still exists in the project.')
window.onresize=resize
function duration(){return mode==='source'?a.duration:mode==='result'?video.duration||total():total()}
function timeline(){
 let source=mode==='source',dur=duration(),width=$('track').clientWidth
 $('lane').textContent=source?'Source timeline':mode==='result'?'Last export':'Short timeline'
 $('length').textContent=stamp(dur)+(mode==='short'?' / 3:00':'')
 const cList=source?[{start:0,end:a.duration}]:mode==='result'?latest.edit.clips:e.clips
 $('film').replaceChildren(...cList.map((c,i)=>{
   let el=document.createElement('canvas'),w=Math.max(1,Math.round(width*len(c)/dur))
   el.width=w;el.height=59;el.style.flex=len(c)+' 1 0';if(!source&&i===index)el.className='sel'
   let n=Math.max(1,Math.round(w/90))
   for(let k=0;k<n;k++)frame(el,c.start+len(c)*(k+.5)/n,w*k/n,w/n+1,59)
   return el
 }))
 for(let k of ['ruler','wave']){
   let el=$(k),g=el.getContext('2d');el.width=width*2;el.height=el.clientHeight*2;g.scale(2,2)
   if(k==='ruler'){
     g.fillStyle='#adb1bf';g.font='11px -apple-system, sans-serif'
     let step=[.25,.5,1,2,5,10,15,30,60,120,300,600,1200,3600].find(v=>width*v/dur>=85)||dur/10
     for(let t=0;t<dur;t+=step){let x=t/dur*width;g.fillRect(x,14,1,6);g.fillText(stamp(t),x+4,12)}
   }else{
     g.fillStyle='#70c9c0';let t=0,i=0
     for(let x=0;x<width;x+=3){
       while(i<cList.length-1&&dur*x/width>=t+len(cList[i]))t+=len(cList[i++])
       let f=(cList[i].start+dur*x/width-t)/a.duration
       let h=2+29*(a.wave[Math.floor(a.wave.length*f)]||0);g.fillRect(x,16-h/2,2,h)
     }
   }
 }
}
function paint(){
 if(!a)return
 let c=clip(),t=video.currentTime,short=mode==='short',pos=short?before(index)+clamp(t-c.start,0,len(c)):t
 $('head').style.left=clamp(pos/duration()*100,0,100)+'%'
 $('time').textContent=stamp(pos)+'  /  '+stamp(duration())
 let sample=a.samples[clamp(Math.round(t*4),0,a.samples.length-1)]
 let x=c.focus??sample.focus[0],r=video.videoWidth/video.videoHeight||16/9
 let frac=(9/16)/r
 let focal=frac<.999?clamp((x-frac/2)/(1-frac),0,1):.5
 let fy=frac>1.001?clamp((sample.focus[1]-.4/frac)/(1-1/frac),0,1):.5
 video.style.objectPosition=short?focal*100+'% '+fy*100+'%':'center'
 let line=''
 if(short&&e.captions){
   if(c.caption!=null)line=c.caption
   else{
     let groups=[]
     for(let w of words(c)){
       let g=groups.at(-1)
       if(!g||g.str.length+w.text.length>25||w.s-g.end>.36||w.e-g.start>1.95)groups.push({str:w.text,start:w.s,end:w.e})
       else{g.str+=' '+w.text;g.end=w.e}
     }
     line=groups.find(g=>g.start<=t&&t<g.end)?.str||''
   }
 }
 let el=$('subtitle')
 if(previousCaption!==line+e.accent){
   previousCaption=line+e.accent
   let parts=line.split(' '),b=document.createElement('span');b.style.color=e.accent;b.textContent=parts.pop()
   el.replaceChildren(parts.join(' ')+' ',b);el.className='';void el.offsetWidth;el.className='pop'
 }
 video.style.opacity=short?Math.max(0,Math.min(c.transition==='dip'?(t-c.start)/.13:1,e.clips[index+1]?.transition==='dip'?(c.end-t)/.1:1,1)):1
}
function seek(event){
 let r=$('track').getBoundingClientRect(),t=duration()*clamp((event.clientX-r.left)/r.width,0,.99999)
 if(mode==='short'){
   index=0;while(t>=len(clip())&&index<e.clips.length-1){t-=len(clip());index++}
   t+=clip().start;story();inspect();timeline()
 }
 video.currentTime=t;paint()
}
$('track').onpointerdown=ev=>{drag=true;resume=!video.paused;video.pause();$('track').setPointerCapture(ev.pointerId);seek(ev)}
$('track').onpointermove=ev=>{if(drag)seek(ev)}
$('track').onpointerup=()=>{drag=false;if(resume)video.play()}
function play(){
 if(!a)return
 if(!video.paused){video.pause();return}
 if(mode==='short'&&(video.currentTime>=clip().end-.02||video.currentTime<clip().start-.02))select('short',0)
 video.play()
}
click('play',play);video.onclick=play
video.onplay=()=>{$('play').textContent='Ⅱ';requestAnimationFrame(tick)}
video.onpause=()=>{$('play').textContent='▶︎'}
video.onseeked=paint
function advance(){
 if(index===e.clips.length-1){video.pause();paint();return}
 index++;video.currentTime=clip().start;story();inspect();timeline()
 $('story').children[index]?.scrollIntoView({block:'nearest'})
 if(clip().sound){
   try{ctx??=new AudioContext();let o=ctx.createOscillator(),g=ctx.createGain(),t=ctx.currentTime
   o.frequency.setValueAtTime(370,t);o.frequency.linearRampToValueAtTime(70,t+.21)
   g.gain.setValueAtTime(0,t);g.gain.linearRampToValueAtTime(.07,t+.06);g.gain.linearRampToValueAtTime(0,t+.21)
   o.connect(g).connect(ctx.destination);o.start();o.stop(t+.22)}catch{}
 }
}
function tick(){
 if(video.paused)return
 if(mode==='short'&&!video.seeking&&video.currentTime>=clip().end-.012)advance()
 paint();if(!video.paused)requestAnimationFrame(tick)
}
video.onended=()=>{if(mode==='short'&&index<e.clips.length-1){advance();video.play()}}
document.onkeydown=ev=>{if($('empty').hidden&&ev.code==='Space'&&!ev.target.matches('input,textarea,select,button')&&!document.querySelector('dialog[open]')){ev.preventDefault();play()}}
for(let [key,d] of [['up',-1],['down',1]]){
 click(key,()=>{change(()=>{let c=e.clips.splice(index,1)[0];index+=d;e.clips.splice(index,0,c)});select('short',index)})
 click(d===1?'next':'prev',()=>select('short',clamp(index+d,0,e.clips.length-1)))
}
click('undo',()=>{if(historyStack.length){e=JSON.parse(historyStack.pop());index=0;save();select('short',0)}})
click('remove',()=>{change(()=>{e.clips.splice(index,1);index=Math.min(index,e.clips.length-1)});select('short',index)})
click('add',()=>{change(()=>{let t=video.currentTime;index++;e.clips.splice(index,0,{start:t,end:Math.min(t+3,a.duration),label:'New clip',focus:null,transition:'cut',sound:false})});select('short',index)})
click('split',()=>{let t=video.currentTime;change(()=>{let c=clip();e.clips.splice(index,1,{...c,end:t},{...c,start:t,transition:'cut',sound:false})})})
click('reset',()=>change(()=>delete clip().caption))
for(let [k,btn] of [['start','markIn'],['end','markOut']]){
 function trim(t){change(()=>clip()[k]=t);select('short',index)}
 click(btn,()=>trim(video.currentTime));$(k).onchange=()=>trim(Number($(k).value))
}
for(let key of ['transition','caption','focus','sound','auto','captions','accent']){
 $(key).onchange=()=>change(()=>{
   if(key==='auto')clip().focus=$('auto').checked?null:.5
   else if(key==='captions')e.captions=$(key).checked
   else if(key==='accent')e.accent=$(key).value
   else clip()[key]=key==='sound'?$(key).checked:key==='focus'?Number($(key).value):$(key).value
 })
}
send('ready')
