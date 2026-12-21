"""Transcribe locally. Word times within a phrase are estimated."""
from pathlib import Path
import json,sys,subprocess,tempfile,re,os
if not os.getenv('CINELATCH_PACKAGED'):os.environ['PATH']='/opt/homebrew/bin:/usr/local/bin:'+os.environ.get('PATH','')
def recognize(wav,lang):
    with tempfile.TemporaryDirectory(dir=Path(wav).resolve().parent) as work:
        dest=Path(work)/'transcript'
        args=['whisper-cli','-m','speech/turbo.bin','-f',wav,'-l',lang,'-oj','-of',str(dest),'-sow','-ml','55','-mc','0','--vad','-vm','speech/vad.bin','-vt','0.32','-vsd','420','-vp','180']
        proc=subprocess.run(args,stdout=sys.stderr,stderr=subprocess.PIPE,text=True,errors="replace")
        if proc.returncode:
            proc=subprocess.run(args+['-ng'],stdout=sys.stderr,stderr=subprocess.PIPE,text=True,errors="replace",check=True)
        rows=json.loads(dest.with_suffix('.json').read_text(encoding='utf-8',errors='replace'))['transcription']
        spans=[tuple(map(float,m)) for m in re.findall(r'orig_start: ([0-9.]+), orig_end: ([0-9.]+)',proc.stderr)]
        for row in rows:
            s,e=[row['offsets'][k]/1000 for k in ('from','to')]
            row['regions']=[(max(s,x),min(e,y)) for x,y in spans if min(e,y)>max(s,x)]
        return rows
def convert(rows):
    words=[]
    for row in rows:
        start,end=[row['offsets'][k]/1000 for k in ('from','to')]
        parts=re.sub(r'\[[^]]+\]','',row['text']).split()
        parts=[part for part in parts if '�' not in part]
        if not parts or end-start<.12 or len(parts)>max(3,(end-start)*10) or (len(parts)>6 and len(set(parts))<len(parts)*.34):continue
        weights=[max(2,len(w)) for w in parts]
        regions=row.get('regions') or [(start,end)]
        scale=sum(y-x for x,y in regions)/sum(weights)
        start=regions[0][0];j=0
        for part,weight in zip(parts,weights):
            while j+1<len(regions) and start+scale*weight/2>regions[j][1]:
                start=max(0,start-regions[j][1])+regions[j+1][0];j+=1
            if start<regions[j][1]:
                words.append(dict(s=round(start,3),e=round(min(start+scale*weight,regions[j][1]),3),text=part))
            start+=scale*weight
    return words
def from_log(path):
    def ms(t):
        h,m,s=t.split(':')
        return round((int(h)*3600+int(m)*60+float(s))*1000)
    rows=[]
    for line in path.read_text(errors="replace").splitlines():
        match=re.match(r"^\[([\d.:]+) --> ([\d.:]+)\]\s*(.*)",line)
        if match:
            start,end,phrase=match.groups()
            rows.append(dict(offsets={'from':ms(start),'to':ms(end)},text=phrase))
    return convert(rows)

if __name__=='__main__' :print(json.dumps(convert(recognize(*sys.argv[1:3])),ensure_ascii=False))
