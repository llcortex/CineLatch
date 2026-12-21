from media import *
import packages
import tempfile, argparse, re
def frames(c):return max(1,round((c['end']-c['start'])*30))
def validate(a,e):
    if not e['clips'] or sum(frames(c) for c in e['clips'])>5400 or sum(c['end']-c['start'] for c in e['clips'])>180.0001:raise ValueError('Choose between 0.2 and 180 seconds of footage.')
    if not re.fullmatch('#[0-9a-fA-F]{6}',e['accent']):raise ValueError('Invalid accent')
    for c in e['clips']:
        if not (0<=c['start']<c['end']<=a['duration']+.001 and c['end']-c['start']>=.15):raise ValueError('Check clip in and out points')
        if c.get('focus') is not None and not 0<=c['focus']<=1:raise ValueError('Framing must be between 0 and 1')
def cues(a,c):
    s=c['start'];d=c['end']-s
    if 'caption' in c:return [(0,d,c['caption'])] if c['caption'] else []
    words=[w for w in a['words'] if s<=(w['s']+w['e'])/2<c['end']]
    rows=[]
    for w in words:
        if not rows or len(rows[-1][2])+len(w['text'])>25 or w['s']-rows[-1][1]-s>.36 or w['e']-s-rows[-1][0]>1.95:
            rows.append([max(0,w['s']-s),min(d,w['e']-s),w['text']])
        else:
            rows[-1][1]=min(d,w['e']-s);rows[-1][2]+=' '+w['text']
    return rows
def stamp(t):
    n=round(t*100)
    return f'{n//360000}:{n//6000%60:02}:{n//100%60:02}.{n%100:02}'
def subtitles(a,e,c):
    accent=e['accent'][5:7]+e['accent'][3:5]+e['accent'][1:3]
    header="""[Script Info]
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920
WrapStyle: 0
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Story,Helvetica Neue,77,&H00FFFFFF,&H00FFFFFF,&H00171112,&H66000000,-1,0,0,0,100,100,0,0,1,6,3,2,94,110,420,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    for s,t,txt in cues(a,c):
        words=re.sub(r'[{}\\]','',txt).split()
        if not words:continue
        words[-1]=r'{\c&H'+accent+'&}'+words[-1]
        header+=f'Dialogue: 0,{stamp(s)},{stamp(t)},Story,,0,0,0,,'+r'{\fad(45,45)\fscx87\fscy87\t(0,105,\fscx103\fscy103)\t(105,185,\fscx100\fscy100)}'+' '.join(words)+'\n'
    return header
def render(p,a,e):
    validate(a,e)
    src=a['path']
    if not Path(src).exists():raise ValueError('Original video has moved. Restore it or update the source path.')
    clips=e['clips']; name='Short-'+time.strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:4]+'.mp4'
    with tempfile.TemporaryDirectory(dir=p) as scratch:
        tmp=Path(scratch);lines=[]
        has_signal=False
        with (tmp/'mix.raw').open('wb') as mix:
            for i,c in enumerate(clips):
                status(f'Rendering clip {i+1} of {len(clips)}')
                s=c['start'];n=frames(c);dur=n/30
                # Crop before tone mapping. Pixel coordinates are evaluated against the oriented input.
                commands=[]
                for k in range(n):
                    at=(s+k/30)*4;j=min(int(at),len(a['samples'])-1)
                    u,v=[a['samples'][idx]['focus'] for idx in (j,min(j+1,len(a['samples'])-1))]
                    x,y=[round(u[l]+(v[l]-u[l])*(at-j),5) for l in (0,1)]
                    if c.get('focus') is not None:x=c['focus']
                    commands.append(f'{k/30:.6f} crop@track x iw*{x}-ow/2, crop@track y ih*{y}-oh*0.4;')
                (tmp/'track.txt').write_text('\n'.join(commands))
                vf=["setpts=PTS-STARTPTS","fps=30","tpad=stop_mode=clone:stop_duration=0.25","sendcmd=f=track.txt","crop@track=w='min(iw,ih*9/16)':h='min(ih,iw*16/9)'","scale=1080:1920:flags=lanczos","setsar=1",color(a['hdr'])]
                if c.get('transition')=='dip':vf+=['fade=in:d=0.13']
                if i+1<len(clips) and clips[i+1].get('transition')=='dip':vf+=[f'fade=out:st={max(0,dur-.10)}:d=0.10']
                if e['captions']:
                    (tmp/'captions.ass').write_text(subtitles(a,e,c))
                    vf+=['ass=captions.ass']
                ff('-ss',s,'-i',src,'-an','-vf',','.join(vf),'-frames:v',n,'-c:v','libx264','-preset','veryfast','-crf',17,'-bf',0,'-color_primaries','bt709','-colorspace','bt709','-color_trc','bt709','-video_track_timescale',30000,f'{i}.mp4',cwd=tmp)
                lines.append(f"file '{i}.mp4'")
                size=n*1600
                audio=np.zeros((size,2),dtype=float)
                if a['audio']:
                    data=np.frombuffer(ff('-ss',s,'-i',src,'-vn','-t',dur,'-ac',2,'-ar',48000,'-f','f32le','-'),'<f4').reshape(-1,2)
                    audio[:len(data[:size])]=data[:size]
                fade=np.linspace(0,1,300)[:,None];audio[:300]*=fade;audio[-300:]*=fade[::-1]
                if c.get('sound'):
                    t=np.arange(min(size,10560))/48000
                    effect=np.sin(2*np.pi*(370*t-730*t*t))*np.sin(np.pi*t/.22)**2*np.exp(-t*11)
                    audio[:len(t)]+=.21*effect[:,None]
                has_signal |= bool(np.any(np.abs(audio)>1e-5))
                mix.write(np.clip(audio,-.99,.99).astype('<f4').tobytes())
        (tmp/'list.txt').write_text('\n'.join(lines))
        # Avoid undefined loudness gain for silent or very short exports.
        mastering='loudnorm=I=-16:TP=-1.5:LRA=10' if has_signal and sum(map(frames,clips))>=90 else 'anull'
        ff('-f','concat','-safe',1,'-i','list.txt','-f','f32le','-ar',48000,'-ac',2,'-i','mix.raw','-c:v','copy','-af',mastering,'-ar',48000,'-c:a','aac','-b:a','192k','-t',sum(map(frames,clips))/30,'-movflags','+faststart','final.mp4',cwd=tmp)
        meta=probe(tmp/'final.mp4')
        if float(meta['format']['duration'])>180.001 or int(meta['streams'][0]['nb_frames'])!=sum(map(frames,clips)):raise ValueError('Output duration mismatch. Check source and cut points.')
        (tmp/'final.mp4').replace(p/name)
    write(p/'latest.json',dict(file=name,edit=e))
    status('Exported · '+str(p/name))

def project(key=None):
    p=packages.directory(key or read(ROOT/'current.json'))
    if p.is_symlink() or any((p/n).is_symlink() for n in ('edit.json','analysis.json','latest.json')):raise ValueError('Invalid project link')
    return p,read(p/'analysis.json'),read(p/'edit.json')
if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('action',choices=['import','export','inspect','apply','draft','copy','relink'])
    ap.add_argument('file',nargs='?');ap.add_argument('--language',default='auto');ap.add_argument('--limit',type=int,choices=range(6,181),default=60,metavar='6-180')
    ap.add_argument('--destination',type=Path)
    ap.add_argument('--project')
    args=ap.parse_args()
    if args.action=='import':
        target=args.destination or (Path.home()/'Movies'/'CineLatch'/(Path(args.file).stem+'.cinelatch'))
        out=packages.destination(target)
        with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
            folder=ingest(args.file,args.language,args.limit,False,Path(tmp))
            packages.finish(folder,out)
        status('Saved · '+str(out))
    else:
        p,a,e=project(args.project)
        if args.action=='copy':packages.duplicate(p,args.file)
        elif args.action=='relink':packages.relink(p,a,args.file)
        elif args.action=='export':render(p,a,e)
        elif args.action=='inspect':
            print(p,json.dumps(e,ensure_ascii=False))
            for i in range(0,len(a['words']),8):
                g=a['words'][i:i+8];print(g[0]['s'],g[-1]['e'],' '.join(w['text'] for w in g))
        else:
            new=read(Path(args.file)) if args.action=='apply' else draft(a,args.limit)
            validate(a,new);write(p/'edit.json',new)
