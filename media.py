from pathlib import Path
import os,sys,subprocess as sp,json,math,time,uuid,re
import numpy as np
ROOT=Path(__file__).resolve().parent
os.chdir(ROOT)
if not os.getenv('CINELATCH_PACKAGED'):os.environ['PATH']='/opt/homebrew/opt/ffmpeg-full/bin:/opt/homebrew/bin:/usr/local/bin:'+os.environ.get('PATH','')
LIB=ROOT/'Projects'
LIB.mkdir(exist_ok=True)
def write(path,value):
    tmp=path.with_suffix('.'+uuid.uuid4().hex+'.tmp')
    tmp.write_text(json.dumps(value,ensure_ascii=False,indent=1,allow_nan=False))
    tmp.replace(path)
def read(path):return json.loads(path.read_text())
def run(*args,cwd=None):
    p=sp.run(list(map(str,args)),capture_output=True,cwd=cwd)
    if p.returncode:raise RuntimeError(p.stderr.decode(errors='replace')[-1100:])
    return p.stdout
def ff(*args,cwd=None):return run('ffmpeg','-nostdin','-y','-v','error',*args,cwd=cwd)
def probe(src):return json.loads(run('ffprobe','-v','error','-show_streams','-show_format','-of','json',src))
def status(msg):print(msg,flush=True)
def color(hdr):
    if hdr and hdr!='arib-std-b67' and os.getenv('CINELATCH_PACKAGED'):
        return 'scale=in_transfer=smpte2084:in_primaries=bt2020:in_color_matrix=bt2020:out_transfer=bt709:out_primaries=bt709:out_color_matrix=bt709,format=yuv420p'
    if hdr=='arib-std-b67' or hdr is True:
        return 'scale=in_color_matrix=bt2020:out_color_matrix=bt709,format=yuv420p,eq=saturation=1.24:contrast=1.08:gamma=1.08,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709'
    return ('zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=mobius:desat=1,zscale=t=bt709:m=bt709:r=tv,' if hdr else '')+'format=yuv420p'
def analyze(p,dur):
    import cv2
    cap=cv2.VideoCapture(str(p/'source.mp4'))
    fps=cap.get(cv2.CAP_PROP_FPS)
    if not fps:raise ValueError('Cannot open video preview')
    net=cv2.FaceDetectorYN.create(str(ROOT/'face.onnx'),'',(320,320),.68)
    n=0; last=None; data=[]; frames=[]; target=0
    while cap.grab():
        t=n/fps;n+=1
        if t+.0001<target:continue
        ok,im=cap.retrieve()
        if not ok:continue
        target+=.25
        h,w=im.shape[:2];scale=448/max(h,w)
        small=cv2.resize(im,(round(w*scale),round(h*scale)))
        hh,ww=small.shape[:2];net.setInputSize((ww,hh))
        faces=net.detect(small)[1]
        face=None
        if faces is not None:
            box=max(faces,key=lambda b:b[2]*b[3]*b[-1])
            face=[round(float((box[k]+box[k+2]/2)/dim),4) for k,dim in enumerate([ww,hh])]
        gray=cv2.resize(cv2.cvtColor(small,cv2.COLOR_BGR2GRAY),(64,36))
        delta=float(cv2.absdiff(gray,last).mean()) if last is not None else 0
        last=gray
        data.append(dict(t=round(t,3),face=face,motion=round(delta,2)))
        if len(frames)<60 and t>=dur*len(frames)/60:
            frames.append(cv2.resize(im,(144,82)))
        if len(data)%160==0:status(f'Scanning movement and faces · {min(99,int(t*100/dur))}%')
    cap.release()
    if not data:raise ValueError('No video frames decoded')
    cv2.imwrite(str(p/'strip.jpg'),np.hstack(frames))
    # Smooth face positions locally, without following short detection dropouts.
    for i,d in enumerate(data):
        near=[j for j in range(max(0,i-5),min(len(data),i+6)) if data[j]['face']]
        d['focus']=np.round(np.average([data[j]['face'] for j in near],axis=0,weights=[math.exp(-((j-i)/2.7)**2) for j in near]),4).tolist() if near else [.5,.5]
    return data

def draft(a,limit):
    dur=a['duration']; words=a['words']; samples=a['samples'];wave=a['wave']
    chunks=[]
    for w in words:
        if not chunks or w['s']-chunks[-1][-1]['e']>.48 or w['e']-chunks[-1][0]['s']>5.8 or (chunks[-1][-1]['text'].endswith(('!','?','।','.')) and w['s']-chunks[-1][0]['s']>1.5):chunks.append([])
        chunks[-1].append(w)
    def score(s,e,text):
        frames=samples[int(s*4):int(e*4)+1]
        energy=wave[int(s/dur*len(wave)):int(e/dur*len(wave))+1]
        return (1.7*bool(re.search(r'[?!]|why|how|never|finally|secret|surpris|क्या|क्यों|कैसे|पहली|लेकिन|अचानक',text.lower()))+
            sum((.75 if f['face'] else 0)+min(1,f['motion']/15)-max(0,f['motion']-40)/35 for f in frames)/max(1,len(frames))+
            sum(energy)/max(1,len(energy))+.04*min(12,len(text.split())))
    pool=[]
    for g in chunks:
        s=max(0,g[0]['s']-.06);e=min(dur,g[-1]['e']+.06)
        if e-s<.32:continue
        pool.append((s,e,score(s,e,' '.join(w['text'] for w in g)),g))
    if not pool:
        for s in range(0,math.ceil(dur),3):
            e=min(s+3,dur)
            if e-s>=.25:pool.append((s,e,score(s,e,''),[]))
    if not pool:raise ValueError('Choose a clip at least a quarter second long.')
    hook=max(pool,key=lambda c:score(c[0],min(c[1],c[0]+3),' '.join(w['text'] for w in c[3] if w['s']<c[0]+3))+.2*min(c[1]-c[0],2.5))
    s,e,_,g=hook
    edge=max([w['e'] for w in g if w['e']<=s+3]+[min(s+.3,e)])
    h=min(e,s+3) if not g or e-s<=3 else edge
    tail=[(h,e)] if e-h>.28 else []
    used=h-s+sum(y-x for x,y in tail)
    frame_count=round((h-s)*30)+sum(round((y-x)*30) for x,y in tail)
    selected=[]
    for x,y,_,_ in sorted(pool,key=lambda v:-v[2]):
        if x==s or used+y-x>limit or frame_count+round((y-x)*30)>limit*30:continue
        selected.append((x,y));used+=y-x;frame_count+=round((y-x)*30)
    spans=[(s,h)]+tail+sorted(selected)
    clips=[]
    for i,(x,y) in enumerate(spans):
        clips.append(dict(start=round(x,3),end=round(y,3),label='Hook' if not i else ' '.join(w['text'] for w in words if x<=w['s']<y)[:48] or f'Scene {i+1}',focus=None,transition='dip' if i and abs(x-spans[i-1][1])>1 else 'cut',sound=i>0 and (i==len(tail)+1 or i%5==0)))
    return dict(clips=clips,captions=True,accent='#FFD26B',limit=limit)
def make_preview(dur,p,*args):
    with (p/'preview.log').open('w+') as log:
        proc=sp.Popen(['ffmpeg','-nostdin','-v','error','-progress','pipe:1',*map(str,args)],stdout=sp.PIPE,stderr=log,text=True)
        last=0
        for line in proc.stdout:
            if line.startswith('out_time_us=') and line.split('=')[1].strip().isdigit():
                pct=min(99, int(int(line.split('=')[1])/(dur*10000)))
                if pct>last:
                    status(f'Preparing timeline · {pct}%')
                    last=pct
        proc.stdout.close()
        if proc.wait():
            log.seek(0)
            raise RuntimeError(log.read()[-500:])

def wait_for_voice(job,p,dur):
    if not job:return []
    while job.poll() is None:
        with (p/'speech.log').open('rb') as f:
            f.seek(max(0,os.fstat(f.fileno()).st_size-4096))
            matches=re.findall(rb'--> (\d+):(\d+):(\d+)',f.read())
            if matches:
                h,m,s=map(int,matches[-1]);pct=min(99,int(100*(3600*h+60*m+s)/dur))
                status(f'Transcribing audio · {pct}%')
        try:job.wait(timeout=4)
        except sp.TimeoutExpired:pass
    if job.returncode:
        from transcribe import from_log
        return from_log(p/'speech.log')
    return read(p/'speech.json')

def ingest(src,lang,limit,activate=True,workspace=None):
    src=Path(src).resolve()
    meta=probe(src);v=next(s for s in meta['streams'] if s['codec_type']=='video' and not s.get('disposition',{}).get('attached_pic'))
    dur=float(v.get('duration') or meta['format']['duration'])
    hdr=v.get('color_transfer') if v.get('color_transfer') in ['arib-std-b67','smpte2084'] else False
    audio=any(s['codec_type']=='audio' for s in meta['streams'])
    p=(workspace or LIB)/(time.strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:5]);p.mkdir()
    status('Preparing timeline · '+src.name)
    if audio:ff('-i',src,'-vn','-ac',1,'-ar',16000,p/'voice.wav')
    job=None
    if audio and (ROOT/'speech/turbo.bin').exists():
        job=sp.Popen([sys.executable,'transcribe.py',str(p/'voice.wav'),lang],stdout=(p/'speech.json').open('wb'),stderr=(p/'speech.log').open('wb'))
    make_preview(dur,p,'-i',src,'-map','0:v:0','-map','0:a:0?','-vf',"fps=24,scale='if(gt(iw,ih),min(iw,1280),-2)':'if(gt(iw,ih),-2,min(ih,1280))',"+color(hdr),'-c:v','libx264','-preset','veryfast','-crf',21,'-g',24,'-c:a','aac','-movflags','+faststart',p/'source.mp4')
    status('Scanning movement and faces')
    samples=analyze(p,dur)
    wave=[0]*900;words=[];warning=''
    if audio:
        import wave as wav
        with wav.open(str(p/'voice.wav')) as f:
            bins=min(2400,max(900,int(dur*8)))
            wave=[float(np.sqrt(np.mean(np.frombuffer(f.readframes(max(1,f.getnframes()//bins)),dtype='<i2').astype(float)**2))) for _ in range(bins)]
            wave=np.round(np.minimum(1,np.array(wave)/max(1,np.percentile(wave,98))),3).tolist()
        status('Finishing speech recognition')
        words=wait_for_voice(job,p,dur)
        if not words:warning='No transcript available. Review the visual cut and add captions manually.'
    from packages import fingerprint
    a=dict(name=src.name,fingerprint=fingerprint(src),path=str(src),duration=dur,hdr=hdr,audio=audio,samples=samples,wave=wave,words=words,warning=warning)
    write(p/'analysis.json',a);write(p/'edit.json',draft(a,limit))
    if activate:write(ROOT/'current.json',p.name)
    status('Ready · '+p.name)
    return p
